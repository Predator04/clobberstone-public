## Online play with rollback netcode.
##
## Model: every peer runs the same deterministic Sim. Each peer owns one or more seats and
## sends only its seats' inputs. Remote inputs that haven't arrived are *predicted* (repeat the
## last known input); when the real input arrives and differs, we restore the snapshot from
## just before that frame and re-simulate up to the present. Local inputs are scheduled
## `input_delay` frames ahead, which hides most latency without any rollback at all. The host
## picks the delay from the pings it measured in the lobby (or --delay=N) and sends it with the
## start, so every peer uses the same value.
##
## Before the match: a lobby (seats, names, fighters, pings, READY). The host starts when every
## joined player is ready, or on START NOW; --bot test runs start on their own.
##
## Topology: star. Clients talk to the host; the host relays every seat's inputs to everyone.
## Every input packet carries the sender's `last_conf` (per seat) as an ack, so senders resend
## everything a recipient hasn't confirmed yet: any burst of packet loss heals by itself.
## When a player leaves mid-match the host tells everyone (reliably) the last frame it relayed
## for that seat; after it, that seat's input is neutral on every peer.
##
## Spectators: someone who connects while a match runs watches it live until the host goes back to the lobby
## (then they get a free seat, as before). The host keeps a second copy of the match (spec_state) that only
## ever steps on confirmed inputs, sends a new watcher that state, then streams every frame's four inputs to
## them (resent until acked, like the player inputs). The watcher plays it back a few frames behind: no
## prediction, no rollback, and nobody ever waits for a watcher.
extends Node

const DEFAULT_PORT := 7777
const NET_PROTOCOL := 32      # bump whenever the netcode or the sim changes in a way that breaks old builds
const DEFAULT_DELAY := 2        # input delay (frames) when nothing has been measured
const MAX_DELAY := 8            # most a --delay= override may ask for (auto stays within 2..5)
const MAX_ROLLBACK := 20         # deepest rollback; past it we wait (20: the 2-hop client<->client path at ~150 ms per hop still fits with delay 5)
const SYNC_DEADZONE := 1.5      # time sync ignores leads under this many frames (tick phase alone is worth ~0.5-1)
const PING_LOBBY_MS := 500      # ping-pong interval in the lobby (quick numbers for the delay choice)
const PING_MATCH_MS := 1000     # ... and during the match (the corner readout, a rematch's delay)
const PING_KEEP := 5            # recent round trips kept per peer
const BOT_PING_WAIT_MS := 4000  # --bot runs: start once every client has a couple of pings, or after this
const MAX_RESEND := 64          # most frames of one seat a single packet carries
const SYNC_EVERY := 60          # checksum exchange interval (frames)
const CONF_ALL := 1 << 30       # last_conf of a seat that never needs waiting for (empty / dropped)
const CONNECT_TIMEOUT_MS := 15000   # (client) a host that doesn't answer in this long: "No answer from …"
const MENU_HINT := "press Esc/Start for the menu"
const MENU_LINE := "Press Esc/Start for the menu"

var main: Node                  # view/main.gd
var is_host := false
var my_seats: Array[int] = []
var seat_owner := {}            # seat -> peer id (0 = empty seat, -1 = player left)
var want_players := 2
var fill_cpu := false
var bot_mode := false           # local seats driven by CpuBot (for automated tests)
var my_char := 0
var wanted_name := {}           # peer id -> the name they play under (host only)
var wanted_char := {}           # peer id -> character they picked (host only)
var started := false
var gen := 0                    # match number in this session (0, then +1 per rematch): tags inputs and checksums,
                                # so packets still in flight from the previous match are ignored
var start_chars: Array = []     # the match's line-up, stage and rules, kept for a rematch
var start_stage := 0
var start_rules: Array = []
var state: SimState
var snaps := {}                 # frame -> SimState *after* that frame was simulated
var _snap_pool: Array = []      # SimStates of forgotten snapshots, reused by the next ones (only snaps ever holds them)
var confirmed: Array = [{}, {}, {}, {}]       # seat -> {frame: input}
var used: Array = [{}, {}, {}, {}]            # seat -> {frame: input actually fed to the sim}
var last_conf := PackedInt32Array([0, 0, 0, 0])  # highest contiguous confirmed frame per seat
var drop_from := PackedInt32Array([-1, -1, -1, -1])  # seat's player left: input is 0 after this frame
var peer_ack := {}              # peer id -> PackedInt32Array: that peer's last_conf per seat (what it has)
var remote_frame := {}          # seat -> latest frame its owner reported (relayed on to the other clients)
var peer_frame := {}            # peer id -> latest frame it reported itself (time sync: host <-> each client)
var peer_adv := {}              # peer id -> how far ahead of us that peer thinks it is
var sync_lead := 0.0            # smoothed: how many frames we run ahead of the furthest-behind direct peer
var last_sync_stall := 0
var limit_stalls := 0           # (test report) stalls waiting for inputs at MAX_ROLLBACK ...
var sync_stalls := 0            # ... and frames given back by the time sync
var stall_ticks := 0            # consecutive ticks spent waiting for someone's inputs
var finished_at := -1
var rollback_to := -1
var join_text := ""              # (client) the address / join code as typed (tidied), for the menu's RECENT list
var join_addr := ""              # (client) the host's address being joined
var connect_until := 0           # (client) give up connecting at this time (ms)
var host_named := false          # (client) the host's name went into RECENT
var refused := false            # the host turned us away (different version / roster, match running)
var halted := false             # the match was stopped (host left, out of sync, refused…)
var halted_at := 0
var rollback_failed := false
var checks := {}                # frame -> checksum (confirmed frames only)
var remote_checks := {}         # frame -> {peer: checksum}
var stats := {"rollbacks": 0, "resim_frames": 0, "stalls": 0, "max_rb": 0, "desyncs": 0}
var lag_ms := 0                 # --lag=: artificial one-way delay for testing
var jitter_ms := 0
var loss := 0.0
var outbox := []                # [release_time, peer, method, args]
var quit_at := -1
var final_sum := -1
var bots := {}
var overlay: CanvasLayer        # our own layer: Hud.setup() frees the HUD's children on every round
var status_label: Label
var status_until := 0           # (players' builds) when a message in the status line goes away during the match
var corner_label: Label         # "Delay N · Ping X ms" during the match
var show_debug := OS.is_debug_build()   # the ONLINE frame / rollback / stall line (F3 toggles it)
var banner_box: PanelContainer
var banner: Label
# input delay and pings
var input_delay := DEFAULT_DELAY    # this match's delay: the host's choice, the same on every peer
var delay_arg := 0                  # --delay=N (host): use N instead of the measured choice
var pings := {}                     # peer id -> recent round trips (ms): host -> each client, client -> host
var ping_sent_at := -100000
# lobby
var port := DEFAULT_PORT
var my_ready := false
var ready_peers := {}               # (host) peer id -> pressed READY
var full_since := -1                # (host) when the last wanted player's hello arrived
var lobby_rows: Array = []          # what the lobby panel shows (the host builds it, clients get it)
var lobby_delay := DEFAULT_DELAY    # the delay the match would start with right now
var lobby_delay_set := false        # ... chosen by the host's --delay= rather than measured
var lobby_sent := ""
var lobby_layer: CanvasLayer
var lobby_info: Label
var lobby_hint: Label
var lobby_cells: Array = []         # 4 rows of [seat, name, fighter, ping, ready] labels
var ready_btn: Button
var start_btn: Button
# UPnP (host): opens the port on the router in the background; the mapping is removed when we leave
var upnp_job: UpnpJob = null
var upnp_line := ""                 # "Friends join: ..." or how to open the port by hand (the log; the lobby shows _invite_lines)
var upnp_state := ""                # "" (not tried), "pending", "ok" (public address), "cgnat" (mapped behind another NAT), "fail"
var upnp_ext := ""                  # the public address UPnP reported
var shot_path := ""                 # NET_SHOT=<png>: save a screenshot of the lobby (or the match at frame
var shot_frame := 0                 # NET_SHOT_FRAME=N) and quit, for UI checks
# back to the lobby between matches
var waiting := {}                   # (host) peer id -> true: connected while a match ran; seated when we return to the lobby
var spectators := {}                # (host) peer id -> the last frame it has (the waiting peers, watching the match)
var spec_state: SimState = null     # (host) the match stepped on confirmed inputs only: what watchers are sent
var spec_inputs := {}               # (host) frame -> PackedByteArray(4) for spec_state's recent frames
var spectating := false             # (watcher) we're watching a match we're not in
var spec_buf := {}                  # (watcher) frame -> PackedByteArray(4) received, not yet played
var spec_last := 0                  # (watcher) highest frame received with every earlier one too
var spec_playing := false           # (watcher) the jitter buffer has filled: playing
const SPEC_BUFFER := 8              # frames a watcher stays behind what it has received (rides out jitter)
const SPEC_KEEP := 900              # frames of inputs the host keeps for a watcher that fell behind
var lobby_stage := 0                # the stage the next match is played on (-1 random): the host's choice, sent with the rows
var lobby_rules: Array = []         # ... and its rules (same layout as start_rules)
var lobby_test_at := -1             # --lobby-test=F (host, test runs): go back to the lobby at frame F of the first match
var last_rel := {}                  # peer id -> release time of the last reliable message in the --lag outbox (keeps them in order)
var invite_key := ""
var invite_grid: GridContainer      # host: the addresses friends join with, each with a COPY button
var invite_help: Label
var stage_tex: TextureRect
var stage_lbl: Label
var rules_lbl: Label
var stage_btns: Array[Button] = []  # host: < > to change the stage in the lobby
var mode_btn: Button = null         # host: MODE (GameConfig.vs_mode: last one standing, KO race, the party modes), sent with the rules
var leave_btn: Button
var fighter_box: HBoxContainer      # < FIGHTER > for your own seat

# ---------------------------------------------------------------- start-up
func start_from_args(p_main: Node, args: PackedStringArray) -> void:
	main = p_main
	port = DEFAULT_PORT
	var bad_port := ""
	var addr := "127.0.0.1"
	for a in args:
		if a.begins_with("--port="):
			var pv: int = int(a.substr(7))
			if pv >= 1024 and pv <= 65535:
				port = pv
			else:
				port = DEFAULT_PORT
				bad_port = a.substr(7)
		if a.begins_with("--players="): want_players = clampi(int(a.substr(10)), 2, 4)
		if a.begins_with("--lag="): lag_ms = int(a.substr(6))
		if a.begins_with("--jitter="): jitter_ms = int(a.substr(9))
		if a.begins_with("--loss="): loss = float(a.substr(7))
		if a.begins_with("--quit-at="): quit_at = int(a.substr(10))
		if a.begins_with("--join="): addr = a.substr(7)
		if a.begins_with("--delay="): delay_arg = clampi(int(a.substr(8)), 1, MAX_DELAY)
		if a.begins_with("--lobby-test="): lobby_test_at = int(a.substr(13))
	# the JOIN box may hold "1.2.3.4:7777", "[::1]:7777", "http://host.example:7777/" (its port wins over the port
	# box) or a join code (view/join_code.gd: the address and port in 8 or 11 letters)
	join_text = JoinCode.canonical(addr, port)
	var res := JoinCode.resolve(addr, port)
	if res["ok"]:
		addr = res["host"]
		port = res["port"]
	else:
		var parsed: Array = parse_address(addr, port)
		addr = parsed[0]
		port = parsed[1]
	fill_cpu = "--fill-cpu" in args
	for a in args:
		if a.begins_with("--char="): my_char = int(a.substr(7))
	bot_mode = "--bot" in args
	shot_path = OS.get_environment("NET_SHOT")
	shot_frame = int(OS.get_environment("NET_SHOT_FRAME"))
	_build_overlay()
	_build_lobby()
	if bad_port != "":
		_status(tr("Port \"%s\" is not usable (1024-65535), using %d") % [bad_port, DEFAULT_PORT])
	if "--host" in args:
		host(port)
	else:
		join(addr, port)

## What a player typed in the JOIN box -> [host, port] (view/join_code.gd; join codes go through JoinCode.resolve).
static func parse_address(text: String, default_port: int) -> Array:
	return JoinCode.parse_address(text, default_port)

func _build_overlay() -> void:
	overlay = CanvasLayer.new()
	overlay.layer = 9               # above the HUD, below the pause menu (layer 10)
	add_child(overlay)
	status_label = Label.new()
	status_label.position = Vector2(24, 64)
	status_label.add_theme_font_size_override("font_size", 16)
	status_label.add_theme_color_override("font_outline_color", Color.BLACK)
	status_label.add_theme_constant_override("outline_size", 4)
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(status_label)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	banner_box = PanelContainer.new()
	banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.15, 0.9)
	sb.border_color = Color(1.0, 0.75, 0.35)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(28)
	banner_box.add_theme_stylebox_override("panel", sb)
	banner_box.visible = false
	center.add_child(banner_box)
	banner = Label.new()
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner.custom_minimum_size = Vector2(720, 0)
	banner.add_theme_font_size_override("font_size", 30)
	banner.add_theme_color_override("font_color", Color(1.0, 0.9, 0.7))
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_box.add_child(banner)
	# players see just this, small, in the corner during the match (the full line is for debug builds / F3)
	corner_label = Label.new()
	corner_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	corner_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	corner_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	corner_label.offset_right = -18
	corner_label.offset_bottom = -10
	corner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	corner_label.add_theme_font_size_override("font_size", 15)
	corner_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	corner_label.add_theme_color_override("font_outline_color", Color.BLACK)
	corner_label.add_theme_constant_override("outline_size", 4)
	corner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner_label.visible = false
	overlay.add_child(corner_label)

func host(p_port: int) -> void:
	is_host = true
	port = p_port
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 4)   # (one more than the 3 friends: a 5th player hears "This lobby is full")
	if err != OK:
		_halt(tr("Could not open port %d (error %d) — %s") % [port, err, tr(MENU_HINT)])
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	seat_owner[0] = 1
	wanted_char[1] = my_char
	wanted_name[1] = GameConfig.player_name
	lobby_stage = clampi(int(main.stage_choice), -1, Stage.STAGES.size() - 1)
	lobby_rules = _rules_now()
	_status(tr("Hosting on port %d — waiting for %d more player(s)…") % [port, want_players - 1])
	if not bot_mode:
		upnp_line = "Opening UDP port %d on your router…" % port
		upnp_state = "pending"
		upnp_job = UpnpJob.new()
		upnp_job.start(port)
	_refresh_lobby()
	_maybe_start()

func join(addr: String, p_port: int) -> void:
	port = p_port
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(addr, port)
	if err != OK:
		_halt(tr("Couldn't find the host \"%s\". Check the address or join code with your friend.") % addr + "\n" + tr(MENU_LINE))
		return
	multiplayer.multiplayer_peer = peer
	connect_until = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS
	join_addr = addr
	multiplayer.connected_to_server.connect(func():
		connect_until = 0
		_status(tr("Connected to %s — waiting in the lobby…") % addr)
		_short_timeout(1)
		rpc_id(1, "_rpc_hello", my_char, FighterDB.signature, _net_version(), GameConfig.player_name)
		if not bot_mode: GameConfig.remember_host(join_text)   # (the menu's RECENT list: one press to join again)
		if bot_mode: _set_ready(true))   # (test runs: nobody's there to press READY)
	multiplayer.connection_failed.connect(func(): _no_answer(addr))
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_status(tr("Connecting to %s:%d…") % [addr, port])

## Nobody answered at addr (wrong address / code, the host isn't in the lobby, or their router blocks the port).
func _no_answer(addr: String) -> void:
	connect_until = 0
	if halted: return
	(func(): multiplayer.multiplayer_peer = null).call_deferred()   # (stop trying; not inside the peer's own signal)
	_halt(tr("No answer from %s:%d.") % [addr, port] + "\n" + tr("Check the address or join code, that your friend is still in the lobby, and that their router lets players in (the lobby's tips say how).") + "\n" + tr(MENU_LINE))

## Everything that must match for two builds to simulate identically. (A hash of the sim's
## source isn't used: exported builds ship tokenized scripts, so it would differ from an
## editor run of the very same code.)
func _net_version() -> String:
	var v: Dictionary = Engine.get_version_info()
	var app_ver: String = str(ProjectSettings.get_setting("application/config/version", ""))
	return "%d|%s|%d.%d" % [NET_PROTOCOL, app_ver, int(v["major"]), int(v["minor"])]

## Notice a vanished peer (crash, cable pulled) in ~5-12 s instead of ENet's default 30 s.
func _short_timeout(id: int) -> void:
	var ep: ENetMultiplayerPeer = multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if ep == null: return
	var pp: ENetPacketPeer = ep.get_peer(id)
	if pp != null: pp.set_timeout(32, 5000, 12000)

func _on_peer_connected(id: int) -> void:
	if not is_host: return
	_short_timeout(id)
	if started:
		return  # late joiner: refused when its hello arrives
	if seat_owner.size() >= want_players:
		return  # match full: refused when its hello arrives
	for s in 4:
		if not seat_owner.has(s):
			seat_owner[s] = id
			break
	_status(tr("Player joined (%d/%d)") % [seat_owner.size(), want_players])
	_refresh_lobby()

@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello(char_id: int, roster_sig: int = 0, net_ver: String = "", player_name: String = "") -> void:
	if not is_host: return
	var who := multiplayer.get_remote_sender_id()
	if net_ver != _net_version():
		_status("A player tried to join with a different game version")
		_refuse(who, "Different game version: the host is running another build. Update both games to the same version." + "\t" + _ver_text())
		return
	if roster_sig != FighterDB.signature:
		# different fighter files would desync every frame: turn them away with a clear message
		_status("A player tried to join with a different fighter roster (update both games to the same version)")
		_refuse(who, "The host has a different fighter roster. Update both games to the same version.")
		return
	if started:
		# mid-match: they wait (connected) and get a seat when the host goes back to the lobby, if one is free
		wanted_char[who] = clampi(char_id, 0, FighterDB.defs.size() - 1)
		wanted_name[who] = GameConfig.clean_name(player_name)
		waiting[who] = true
		_status(tr("%s is waiting to join after this match (watching it)") % _name_or(who))
		_spec_add(who)
		return
	if not (who in seat_owner.values()):
		_status("A player tried to join, but the match is full")
		_refuse(who, "This lobby is full: every seat is taken. Ask the host to make room, or host a fight of your own.")
		return
	wanted_char[who] = clampi(char_id, 0, FighterDB.defs.size() - 1)
	wanted_name[who] = GameConfig.clean_name(player_name)
	_refresh_lobby()
	_maybe_start()

func _refuse(who: int, why: String) -> void:
	if not started:   # free their seat right away
		for s in seat_owner.keys():
			if seat_owner[s] == who: seat_owner.erase(s)
		wanted_char.erase(who)
		ready_peers.erase(who)
	rpc_id(who, "_rpc_refused", why)
	get_tree().create_timer(0.5).timeout.connect(func():   # let the message arrive first
		if multiplayer.multiplayer_peer != null: multiplayer.multiplayer_peer.disconnect_peer(who))

@rpc("authority", "call_remote", "reliable")
func _rpc_refused(why: String) -> void:
	refused = true
	connect_until = 0
	var parts := why.split("\t")   # (a version refusal carries the host's version after a tab)
	var t := tr(parts[0])
	if parts.size() > 1: t += "\n" + tr("Host's version: %s   ·   yours: %s") % [parts[1], _ver_text()]
	_halt(t + "\n" + tr(MENU_LINE))

## This build's version as players see it: "0.8.0 (net 18)".
func _ver_text() -> String:
	return "%s (net %d)" % [str(ProjectSettings.get_setting("application/config/version", "?")), NET_PROTOCOL]

func _on_server_disconnected() -> void:
	if refused: return   # keep the refusal message on screen
	_halt(tr("Host left the match — ") + tr(MENU_HINT))

func _on_peer_disconnected(id: int) -> void:
	waiting.erase(id)
	spectators.erase(id)
	last_rel.erase(id)
	peer_ack.erase(id)
	peer_frame.erase(id)   # time sync must stop waiting for them
	peer_adv.erase(id)
	pings.erase(id)
	var gone: Array[int] = []
	for s in seat_owner.keys():
		if seat_owner[s] == id: gone.append(s)
	if gone.is_empty(): return   # a refused / late peer that never had a seat
	if not started:
		for s in gone: seat_owner.erase(s)   # before the start: free the seat for someone else
		wanted_char.erase(id)
		wanted_name.erase(id)
		ready_peers.erase(id)
		full_since = -1
		# someone was waiting for a seat ("Every seat is taken"): the one that just opened is theirs, as _to_lobby
		# would do (they used to stay on that notice while a newcomer, or a CPU, took it)
		if is_host:
			for w in waiting.keys():
				var wid: int = w
				if not (wid in multiplayer.get_peers()) or seat_owner.size() >= want_players: continue
				for s in 4:
					if not seat_owner.has(s):
						seat_owner[s] = wid
						break
				waiting.erase(wid)
				_send(wid, "_rpcz_to_lobby", [gen])
				break
		_status(tr("A player left — waiting for %d more player(s)…") % maxi(want_players - seat_owner.size(), 0))
		_refresh_lobby()
		return
	for s in gone: _cpu_takeover(s)
	_status(tr("P%s left the match — a CPU took over") % ", P".join(gone.map(func(x): return str(x + 1))))
	for p in _seat_peers(): _send(p, "_rpc_cpu_took_over", [gone])

## Host: seat `s`'s player left, so a CPU on this machine plays it from now on. Everyone already has (or
## will be re-sent) that player's real inputs up to F, the last frame we relayed. From F+1 the seat is
## ours: frames up to our own input frontier are zero, after that the CpuBot drives it like any other
## seat we own, and the usual input stream carries it to the clients, so every peer feeds the same inputs.
func _cpu_takeover(s: int) -> void:
	var f: int = last_conf[s]
	for k in confirmed[s].keys():   # stray frames past F (out-of-order packets) never reached anyone
		if int(k) > f: confirmed[s].erase(k)
	var frontier: int = f
	for m in my_seats: frontier = maxi(frontier, last_conf[m])
	for fr in range(f + 1, frontier + 1): _receive(s, fr, 0)   # (rolls back if we predicted otherwise)
	seat_owner[s] = 1
	if not my_seats.has(s): my_seats.append(s)
	var bot := CpuBot.new(s, randi())
	bot.level = GameConfig.CPU_LEVELS[clampi(GameConfig.rules_cpu, 0, 2)]
	bots[s] = bot
	main.slots[s]["kind"] = "cpu"
	remote_frame.erase(s)

@rpc("authority", "call_remote", "reliable")
func _rpc_cpu_took_over(seats: Array) -> void:
	for x in seats:
		var s: int = int(x)
		if s >= 0 and s <= 3 and not my_seats.has(s): main.slots[s]["kind"] = "cpu"
	_status(tr("P%s left the match — a CPU took over") % ", P".join(seats.map(func(x): return str(int(x) + 1))))

@rpc("authority", "call_remote", "reliable")
func _rpc_drop(seat: int, from_frame: int, start: int, bytes: PackedByteArray) -> void:
	if not started or seat < 0 or seat > 3 or seat in my_seats: return
	_apply_drop(seat, from_frame, start, bytes)
	_status(tr("P%d left the match — their fighter stands still") % (seat + 1))

## Seat `s` gets its real inputs up to `from_f` (some of them carried in `bytes`, starting at
## `start`) and 0 after it. Same on every peer, so the sim stays in lockstep.
func _apply_drop(s: int, from_f: int, start: int, bytes: PackedByteArray) -> void:
	if drop_from[s] >= 0: return
	for i in bytes.size():
		var f: int = start + i
		if f <= from_f: _receive(s, f, bytes[i])
	if last_conf[s] < from_f:
		push_error("ROLLBACK FAILED: inputs of P%d missing before frame %d (have %d)" % [s + 1, from_f, last_conf[s]])
		rollback_failed = true
		_fail()
	drop_from[s] = from_f
	last_conf[s] = CONF_ALL
	for k in confirmed[s].keys():
		if int(k) > from_f: confirmed[s].erase(k)
	for k in used[s].keys():
		var uf: int = int(k)
		if uf > from_f and int(used[s][k]) != 0:
			rollback_to = uf if rollback_to < 0 else mini(rollback_to, uf)
	seat_owner[s] = -1
	remote_frame.erase(s)

## All wanted players are connected and have said hello (so we know their fighter and name).
func _lobby_full() -> bool:
	if seat_owner.size() < want_players: return false
	for s in seat_owner:
		if not wanted_char.has(seat_owner[s]): return false   # still waiting for someone's hello
	return true

## Every joined player (the host too) has pressed READY.
func _all_ready() -> bool:
	for s in seat_owner:
		if not bool(ready_peers.get(seat_owner[s], false)): return false
	return true

## --bot runs: every client has answered a couple of pings (so the delay is chosen from real numbers),
## or we've waited long enough.
func _pings_measured() -> bool:
	if full_since >= 0 and Time.get_ticks_msec() - full_since > BOT_PING_WAIT_MS: return true
	for p in _seat_peers():
		var a: Array = pings.get(p, [])
		if a.size() < 2: return false
	return true

## START NOW with fewer players than chosen: everyone seated has said hello and there's someone to play with.
## The seats still waiting for a player get CPUs.
func _can_start_short() -> bool:
	if seat_owner.size() < 2: return false
	for s in seat_owner:
		if not wanted_char.has(seat_owner[s]): return false
	return true

## The rules the host would start a match with right now (the lobby shows them; every peer simulates with them).
func _rules_now() -> Array:
	var rules := [GameConfig.rules_time, GameConfig.rules_items, GameConfig.rules_hazards, GameConfig.rules_teams, GameConfig.rules_item_mask, MutatorsPanel.active_mask(), 1 if GameConfig.rules_ghosts else 0, Progress.unlocked_item_mask(), 1 if GameConfig.rules_respawn else 0, GameConfig.rules_party]   # (8th: the host's shop-only / mixed items; 9th: the KO race; 10th: the party mode)
	for a in OS.get_cmdline_user_args():   # --mutators=N (tests): the host's mutators for this run, whatever is saved
		if a.begins_with("--mutators="): rules[5] = int(a.substr(11)) & Sim.MUT_ALL
	return rules

## Host: start the match when the lobby is full and everyone is ready (`force`: START NOW, no waiting
## for READY or for the seats nobody has taken: CPUs play those). Test runs (--bot) start by themselves.
func _maybe_start(force := false) -> void:
	if started or halted: return   # never restart a running match
	var short := false
	if not _lobby_full():
		full_since = -1
		if not (force and _can_start_short()): return
		short = true
	if full_since < 0: full_since = Time.get_ticks_msec()
	if bot_mode and not force:
		if not _pings_measured(): return
		if gen > 0 and not _all_ready(): return   # (--lobby-test: back in the lobby, the clients re-pick and READY first)
	elif not force and not _all_ready():
		return
	input_delay = _choose_delay()
	print("[net] input delay %d (%s), pings %s" % [input_delay, "--delay" if delay_arg > 0 else "auto", str(pings)])
	var seed := randi() | 1
	var chars := []
	var owners := []
	var names := []
	var cpu_left: int = want_players - seat_owner.size() if short else 0   # START NOW: CPUs in the seats still open
	for s in 4:
		if seat_owner.has(s):
			chars.append(wanted_char[seat_owner[s]])
			owners.append(seat_owner[s])
			names.append(str(wanted_name.get(seat_owner[s], "")))
		elif fill_cpu or cpu_left > 0:
			cpu_left -= 1
			chars.append((s + seed) % FighterDB.defs.size())
			owners.append(1)               # host runs the CPUs
			names.append("")
		else:
			chars.append(-1)
			owners.append(0)
			names.append("")
	var stage: int = lobby_stage if lobby_stage >= 0 else randi() % Stage.STAGES.size()
	var rules := _rules_now()
	for p in _seat_peers(): rpc_id(p, "_rpc_start", seed, chars, owners, stage, rules, names, input_delay, gen)
	_rpc_start(seed, chars, owners, stage, rules, names, input_delay, gen)
	for w in waiting.keys():   # (people still waiting for a seat, the lobby being full: they watch this one)
		if int(w) in multiplayer.get_peers(): _spec_add(int(w))

@rpc("authority", "call_remote", "reliable")
func _rpc_start(seed: int, chars: Array, owners: Array, stage: int = 0, rules: Array = [180, 2, 1], names: Array = [], delay: int = DEFAULT_DELAY, g: int = -1) -> void:
	if started or halted: return
	if g >= 0: gen = g   # (a player who joined in the lobby after earlier matches learns the match number here)
	input_delay = clampi(delay, 1, MAX_DELAY)   # the host's choice: every peer must use the same one
	var me := multiplayer.get_unique_id()
	my_seats.clear()
	for s in 4:
		seat_owner[s] = owners[s]
		if owners[s] == me: my_seats.append(s)
		main.slots[s]["char"] = maxi(chars[s], 0)
		main.slots[s]["kind"] = "human"
		main.slots[s]["name"] = GameConfig.clean_name(str(names[s])) if s < names.size() else ""
	for s in my_seats:
		# CPU seats owned by the host (filled, or START NOW with seats open), or every local seat in --bot test mode
		var is_cpu: bool = (is_host and s != 0) or bot_mode
		if is_cpu:
			main.slots[s]["kind"] = "cpu"
			bots[s] = CpuBot.new(s, seed + s)
			bots[s].level = GameConfig.CPU_LEVELS[clampi(GameConfig.rules_cpu, 0, 2)]
	start_chars = chars.duplicate()
	start_stage = stage
	start_rules = rules.duplicate()
	_new_state(seed)
	started = true
	if is_instance_valid(lobby_layer): lobby_layer.visible = false
	if is_instance_valid(banner_box) and not halted: banner_box.visible = false
	var hud: Variant = main.get("hud")
	if hud is CanvasLayer: (hud as CanvasLayer).visible = true   # (hidden while we were back in the lobby)
	if gen > 0: print("[net] LOBBYTEST match gen=%d stage=%d chars=%s owners=%s" % [gen, stage, str(chars), str(owners)])
	main.start_match(state)
	_status(tr("Match started (delay %d). You are P%s") % [input_delay, ", P".join(my_seats.map(func(x): return str(x + 1)))])

## A fresh match from the kept line-up / stage / rules (the start, and every rematch). The input buffers
## must be empty when this runs.
func _new_state(seed: int) -> void:
	state = Sim.new_match(start_chars, seed, start_stage)
	state.countdown = Sim.COUNT_GO   # (every peer the same: 3-2-1 GO)
	state.start_shift = input_delay   # (a perfect start pressed on the GO you see lands input_delay ticks later)
	var rules: Array = start_rules
	Sim.set_rules(state, rules[0], rules[1], rules[2], rules[3] if rules.size() > 3 else 0, rules[4] if rules.size() > 4 else Sim.ITEM_MASK_ALL)   # the host's rules, so every peer simulates the same match
	Sim.set_mutators(state, int(rules[5]) if rules.size() > 5 else 0)   # (optional 6th / 7th: party mutators, ghosts)
	Sim.set_ghosts(state, int(rules[6]) if rules.size() > 6 else 1)
	Sim.set_extra_items(state, int(rules[7]) if rules.size() > 7 else 0)   # (optional 8th: the host's shop-only / mixed items)
	Sim.set_win_rules(state, int(rules[8]) if rules.size() > 8 else 0, int(rules[9]) if rules.size() > 9 else 0)   # (optional 9th / 10th: the KO race, a party mode; after set_rules)
	snaps[0] = state.clone()
	if is_host:
		spec_state = state.clone()
		spec_inputs.clear()
	# frames 1..input_delay have no inputs from anyone: they're confirmed as zero
	for s in 4:
		for f in range(1, input_delay + 1): confirmed[s][f] = 0
		last_conf[s] = input_delay
		# empty seats are always "confirmed zero"
		if int(start_chars[s]) < 0: last_conf[s] = CONF_ALL

# ---------------------------------------------------------------- rematch
## Host, from the after-match menu: everyone starts the same match again (same fighters, seats, stage and
## rules, a new seed). Reliable, and every input / checksum packet carries the match number (`gen`), so
## anything still in flight from the old match is dropped on arrival.
func request_rematch() -> void:
	if not is_host or not started or halted: return
	var seed := randi() | 1
	var d := _choose_delay()   # (from the pings measured during the last match)
	for p in _seat_peers(): _send(p, "_rpc_rematch", [seed, gen + 1, d])
	_restart(seed, gen + 1, d)
	for w in spectators.keys(): _spec_add(int(w))   # (watchers start watching the rematch from its first frame)

@rpc("authority", "call_remote", "reliable")
func _rpc_rematch(seed: int, new_gen: int, delay: int = DEFAULT_DELAY) -> void:
	if not started or halted or new_gen <= gen: return
	_restart(seed, new_gen, delay)

## Throw away everything about the last match (input buffers, snapshots, checksums, acks, time sync, stats)
## so the rollback history starts clean, then start the new one. Seats, owners and CPU takeovers stay.
func _restart(seed: int, new_gen: int, delay: int) -> void:
	gen = new_gen
	input_delay = clampi(delay, 1, MAX_DELAY)
	var gone: Array[int] = []   # seats whose player left before a CPU could take over: still empty-handed
	for s in 4:
		if drop_from[s] >= 0: gone.append(s)
	_clear_match()
	_new_state(seed)
	for s in gone:
		drop_from[s] = 0
		last_conf[s] = CONF_ALL
	for s in bots.keys():
		var lv: float = bots[s].level
		bots[s] = CpuBot.new(s, seed + int(s))
		bots[s].level = lv
	main.start_match(state)
	_status(tr("Rematch! (delay %d) You are P%s") % [input_delay, ", P".join(my_seats.map(func(x): return str(x + 1)))])

## Everything about the last match goes (input buffers, snapshots, checksums, acks, time sync, stats), so the
## next match's rollback history starts clean.
func _clear_match() -> void:
	snaps.clear()
	checks.clear()
	remote_checks.clear()
	peer_ack.clear()
	remote_frame.clear()
	peer_frame.clear()
	peer_adv.clear()
	sync_lead = 0.0
	for s in 4:
		confirmed[s] = {}
		used[s] = {}
	drop_from = PackedInt32Array([-1, -1, -1, -1])
	last_conf = PackedInt32Array([0, 0, 0, 0])
	rollback_to = -1
	rollback_failed = false
	last_sync_stall = 0
	limit_stalls = 0
	sync_stalls = 0
	stall_ticks = 0
	final_sum = -1
	stats = {"rollbacks": 0, "resim_frames": 0, "stalls": 0, "max_rb": 0, "desyncs": 0}
	spec_inputs.clear()
	spec_buf.clear()
	spec_last = 0
	spec_playing = false

# ---------------------------------------------------------------- back to the lobby
## Host, from the after-match menu: everyone goes back to the lobby, still connected. Players can change fighter
## and READY again, the host can change the stage, and anyone who was waiting (or rejoins) gets a free seat. The
## next match is a new one: fresh state, a new `gen`, so packets still in flight from this one are ignored.
func request_lobby() -> void:
	if not is_host or not started or halted: return
	var g := gen + 1
	for p in _seat_peers(): _send(p, "_rpcz_to_lobby", [g])
	_to_lobby(g)

func _to_lobby(g: int) -> void:
	gen = g
	_clear_match()
	started = false
	spectating = false
	spectators.clear()
	spec_state = null
	my_ready = false
	ready_peers.clear()
	full_since = -1
	my_seats.clear()
	bots.clear()
	if is_host:
		# keep the players still connected in their seats; seats of players who left (and their CPUs) open up
		var peers := multiplayer.get_peers()
		var keep := {0: 1}
		for s in seat_owner.keys():
			var o: int = seat_owner[s]
			if o > 1 and o in peers: keep[s] = o
		seat_owner = keep
		var still: Dictionary = {}
		for w in waiting.keys():
			var wid: int = w
			if not (wid in peers): continue
			if seat_owner.size() >= want_players:
				still[wid] = true   # no free seat: they stay connected and watch the next match too
				_send(wid, "_rpcz_to_lobby", [g])
				_send(wid, "_rpcz_wait", ["Every seat is taken. You'll watch the next match, and get a seat when one opens.\n" + MENU_LINE])
				continue
			for s in 4:
				if not seat_owner.has(s):
					seat_owner[s] = wid
					break
			_send(wid, "_rpcz_to_lobby", [g])   # (they never saw this session's matches: now they're in its lobby)
		waiting = still
		lobby_sent = ""
		lobby_rules = _rules_now()
		if bot_mode: ready_peers[1] = true
	else:
		seat_owner.clear()
		lobby_rows = []   # (the panel comes up with the host's fresh rows)
	var hud: Variant = main.get("hud")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false   # (results table and after-match buttons: the lobby is up now)
		var mb: Variant = hud.get("match_box")
		if mb is Control:
			for c in (mb as Control).get_children(): c.queue_free()
			(mb as Control).visible = false
	if is_instance_valid(corner_label): corner_label.visible = false
	if is_instance_valid(banner_box) and not halted: banner_box.visible = false
	if is_instance_valid(lobby_layer): lobby_layer.remove_meta("focused")
	_status("Back in the lobby: change fighter if you like, then READY")
	if is_host: _refresh_lobby()
	_show_lobby()
	if bot_mode and not is_host:
		_pick_fighter(1)   # (test runs, e.g. --lobby-test: exercise a fighter change)
		_set_ready(true)

## Your fighter for the next match, from the lobby's < > buttons (dir -1 / +1). Un-readies you.
func _pick_fighter(dir: int) -> void:
	if started or halted: return
	var n: int = FighterDB.defs.size()
	my_char = (my_char + dir + n) % n
	if my_ready: _set_ready(false)
	if is_host:
		wanted_char[1] = my_char
		_refresh_lobby()
	elif _connected():
		rpc_id(1, "_rpcz_pick", my_char)

## Host: the next match's stage, from the lobby's < > buttons (RANDOM, then each stage).
func _pick_stage(dir: int) -> void:
	if not is_host or started or halted: return
	var n: int = Stage.STAGES.size() + 1   # (-1 = random)
	lobby_stage = posmod(lobby_stage + 1 + dir, n) - 1
	main.stage_choice = lobby_stage
	_refresh_lobby()

## Host: MODE pressed in the lobby: the next way to win a round (saved, like the Versus rules screen's MODE); the
## lobby rules sent to everyone pick it up on the next tick, and the match starts with it.
func _pick_mode() -> void:
	if not is_host or started or halted: return
	GameConfig.set_vs_mode(GameConfig.vs_mode() + 1)
	GameConfig.save_settings()
	_refresh_lobby()
	_show_lobby()

func _connected() -> bool:
	return multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func _name_or(who: int) -> String:
	var n: String = str(wanted_name.get(who, ""))
	return n if n != "" else tr("A player")

# ---------------------------------------------------------------- per-tick
func _physics_process(_delta: float) -> void:
	_flush_outbox()
	if finished_at > 0 and Time.get_ticks_msec() - finished_at > 6000:
		get_tree().quit()   # keep serving inputs a while so slower peers can finish too
		return
	if halted:
		# automated tests: don't sit there until the harness kills us
		if quit_at > 0 and finished_at < 0 and Time.get_ticks_msec() - halted_at > 6000: get_tree().quit()
		return
	if connect_until > 0 and Time.get_ticks_msec() > connect_until and not bot_mode and not _connected():
		_no_answer(join_addr)
		return
	_ping_tick()
	_poll_upnp()
	if not started:
		_lobby_tick()
		return
	if spectating:
		_spec_play()
		main.on_tick(state)
		_update_status()
		return
	# 1) sample local input for frame (now + delay) and send it
	var target := state.frame + 1
	var sched := target + input_delay
	var in_menu: bool = main.get("pause_menu") != null   # online the match runs on under the pause menu
	for s in my_seats:
		if not confirmed[s].has(sched):
			var v: int = 0
			if bots.has(s): v = bots[s].next_input(state)   # CPU seats (filled, taken over, or --bot)
			elif not in_menu: v = HoldAssist.filter(s, LocalInput.read_slot(0), state)   # our one human seat: this machine's P1 devices (HOLD TO GET UP: presses, as a person would make)
			_store(s, sched, v)
	_send_inputs()
	# 2) roll back if a late input contradicted a prediction
	if rollback_to >= 1 and rollback_to <= state.frame:
		_rollback(rollback_to)
	rollback_to = -1
	if halted: return   # the rollback failed
	# 3) advance one frame unless we're too far ahead of someone
	var min_conf := _min_remote_conf()
	sync_lead = lerpf(sync_lead, _sync_lead_now(), 0.08)   # smoothed: jitter alone mustn't trigger stalls
	if _match_over():
		stall_ticks = 0   # the match is decided: hold on its last frame (results; the host may call a rematch)
	elif target - min_conf > MAX_ROLLBACK:
		stats["stalls"] += 1
		limit_stalls += 1
		stall_ticks += 1
	elif _sync_wait():
		stats["stalls"] += 1   # time sync: we're running ahead of a peer, give them a frame
		sync_stalls += 1
		last_sync_stall = state.frame
		stall_ticks = 0
	else:
		_advance()
		stall_ticks = 0
	_confirm_checksums()
	if halted: return   # out of sync
	if is_host: _spec_tick()
	main.on_tick(state)
	_update_status()
	if shot_path != "" and shot_frame > 0 and state.frame >= shot_frame: _take_shot()
	if is_host and lobby_test_at > 0 and state.frame >= lobby_test_at:
		lobby_test_at = -1   # (--lobby-test: back to the lobby once, on the next stage; the clients re-pick and READY)
		print("[net] LOBBYTEST back to the lobby at frame %d" % state.frame)
		request_lobby()
		_pick_stage(1)
		return
	if quit_at > 0 and finished_at < 0 and state.frame >= quit_at and _min_remote_conf() >= quit_at:
		finished_at = Time.get_ticks_msec()
		_report()

## The match was won (main.match_point: first to MATCH_WINS round wins): stop advancing. Automated test runs
## (--quit-at) keep playing rounds as they always did, so their RESULT line still comes at the frame asked for.
func _match_over() -> bool:
	return quit_at <= 0 and main.match_point(state)

func _store(s: int, f: int, v: int) -> void:
	confirmed[s][f] = v
	while confirmed[s].has(last_conf[s] + 1): last_conf[s] += 1

## A remote input arrived (from a packet or a drop notice).
func _receive(s: int, f: int, v: int) -> void:
	if f <= last_conf[s] or confirmed[s].has(f): return
	_store(s, f, v)
	if used[s].has(f) and used[s][f] != v:
		rollback_to = f if rollback_to < 0 else mini(rollback_to, f)

func _input_for(s: int, f: int) -> int:
	if drop_from[s] >= 0 and f > drop_from[s]: return 0   # that player left
	if confirmed[s].has(f): return confirmed[s][f]
	# predict: last confirmed input for that seat
	var lc := mini(last_conf[s], f - 1)
	return confirmed[s].get(lc, 0)

func _advance() -> void:
	var f := state.frame + 1
	var inp := PackedByteArray([0, 0, 0, 0])
	for s in 4:
		inp[s] = _input_for(s, f)
		used[s][f] = inp[s]
	Sim.step(state, inp)
	# write the snapshot over the one it replaces (a re-simulated frame) or a pooled one: building a SimState is a
	# large part of a clone's cost
	var dst: SimState = snaps.get(f)
	if dst == null and not _snap_pool.is_empty(): dst = _snap_pool.pop_back()
	snaps[f] = state.clone(dst)
	if f == quit_at: final_sum = state.checksum()
	# forget history we can never roll back to
	var old := f - MAX_ROLLBACK - 8
	if snaps.has(old):
		_snap_pool.append(snaps[old])
		snaps.erase(old)
	for s in 4:
		if used[s].has(old): used[s].erase(old)
		if confirmed[s].has(old - 120): confirmed[s].erase(old - 120)

func _rollback(from: int) -> void:
	var now := state.frame
	var depth := now - from + 1
	if not snaps.has(from - 1):
		push_error("ROLLBACK FAILED: missing snapshot for frame %d (now at %d) — this peer can't stay in step any more" % [from - 1, now])
		rollback_failed = true
		_fail()
		return
	state = snaps[from - 1].clone(_snap_pool.pop_back() if not _snap_pool.is_empty() else null)
	stats["rollbacks"] += 1
	stats["resim_frames"] += depth
	stats["max_rb"] = maxi(stats["max_rb"], depth)
	while state.frame < now: _advance()

func _min_remote_conf() -> int:
	var m := CONF_ALL
	for s in 4:
		if s in my_seats: continue
		m = mini(m, last_conf[s])
	return m

## Time sync runs along the star's edges only: the host against each client, a client against the host
## (whose own packets come straight from it). Clients line up with the host, so they line up with each other.
## My advantage over peer `p`: how far my frame is past the last frame it reported.
func _adv_over(p: int) -> int:
	if not peer_frame.has(p): return 0
	return state.frame - int(peer_frame[p])

## GGPO-style: both sides of an edge see the same latency, so (mine - theirs) / 2 is the real lead.
## The largest lead over any direct peer (0 if we're behind everyone: then they wait for us).
func _sync_lead_now() -> float:
	var lead := 0.0
	for p in peer_adv:
		if not peer_frame.has(p): continue
		var their: int = peer_adv[p]
		lead = maxf(lead, (_adv_over(p) - their) / 2.0)
	return lead

## Give a frame back when we're more than SYNC_DEADZONE frames ahead, proportionally: one stall every 60 / lead frames
## (between every 8th and every 60th frame). Small corrections, so the two sides of an edge don't
## overshoot and take turns waiting for each other.
func _sync_wait() -> bool:
	if sync_lead < SYNC_DEADZONE: return false
	var every := clampi(int(60.0 / sync_lead), 8, 60)
	return state.frame - last_sync_stall >= every

# ---------------------------------------------------------------- networking
## What peer `p` has told us it has of seat `s` (highest contiguous confirmed frame).
func _ack_of(p: int, s: int) -> int:
	if not peer_ack.has(p): return input_delay   # frames 1..input_delay are implicitly zero for everyone
	var a: PackedInt32Array = peer_ack[p]
	return a[s]

func _note_acks(from: int, acks: PackedInt32Array) -> void:
	if acks.size() != 4: return
	var a := PackedInt32Array([input_delay, input_delay, input_delay, input_delay])
	if peer_ack.has(from): a = peer_ack[from]
	for s in 4: a[s] = maxi(a[s], acks[s])
	peer_ack[from] = a

## Peers that own a seat in this match (host only; skips refused / late connections).
func _seat_peers() -> Array[int]:
	var out: Array[int] = []
	for s in seat_owner.keys():
		var o: int = seat_owner[s]
		if o > 1 and not out.has(o): out.append(o)
	return out

func _send_inputs() -> void:
	var acks := last_conf.duplicate()
	if is_host:
		for id in _seat_peers():
			var adv := _adv_over(id)   # (each client gets our lead over *it*)
			for s in 4:
				var o: int = seat_owner.get(s, 0)
				if o <= 0 or o == id: continue   # empty / left / their own seat
				_send_seat(id, s, adv, acks)
	else:
		var adv := _adv_over(1)
		for s in my_seats: _send_seat(1, s, adv, acks)

## One packet of seat `s` for peer `p`: every frame `p` hasn't acked yet (up to MAX_RESEND),
## so lost packets are re-sent until they get through. Empty packets still carry our acks.
## Our own seats carry our frame and our advantage over `p` (time sync); relayed seats carry the
## owner's last frame and no advantage (the clients sync to the host only).
func _send_seat(p: int, s: int, my_adv: int, acks: PackedInt32Array) -> void:
	if drop_from[s] >= 0 or last_conf[s] >= CONF_ALL: return
	var mine: bool = s in my_seats
	if not mine and not remote_frame.has(s): return   # nothing heard from its owner yet
	var lo: int = maxi(1, _ack_of(p, s) + 1)
	var hi: int = mini(last_conf[s], lo + MAX_RESEND - 1)
	var bytes := PackedByteArray()
	for f in range(lo, hi + 1): bytes.append(confirmed[s].get(f, 0))
	var sf: int = state.frame if mine else int(remote_frame[s])
	var sa: int = my_adv if mine else 0
	_send(p, "_rpc_inputs", [gen, s, lo, bytes, sf, sa, acks])

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_inputs(g: int, seat: int, start: int, bytes: PackedByteArray, sender_frame: int, sender_adv: int, acks: PackedInt32Array = PackedInt32Array()) -> void:
	var from := multiplayer.get_remote_sender_id()
	if g != gen: return   # from the previous match (or the next one, before its rematch call arrived): it gets re-sent
	if seat < 0 or seat > 3: return
	if is_host:
		if seat_owner.get(seat, -1) != from: return   # can't drive someone else's seat
	elif from != 1: return
	_note_acks(from, acks)
	if drop_from[seat] >= 0: return
	remote_frame[seat] = maxi(int(remote_frame.get(seat, 0)), sender_frame)
	if is_host or seat_owner.get(seat, 0) == 1:   # straight from the peer that simulates it (not relayed)
		peer_frame[from] = maxi(int(peer_frame.get(from, 0)), sender_frame)
		peer_adv[from] = sender_adv
	# (inputs that arrive before our start are dropped: we haven't acked them, so they come again)
	if not started or seat in my_seats: return
	# a sane packet only: at most MAX_RESEND frames, about now. A modified peer could otherwise send millions of
	# frames, or frames far in the future, and have this machine store a dictionary entry for each (2026-11-27)
	if bytes.size() > MAX_RESEND or start < 0 or start > state.frame + MAX_ROLLBACK + MAX_DELAY + 240: return
	var before: int = last_conf[seat]
	for i in bytes.size(): _receive(seat, start + i, bytes[i])
	if is_host and last_conf[seat] > before:
		# relay the new frames to everyone else right away (each gets what it's missing)
		var my_acks := last_conf.duplicate()
		for id in _seat_peers():
			if id != from: _send_seat(id, seat, 0, my_acks)

func _confirm_checksums() -> void:
	# a frame is final once every seat's input for it is confirmed
	var fully := CONF_ALL
	for s in 4: fully = mini(fully, last_conf[s])
	fully = mini(fully, state.frame)
	var f := (fully / SYNC_EVERY) * SYNC_EVERY
	if f <= 0 or checks.has(f) or not snaps.has(f): return
	checks[f] = snaps[f].checksum()
	_send_all("_rpc_check", [gen, f, checks[f]])
	_compare(f)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_check(g: int, f: int, sum: int) -> void:
	var from := multiplayer.get_remote_sender_id()
	# only a player's checksum counts (a watcher, a peer being turned away, or a client writing to another client
	# directly could otherwise stop everyone's match with a made-up "out of sync"), and only for frames near now
	if is_host:
		if not from in _seat_peers(): return
	elif from != 1: return
	if f < 0 or f % SYNC_EVERY != 0 or (state != null and absi(f - state.frame) > 900): return
	if is_host:
		for id in _seat_peers():
			if id != from: _send(id, "_rpc_check_relay", [g, from, f, sum])
	if g != gen: return   # another match's frame numbers: nothing to compare
	if not remote_checks.has(f): remote_checks[f] = {}
	remote_checks[f][from] = sum
	_compare(f)

@rpc("authority", "call_remote", "reliable")
func _rpc_check_relay(g: int, origin: int, f: int, sum: int) -> void:
	if g != gen: return
	if f < 0 or f % SYNC_EVERY != 0 or (state != null and absi(f - state.frame) > 900): return
	if not remote_checks.has(f): remote_checks[f] = {}
	remote_checks[f][origin] = sum
	_compare(f)

func _compare(f: int) -> void:
	if not checks.has(f) or not remote_checks.has(f): return
	var bad := false
	for id in remote_checks[f]:
		if remote_checks[f][id] != checks[f]:
			stats["desyncs"] += 1
			push_error("DESYNC at frame %d: mine %d, peer %d has %d" % [f, checks[f], id, remote_checks[f][id]])
			bad = true
	remote_checks.erase(f)
	if bad: _fail()

func _send(id: int, method: String, args: Array) -> void:
	if not _can_send(id): return
	if lag_ms <= 0 and jitter_ms <= 0 and loss <= 0.0:
		callv("rpc_id", [id, method] + args)
		return
	if loss > 0.0 and method in ["_rpc_inputs", "_rpcz_spec"] and randf() < loss: return
	var delay := lag_ms + randi_range(0, jitter_ms)
	var at: int = Time.get_ticks_msec() + delay
	if not method in ["_rpc_inputs", "_rpcz_ping", "_rpcz_pong", "_rpcz_spec", "_rpcz_spec_ack"]:
		# reliable messages keep their order through the jitter, as they would on a real connection
		at = maxi(at, int(last_rel.get(id, 0)))
		last_rel[id] = at
	outbox.append([at, id, method, args])

func _can_send(id: int) -> bool:
	if multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return id in multiplayer.get_peers()   # (a peer that just left)

func _send_all(method: String, args: Array) -> void:
	var to: Array = _seat_peers() if is_host else Array(multiplayer.get_peers())   # (not players waiting for the next match)
	for id in to: _send(id, method, args)

func _flush_outbox() -> void:
	if outbox.is_empty(): return
	var now := Time.get_ticks_msec()
	var keep := []
	for e in outbox:
		if e[0] <= now:
			var to: int = e[1]
			if _can_send(to): callv("rpc_id", [to, e[2]] + e[3])
		else: keep.append(e)
	outbox = keep

# ---------------------------------------------------------------- spectators
## Host: peer `who` watches from spec_state's current frame (a mid-match joiner, or a watcher at a rematch).
func _spec_add(who: int) -> void:
	if spec_state == null: return
	spectators[who] = spec_state.frame
	var names: Array = []
	for sl in 4: names.append(str(main.slots[sl].get("name", "")))
	_send(who, "_rpcz_spectate", [gen, ReplayStore.state_to_dict(spec_state), start_chars, names, start_stage, start_rules])

## Host, every tick: step spec_state over every frame all four seats have confirmed (dropped / empty seats are
## zero, as in the match), then send each watcher what it hasn't acked.
func _spec_tick() -> void:
	if spec_state == null: return
	var lim := CONF_ALL
	for s in 4: lim = mini(lim, last_conf[s])
	var n := 0
	while spec_state.frame < lim and n < 8:
		if quit_at <= 0 and main.match_point(spec_state): break   # (the match is decided: watchers stop there too, as the players do, so they see the result; they used to play on into a new round)
		var f := spec_state.frame + 1
		var inp := PackedByteArray([0, 0, 0, 0])
		for s in 4: inp[s] = _input_for(s, f)
		spec_inputs[f] = inp
		Sim.step(spec_state, inp)
		if bot_mode and f % 300 == 0 and not spectators.is_empty(): print("[net] SPECHOST specsum@%d=%d" % [f, spec_state.checksum()])
		n += 1
	var low := spec_state.frame - SPEC_KEEP
	for w in spectators.keys(): low = mini(low, int(spectators[w]))
	for k in spec_inputs.keys():
		if int(k) <= low: spec_inputs.erase(k)
	for w in spectators.keys():
		var from: int = int(spectators[w]) + 1
		if from > spec_state.frame or not spec_inputs.has(from): continue
		var bytes := PackedByteArray()
		var f2 := from
		while f2 <= spec_state.frame and f2 < from + MAX_RESEND:
			bytes.append_array(spec_inputs[f2])
			f2 += 1
		_send(int(w), "_rpcz_spec", [gen, from, bytes])

## Watcher, every tick: play the received frames, a jitter buffer behind (two a tick when far behind, none
## when it runs dry), and ack what has arrived.
func _spec_play() -> void:
	var behind := spec_last - state.frame
	if not spec_playing and behind >= SPEC_BUFFER: spec_playing = true
	if spec_playing and behind <= 0: spec_playing = false   # (ran dry: fill the buffer again)
	var steps := 0
	if spec_playing: steps = 2 if behind > SPEC_BUFFER * 3 else 1
	for k in steps:
		if quit_at <= 0 and main.match_point(state): break   # (hold on the decided match, with its result up)
		var f := state.frame + 1
		if not spec_buf.has(f): break
		Sim.step(state, spec_buf[f])
		spec_buf.erase(f)
		if bot_mode and f % 300 == 0: print("[net] SPEC specsum@%d=%d" % [f, state.checksum()])
	if Engine.get_physics_frames() % 6 == 0: _send(1, "_rpcz_spec_ack", [gen, spec_last])

# ---------------------------------------------------------------- UI / test hooks
func _status(t: String) -> void:
	print("[net] ", t)
	status_until = Time.get_ticks_msec() + 6000
	if is_instance_valid(status_label): status_label.text = t

func _show_banner(t: String) -> void:
	if not is_instance_valid(banner): return
	banner.text = t
	banner_box.visible = true

## Stop the match for good with a message in the middle of the screen. (The pause menu still
## works on top of it and has "Back to title".)
func _halt(t: String) -> void:
	_status(t)
	if halted: return   # keep the first reason on screen
	halted = true
	halted_at = Time.get_ticks_msec()
	if is_instance_valid(lobby_layer):
		lobby_layer.visible = false
		var f := get_viewport().gui_get_focus_owner()
		if f != null and lobby_layer.is_ancestor_of(f): f.release_focus()   # (no hidden lobby button takes A)
	_show_banner(t)

## We're out of step with the others (checksum mismatch, or a rollback we couldn't do).
## Automated tests keep running so every peer still prints its RESULT line.
func _fail() -> void:
	var t := tr("Out of sync with another player — the match was stopped") + "\n" + tr(MENU_LINE)
	if quit_at > 0:
		_show_banner(t)
		return
	_halt(t)

## During the match: debug builds (or F3) get the full ONLINE line; players get messages for a few seconds,
## "Waiting for P2…" when frozen, and "Delay N · Ping X ms" small in the corner.
func _update_status() -> void:
	if spectating:
		if is_instance_valid(status_label) and Time.get_ticks_msec() > status_until: status_label.text = tr("WATCHING: you'll join the lobby after this match  ·  ") + tr(MENU_LINE)
		return
	if halted or not is_instance_valid(status_label): return
	if stall_ticks >= 45:   # we've been frozen ~0.75 s waiting on someone: say who
		if stall_ticks % 15 == 0:
			status_label.text = tr("Waiting for %s…") % _waiting_for()
			status_until = Time.get_ticks_msec() + 1500
		return
	if state.frame % 30 != 0: return
	corner_label.visible = not show_debug
	corner_label.text = _delay_ping_text()
	if show_debug:
		status_label.text = "ONLINE  frame %d  delay %d  ping %s  rollbacks %d (max %d frames)  stalls %d  desyncs %d" % [state.frame, input_delay, _ping_text(), stats["rollbacks"], stats["max_rb"], stats["stalls"], stats["desyncs"]]
	elif Time.get_ticks_msec() > status_until:
		status_label.text = ""

func _delay_ping_text() -> String:
	return tr("Delay %d  ·  Ping %s") % [input_delay, _ping_text()]

## Our ping: a client's to the host; the host's to its slowest client.
func _ping_text() -> String:
	var worst := -1
	for p in pings: worst = maxi(worst, _ping_of(p))
	return "%d ms" % worst if worst >= 0 else "-"

## Recent average round trip to a peer (ms), -1 if nothing measured yet.
func _ping_of(p: int) -> int:
	var a: Array = pings.get(p, [])
	if a.is_empty(): return -1
	var sum := 0
	for v in a: sum += int(v)
	return roundi(float(sum) / a.size())

## The worst recent round trip to a peer (ms), -1 if nothing measured yet. With 4+ samples the
## second worst, so one hiccup (a loading hitch, a Wi-Fi blip) doesn't saddle the match with a big delay.
func _ping_worst(p: int) -> int:
	var a: Array = pings.get(p, []).duplicate()
	if a.is_empty(): return -1
	a.sort()
	return int(a[a.size() - 2]) if a.size() >= 4 else int(a[a.size() - 1])

## Delay (frames) for a round trip of `ms` between the two furthest-apart players.
static func delay_for_ping(ms: int) -> int:
	if ms < 60: return 2
	if ms < 110: return 3
	return clampi(roundi(ms / 2.0 / 16.7), 4, 5)   # ≈ one-way frames

## Host: the input delay to start with. --delay=N wins; else from the measured pings. Inputs between two
## clients go through the host, so what counts is the two slowest clients' round trips added up (one
## client alone: its own round trip).
func _choose_delay() -> int:
	if delay_arg > 0: return delay_arg
	var worst: Array[int] = []
	for p in _seat_peers():
		var w := _ping_worst(p)
		if w >= 0: worst.append(w)
	if worst.is_empty(): return DEFAULT_DELAY
	worst.sort()
	var ms: int = worst[worst.size() - 1]
	if worst.size() >= 2: ms += worst[worst.size() - 2]
	return delay_for_ping(ms)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F3:
		show_debug = not show_debug
		if started and not halted and is_instance_valid(corner_label):
			corner_label.visible = not show_debug
			if not show_debug: status_label.text = ""
		get_viewport().set_input_as_handled()
		return
	if main.get("pause_menu") != null: return
	var pad_btn: int = e.button_index if e is InputEventJoypadButton and e.pressed else -1
	var key: int = e.physical_keycode if e is InputEventKey and e.pressed and not e.echo else -1
	# couldn't join (no answer, turned away) or the host left before a match: A / B / Start / Enter / Esc go
	# straight back to the menu (after a moment, so a press already on its way doesn't skip the message)
	if halted and not started:
		if Time.get_ticks_msec() - halted_at > 600 and (pad_btn in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START] or key in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]):
			get_viewport().set_input_as_handled()
			_leave()
		return
	if started or halted or not is_instance_valid(lobby_layer) or not lobby_layer.visible: return
	# lobby: Enter / pad A toggles READY when no lobby button has the focus (else the button gets it);
	# B: not ready any more, else to LEAVE; a direction with nothing focused (a button vanished): back to READY
	var focused: Control = get_viewport().gui_get_focus_owner()
	if (key in [KEY_ENTER, KEY_KP_ENTER] or pad_btn == JOY_BUTTON_A) and not (focused is BaseButton and focused.is_visible_in_tree()):
		# (a focused button presses on the release: toggling READY here too would undo READY's own press)
		_set_ready(not my_ready)
		get_viewport().set_input_as_handled()
	elif pad_btn == JOY_BUTTON_B:
		if my_ready: _set_ready(false)
		elif is_instance_valid(leave_btn): leave_btn.grab_focus()
		get_viewport().set_input_as_handled()
	elif get_viewport().gui_get_focus_owner() == null and (e.is_action_pressed("ui_up") or e.is_action_pressed("ui_down") or e.is_action_pressed("ui_left") or e.is_action_pressed("ui_right")):
		ready_btn.grab_focus()
		get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- pings
## Every PING_*_MS each side pings the other (host -> every client, client -> host) and times the answer.
## Through _send, so --lag / --jitter count too.
func _ping_tick() -> void:
	var now := Time.get_ticks_msec()
	if now - ping_sent_at < (PING_MATCH_MS if started else PING_LOBBY_MS): return
	ping_sent_at = now
	if is_host:
		for p in _seat_peers(): _send(p, "_rpcz_ping", [now])
	elif multiplayer.multiplayer_peer != null:
		_send(1, "_rpcz_ping", [now])

func _note_ping(from: int, rtt: int) -> void:
	var a: Array = pings.get(from, [])
	a.append(rtt)
	while a.size() > PING_KEEP: a.pop_front()
	pings[from] = a

# ---------------------------------------------------------------- lobby
func _build_lobby() -> void:
	lobby_layer = CanvasLayer.new()
	lobby_layer.layer = 8           # under the status line / banner (9) and the pause menu (10)
	lobby_layer.visible = false
	add_child(lobby_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lobby_layer.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.12, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1300, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var title := UiTheme.title("LOBBY", 52)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	# host: the address(es) to send friends, big, each with a COPY button
	var inv := PanelContainer.new()
	inv.name = "Invite"
	var isb := UiTheme.box(Color(0.09, 0.12, 0.31, 0.94), UiTheme.GOLD, 4, 16, 0)
	isb.content_margin_left = 22; isb.content_margin_right = 22; isb.content_margin_top = 10; isb.content_margin_bottom = 12
	inv.add_theme_stylebox_override("panel", isb)
	v.add_child(inv)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 6)
	inv.add_child(iv)
	iv.add_child(UiTheme.title("INVITE FRIENDS: SEND THEM THE ADDRESS OR THE JOIN CODE", 24, UiTheme.GOLD))
	invite_grid = GridContainer.new()
	invite_grid.columns = 5   # where | address | COPY | join code | COPY
	invite_grid.add_theme_constant_override("h_separation", 22)
	invite_grid.add_theme_constant_override("v_separation", 6)
	iv.add_child(invite_grid)
	invite_help = UiTheme.body("", 19)
	invite_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	invite_help.custom_minimum_size = Vector2(1180, 0)
	invite_help.add_theme_color_override("font_color", UiTheme.CREAM)
	invite_help.add_theme_constant_override("outline_size", 0)
	iv.add_child(invite_help)
	# the next match: stage (the host can change it) and rules
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 20)
	v.add_child(mrow)
	stage_tex = TextureRect.new()
	stage_tex.custom_minimum_size = Vector2(192, 108)
	stage_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	mrow.add_child(stage_tex)
	var mv := VBoxContainer.new()
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mrow.add_child(mv)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 14)
	mv.add_child(srow)
	stage_btns.clear()
	for dir in [-1, 1]:
		var b := Button.new()
		b.text = "<" if dir < 0 else ">"
		b.custom_minimum_size = Vector2(64, 52)
		b.tooltip_text = "Change the stage"
		var d: int = dir
		b.pressed.connect(func(): _pick_stage(d))
		stage_btns.append(b)
	srow.add_child(stage_btns[0])
	stage_lbl = UiTheme.title("", 32, UiTheme.ORANGE)
	stage_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stage_lbl.custom_minimum_size = Vector2(0, 52)
	srow.add_child(stage_lbl)
	srow.add_child(stage_btns[1])
	mode_btn = Button.new()
	mode_btn.custom_minimum_size = Vector2(0, 52)
	mode_btn.tooltip_text = tr("Change how a round is won")
	mode_btn.pressed.connect(_pick_mode)
	srow.add_child(mode_btn)
	rules_lbl = UiTheme.body("", 21, true)
	rules_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mv.add_child(rules_lbl)
	lobby_info = UiTheme.body("", 23, true)
	lobby_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 4)
	v.add_child(grid)
	var widths := [80, 380, 260, 120, 150]
	var heads := ["SEAT", "PLAYER", "FIGHTER", "PING", "READY"]
	for i in 5:
		var h := UiTheme.title(heads[i], 24, UiTheme.ORANGE)
		h.custom_minimum_size = Vector2(widths[i], 0)
		grid.add_child(h)
	lobby_cells.clear()
	for s in 4:
		var row: Array[Label] = []
		for i in 5:
			var l: Label = UiTheme.title("P%d" % (s + 1), 30, UiTheme.p_color(s)) if i == 0 else UiTheme.body("", 26, true)
			l.custom_minimum_size = Vector2(widths[i], 38)
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.clip_text = true
			grid.add_child(l)
			row.append(l)
		lobby_cells.append(row)
	v.add_child(lobby_info)
	lobby_hint = UiTheme.body("", 19, true)
	lobby_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lobby_hint.modulate.a = 0.8
	v.add_child(lobby_hint)
	var bc := CenterContainer.new()
	v.add_child(bc)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 24)
	bc.add_child(buttons)
	# < FIGHTER >: change your fighter here (between matches too)
	fighter_box = HBoxContainer.new()
	fighter_box.add_theme_constant_override("separation", 8)
	buttons.add_child(fighter_box)
	for dir in [-1, 1]:
		var b := Button.new()
		b.text = "<" if dir < 0 else ">"
		b.custom_minimum_size = Vector2(64, 66)
		b.tooltip_text = "Change your fighter"
		var d: int = dir
		b.pressed.connect(func(): _pick_fighter(d))
		fighter_box.add_child(b)
		if dir < 0:
			var fl := UiTheme.body("FIGHTER", 22, true)
			fl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			fighter_box.add_child(fl)
	ready_btn = Button.new()
	ready_btn.custom_minimum_size = Vector2(240, 66)
	ready_btn.pressed.connect(func(): _set_ready(not my_ready))
	buttons.add_child(ready_btn)
	start_btn = Button.new()
	start_btn.text = "START NOW"
	start_btn.custom_minimum_size = Vector2(260, 66)
	start_btn.visible = false
	start_btn.tooltip_text = "Start with the players who are here: CPUs take the empty seats"
	start_btn.pressed.connect(func(): _maybe_start(true))
	buttons.add_child(start_btn)
	leave_btn = Button.new()
	leave_btn.text = "LEAVE"
	leave_btn.custom_minimum_size = Vector2(180, 66)
	leave_btn.pressed.connect(_leave)
	buttons.add_child(leave_btn)
	UiTheme.juice_tree(buttons)
	_show_lobby()

func _leave() -> void:
	multiplayer.multiplayer_peer = null
	GameConfig.args = PackedStringArray()
	get_tree().change_scene_to_file("res://view/menu.tscn")

## READY pressed (or un-pressed). The host notes its own; a client tells the host.
func _set_ready(r: bool) -> void:
	if started or halted: return
	my_ready = r
	if is_host:
		ready_peers[1] = r
		_refresh_lobby()
		_maybe_start()
	elif _connected():
		rpc_id(1, "_rpcz_ready", r)
	_show_lobby()

## Host, every tick before the start: rebuild the lobby state and send it to everyone when it changed
## (joins, leaves, READY, pings, the delay it would pick); test runs start on their own once pings are in.
func _lobby_tick() -> void:
	if is_host:
		_refresh_lobby()
		if bot_mode: _maybe_start()
	if shot_path != "" and shot_frame <= 0 and Time.get_ticks_msec() > maxi(5000, int(OS.get_environment("NET_SHOT_MS"))): _take_shot()

func _refresh_lobby() -> void:
	if not is_host or started: return
	var rows := []
	var free_left: int = want_players - seat_owner.size()   # free seats that still wait for a player
	for s in 4:
		# [kind (0 open, 1 player, 2 CPU, 3 closed), name, fighter, ping ms, ready, peer id]
		if seat_owner.has(s):
			var o: int = seat_owner[s]
			var c: int = int(wanted_char.get(o, -1))
			var nm: String = str(wanted_name.get(o, "")) if wanted_char.has(o) else "joining…"
			rows.append([1, nm, c, -1 if o == 1 else _ping_of(o), bool(ready_peers.get(o, false)), o])
		elif free_left > 0:
			free_left -= 1
			rows.append([0, "", -1, -1, false, 0])
		else:
			rows.append([2 if fill_cpu else 3, "", -1, -1, false, 0])
	lobby_rows = rows
	lobby_delay = _choose_delay()
	lobby_delay_set = delay_arg > 0
	lobby_rules = _rules_now()
	var key := var_to_str([rows, lobby_delay, upnp_line, lobby_stage, lobby_rules])
	if key == lobby_sent: return
	lobby_sent = key
	for p in _seat_peers(): _send(p, "_rpcz_lobby", [rows, lobby_delay, delay_arg > 0, lobby_stage, lobby_rules])
	_show_lobby()

## Fill the lobby panel from lobby_rows.
func _show_lobby() -> void:
	if not is_instance_valid(lobby_layer): return
	lobby_layer.visible = not started and not halted and (is_host or not lobby_rows.is_empty())
	if not lobby_layer.visible: return
	var me := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 1
	var joined := 0
	var n_ready := 0
	for s in 4:
		var cells: Array = lobby_cells[s]
		var r: Array = lobby_rows[s] if s < lobby_rows.size() else [0, "", -1, -1, false, 0]
		var kind: int = r[0]
		var nm: String = r[1]
		var c: int = r[2]
		var ms: int = r[3]
		var rd: bool = r[4]
		var who: int = r[5]
		var cname: Label = cells[1]
		var cfight: Label = cells[2]
		var cping: Label = cells[3]
		var cready: Label = cells[4]
		for i in range(1, 5):
			var cl: Label = cells[i]
			cl.modulate.a = 1.0
		match kind:
			1:
				joined += 1
				if rd: n_ready += 1
				var tag := PackedStringArray()
				if who == me: tag.append(tr("you"))
				if who == 1: tag.append(tr("host"))
				cname.text = (nm if nm != "" else tr("Player %d") % (s + 1)) + ("  (%s)" % ", ".join(tag) if not tag.is_empty() else "")
				cfight.text = str(FighterDB.defs[c]["name"]) if c >= 0 and c < FighterDB.defs.size() else "…"
				cping.text = tr("host") if who == 1 else ("%d ms" % ms if ms >= 0 else "…")
				cready.text = tr("READY") if rd else tr("not ready")
				cready.add_theme_color_override("font_color", Color(0.1, 0.55, 0.2) if rd else Color(UiTheme.INK, 0.55))
			0:
				cname.text = "waiting for a player…"
				cfight.text = ""; cping.text = ""; cready.text = ""
				cname.modulate.a = 0.6
			2:
				cname.text = "CPU"
				cfight.text = "random"; cping.text = ""; cready.text = ""
				cname.modulate.a = 0.8
			_:
				cname.text = "—"
				cfight.text = ""; cping.text = ""; cready.text = ""
				cname.modulate.a = 0.4
	var delay_txt := tr("Input delay %d (%s)") % [lobby_delay, tr("set by the host") if lobby_delay_set else tr("auto")]
	_show_match_info()
	var inv: Control = invite_grid.get_parent().get_parent() as Control
	inv.visible = is_host
	if is_host: _show_invite()
	for b in stage_btns: b.visible = is_host
	if mode_btn != null:
		mode_btn.visible = is_host
		mode_btn.text = tr("MODE") + ": " + tr(str(GameConfig.VS_MODE_NAMES[GameConfig.vs_mode()]))
	if is_host:
		var missing: int = want_players - joined
		if missing > 0:
			lobby_info.text = tr("Waiting for %d more player(s)…   or START NOW to play with who's here (CPUs fill the empty seats)") % missing if joined >= 2 \
				else tr("Waiting for %d more player(s)…") % missing
		else: lobby_info.text = tr("Everyone's here: the match starts when all %d are READY (%d ready)") % [joined, n_ready]
		lobby_hint.text = tr("%s   ·   A / Enter: ready   ·   B: not ready   ·   Start / Esc: menu") % delay_txt
		start_btn.visible = true
		start_btn.disabled = not (_lobby_full() or _can_start_short())
	else:
		lobby_info.text = tr("Connected. The host starts the match when everyone is READY (%d of %d ready).") % [n_ready, joined]
		lobby_hint.text = tr("%s   ·   A / Enter: ready   ·   B: not ready   ·   Start / Esc: menu") % delay_txt
	ready_btn.text = "READY!" if my_ready else "READY"
	if my_ready: ready_btn.add_theme_color_override("font_color", Color(0.1, 0.45, 0.15))
	else: ready_btn.remove_theme_color_override("font_color")
	if not lobby_layer.has_meta("focused") and ready_btn.is_inside_tree() and ready_btn.is_visible_in_tree():
		lobby_layer.set_meta("focused", true)
		ready_btn.grab_focus.call_deferred()

## The next match's stage (thumbnail + name) and rules, from lobby_stage / lobby_rules (the host's, sent with the rows).
func _show_match_info() -> void:
	var st: int = lobby_stage
	if st >= 0 and st < Stage.STAGES.size():
		stage_lbl.text = tr("STAGE: ") + tr(str(Stage.STAGES[st][0])).to_upper()
		var path := "res://assets/ui/stage_%d.jpg" % st
		stage_tex.texture = load(path) if ResourceLoader.exists(path) else null
	else:
		stage_lbl.text = "STAGE: RANDOM"
		stage_tex.texture = load("res://assets/ui/title_bg.jpg") if ResourceLoader.exists("res://assets/ui/title_bg.jpg") else null
	rules_lbl.text = rules_text(lobby_rules)
	var mine := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 1
	var seated := false   # (set once: hiding it for a moment on every refresh took the pad's focus off its buttons)
	for r in lobby_rows:
		if r is Array and (r as Array).size() == 6 and int(r[0]) == 1 and int(r[5]) == mine: seated = true
	if fighter_box.visible != seated: fighter_box.visible = seated

## "First to 2 wins · 3:00 · Items: Normal · Hazards on · Free-for-all" for a start_rules-style array.
static func rules_text(rules: Array) -> String:
	if rules.size() < 4: return ""
	var out := PackedStringArray()
	out.append(TranslationServer.translate("First to 2 wins"))
	var t: int = int(rules[0])
	out.append(TranslationServer.translate("No time limit") if t <= 0 else TranslationServer.translate("%d:%02d rounds") % [t / 60, t % 60])
	var it: int = clampi(int(rules[1]), 0, GameConfig.ITEM_NAMES.size() - 1)
	var items := TranslationServer.translate("Items: ") + TranslationServer.translate(str(GameConfig.ITEM_NAMES[it]))
	if it > 0 and rules.size() > 4 and int(rules[4]) != 63: items += TranslationServer.translate(" (some off)")
	out.append(items)
	out.append(TranslationServer.translate("Hazards on") if int(rules[2]) != 0 else TranslationServer.translate("Hazards off"))
	out.append(TranslationServer.translate("Teams: P1+P3 vs P2+P4") if int(rules[3]) != 0 else TranslationServer.translate("Free-for-all"))
	var party: int = int(rules[9]) if rules.size() > 9 else 0
	if party > 0 and party < Sim.PARTY_NAMES.size(): out.append(TranslationServer.translate("Mode: ") + TranslationServer.translate(str(Sim.PARTY_NAMES[party])))
	elif rules.size() > 8 and int(rules[8]) != 0: out.append(TranslationServer.translate("KO race: respawns, most KOs at time"))
	if rules.size() > 5 and int(rules[5]) != 0:
		var muts := PackedStringArray()
		for i in Sim.MUTATOR_NAMES.size():
			if int(rules[5]) & (1 << i): muts.append(TranslationServer.translate(str(Sim.MUTATOR_NAMES[i]).replace("_", " ")))
		out.append(TranslationServer.translate("Mutators: ") + ", ".join(muts))
	return "  ·  ".join(out)

## Host: what friends type in JOIN: [[label, address or "", copyable], ...] and a short plain help line.
func _invite_lines() -> Array:
	var lines: Array = []
	var help := ""
	var lan := _lan_ips()
	if upnp_state == "ok":
		lines.append(["Internet", "%s:%d" % [upnp_ext, port], true])
		help = tr("Friends far away use the Internet address; friends on your Wi-Fi use Same network.")
	elif upnp_state == "pending":
		lines.append(["Internet", "finding it…", false])
	for a in lan: lines.append(["Same network", "%s:%d" % [a, port], true])
	var ts := _tailscale_ip()
	if ts != "": lines.append(["Tailscale", "%s:%d" % [ts, port], true])
	var others := _other_ips()   # (no private address: a PC on a public address, or a VM; never offer 127.0.0.1)
	if lan.is_empty():
		for a in others: lines.append(["This PC", "%s:%d" % [a, port], true])
	var where: String = lan[0] if not lan.is_empty() else (others[0] if not others.is_empty() else tr("this PC"))
	if upnp_state == "fail":
		if lan.is_empty():
			help = tr("Your router didn't open the port by itself. Friends can try the address above; if it doesn't work, forward UDP port %d to %s in your router's settings, or everyone installs Tailscale (free).") % [port, where]
		else:
			help = tr("Your router didn't open the port by itself, so for now only friends on your Wi-Fi can join. For friends far away: forward UDP port %d to %s in your router's settings, or everyone installs Tailscale (free).") % [port, where]
	elif upnp_state == "cgnat":
		help = tr("Your internet provider shares your public address with others, so friends far away can't reach you directly. Play on the same Wi-Fi, or everyone installs Tailscale (free) and uses the Tailscale address.")
	elif upnp_state == "pending":
		help = tr("Asking your router to open UDP port %d…") % port
	if lines.is_empty(): lines.append(["Only this PC", "%s:%d" % ["127.0.0.1", port], true])   # (no network at all: a second copy on this PC)
	return [lines, help]

func _show_invite() -> void:
	var r: Array = _invite_lines()
	invite_help.text = r[1]
	invite_help.visible = r[1] != ""
	var key := var_to_str(r[0])
	if key == invite_key: return
	invite_key = key
	# (a COPY button with the pad's focus is about to go: the focus moves to the same button in the new rows)
	var f := get_viewport().gui_get_focus_owner()
	var had_focus := -1
	var old_btns: Array = invite_grid.get_children().filter(func(c): return c is Button)
	if f != null and f in old_btns: had_focus = old_btns.find(f)
	for c in invite_grid.get_children():
		invite_grid.remove_child(c)
		c.queue_free()
	var new_btns: Array[Button] = []
	for l in r[0]:
		var lab := UiTheme.body(str(l[0]), 22)
		lab.add_theme_color_override("font_color", UiTheme.CREAM)
		lab.add_theme_constant_override("outline_size", 0)
		lab.custom_minimum_size = Vector2(150, 0)
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		invite_grid.add_child(lab)
		var addr := UiTheme.title(str(l[1]), 34 if bool(l[2]) else 28, UiTheme.GOLD_HI if bool(l[2]) else UiTheme.CREAM)
		addr.custom_minimum_size = Vector2(420, 0)
		addr.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		invite_grid.add_child(addr)
		var code := ""
		if bool(l[2]):
			var pa: Array = parse_address(str(l[1]), port)
			code = JoinCode.encode(str(pa[0]), int(pa[1]))
			new_btns.append(_copy_button(str(l[1]), "Copy the address, then paste it to your friends"))
			invite_grid.add_child(new_btns.back())
		else:
			invite_grid.add_child(Control.new())
		var ch := HBoxContainer.new()
		ch.add_theme_constant_override("separation", 10)
		ch.custom_minimum_size = Vector2(300, 0)
		if code != "":
			var cl := UiTheme.body("code", 20)
			cl.add_theme_color_override("font_color", UiTheme.CREAM)
			cl.add_theme_constant_override("outline_size", 0)
			cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			ch.add_child(cl)
			var ct := UiTheme.title(code, 34, UiTheme.GOLD_HI)
			ct.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			ct.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			ch.add_child(ct)
		invite_grid.add_child(ch)
		if code != "":
			new_btns.append(_copy_button(code, "Copy the join code: friends can type it with a pad"))
			invite_grid.add_child(new_btns.back())
		else:
			invite_grid.add_child(Control.new())
	if had_focus >= 0:
		var to: Control = new_btns[mini(had_focus, new_btns.size() - 1)] if not new_btns.is_empty() else ready_btn
		to.grab_focus.call_deferred()

func _copy_button(text: String, tip: String) -> Button:
	var b := Button.new()
	b.text = "COPY"
	b.custom_minimum_size = Vector2(130, 50)
	b.add_theme_font_size_override("font_size", 22)
	b.tooltip_text = tip
	b.pressed.connect(func():
		DisplayServer.clipboard_set(text)
		b.text = "COPIED!"
		get_tree().create_timer(1.5).timeout.connect(func(): if is_instance_valid(b): b.text = "COPY"))
	UiTheme.juice(b)
	return b

## NET_SHOT=<png>: save what's on screen (lobby or match) and quit — for checking the UI.
func _take_shot() -> void:
	var path := shot_path
	shot_path = ""
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null: img.save_png(path)
	print("[net] screenshot saved to ", path)
	get_tree().quit()

# ---------------------------------------------------------------- UPnP (host)
## Collect the background port mapping's result once it's in, and say how friends can join.
func _poll_upnp() -> void:
	if upnp_job == null or upnp_job.reported or not upnp_job.is_done(): return
	upnp_job.reported = true
	var lan := _lan_ip()
	var ext: String = upnp_job.external
	upnp_ext = ext
	upnp_state = "ok" if upnp_job.ok and ext != "" and not _is_private(ext) else ("cgnat" if upnp_job.ok else "fail")
	if upnp_job.ok and ext != "" and not _is_private(ext):
		upnp_line = "Friends join: %s:%d" % [ext, port]
		if lan != "": upnp_line += "   (same network: %s:%d)" % [lan, port]
	elif upnp_job.ok:
		# mapped, but the router itself sits behind another NAT (CGNAT / double router): no use from outside
		upnp_line = "Your router is behind another network (%s) — friends outside can't reach this port; use Tailscale" % (ext if ext != "" else "no public address")
		if lan != "": upnp_line += ".  Same network: %s:%d" % [lan, port]
	else:
		upnp_line = "Couldn't open the port automatically — forward UDP %d on your router, or use Tailscale" % port
		if lan != "": upnp_line += ".  Same network: %s:%d" % [lan, port]
	var ts := _tailscale_ip()
	if ts != "": upnp_line += "   Tailscale: %s:%d" % [ts, port]
	print("[net] UPnP: ", upnp_line, "" if upnp_job.ok else " (%s)" % upnp_job.error)
	_refresh_lobby()

## This machine's LAN address (192.168.x, then 10.x, then 172.16-31.x), "" if none.
static func _lan_ip() -> String:
	var addrs := IP.get_local_addresses()
	for prefix in ["192.168.", "10.", "172."]:
		for a in addrs:
			var s: String = a
			if not s.begins_with(prefix): continue
			if prefix == "172.":
				var second: int = int(s.split(".")[1])
				if second < 16 or second > 31: continue
			return s
	return ""

## Every private IPv4 address of this machine (192.168.x first, then 10.x, then 172.16-31.x), at most 3.
static func _lan_ips() -> Array:
	var out: Array = []
	var addrs := IP.get_local_addresses()
	for prefix in ["192.168.", "10.", "172."]:
		for a in addrs:
			var s: String = a
			if not s.begins_with(prefix) or s.split(".").size() != 4 or out.has(s): continue
			if prefix == "172.":
				var second: int = int(s.split(".")[1])
				if second < 16 or second > 31: continue
			out.append(s)
	return out.slice(0, 3)

## IPv4 addresses that aren't loopback, link-local or private (a PC with a public address, a VM): up to 2.
static func _other_ips() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		var s: String = a
		if s.split(".").size() != 4 or s.begins_with("127.") or s.begins_with("169.254.") or s.begins_with("100."): continue
		if _lan_ips().has(s) or out.has(s): continue
		out.append(s)
	return out.slice(0, 2)

static func _tailscale_ip() -> String:
	for a in IP.get_local_addresses():
		var s: String = a
		var parts := s.split(".")
		if parts.size() == 4 and parts[0] == "100" and int(parts[1]) >= 64 and int(parts[1]) <= 127: return s
	return ""

static func _is_private(ip: String) -> bool:
	var parts := ip.split(".")
	if parts.size() != 4: return false
	var a: int = int(parts[0])
	var b: int = int(parts[1])
	return a == 10 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31) or (a == 100 and b >= 64 and b <= 127) or a == 127

func _exit_tree() -> void:
	if upnp_job == null: return
	if upnp_job.close() and is_inside_tree() and not get_tree().root.is_queued_for_deletion():
		var keeper := UpnpKeeper.new()
		keeper.job = upnp_job
		get_tree().root.add_child.call_deferred(keeper)
	upnp_job = null

# ---------------------------------------------------------------- lobby / ping rpcs
# (named _rpcz_* and kept last: Godot numbers RPCs in name order, so the older _rpc_* keep their ids and an
# old build still gets the host's "different game version" message instead of garbage)
@rpc("any_peer", "call_remote", "unreliable")
func _rpcz_ping(t: int) -> void:
	var from := multiplayer.get_remote_sender_id()
	if not is_host and from != 1: return
	_send(from, "_rpcz_pong", [t])

@rpc("any_peer", "call_remote", "unreliable")
func _rpcz_pong(t: int) -> void:
	var from := multiplayer.get_remote_sender_id()
	if not is_host and from != 1: return
	var rtt := Time.get_ticks_msec() - t
	if rtt < 0 or rtt > 5000: return
	_note_ping(from, rtt)

@rpc("any_peer", "call_remote", "reliable")
func _rpcz_ready(r: bool) -> void:
	if not is_host or started: return
	var who := multiplayer.get_remote_sender_id()
	if not (who in seat_owner.values()): return
	ready_peers[who] = r
	_refresh_lobby()
	_maybe_start()

@rpc("authority", "call_remote", "reliable")
func _rpcz_lobby(rows: Array, delay: int, delay_set: bool = false, stage: int = 0, rules: Array = []) -> void:
	if started or rows.size() != 4: return
	for r in rows:
		if not (r is Array) or (r as Array).size() != 6: return
	lobby_rows = rows
	lobby_delay = delay
	lobby_delay_set = delay_set
	lobby_stage = clampi(stage, -1, Stage.STAGES.size() - 1)
	lobby_rules = rules
	if is_instance_valid(banner_box) and not halted: banner_box.visible = false   # (the "wait for the next match" notice)
	if not host_named and not bot_mode and join_text != "":   # (RECENT shows the host's name with the address)
		for r in rows:
			if int(r[0]) == 1 and int(r[5]) == 1 and str(r[1]) != "":
				host_named = true
				GameConfig.remember_host(join_text, str(r[1]))
	_show_lobby()

## A client changed its fighter in the lobby (it un-readied itself first).
@rpc("any_peer", "call_remote", "reliable")
func _rpcz_pick(char_id: int) -> void:
	if not is_host or started: return
	var who := multiplayer.get_remote_sender_id()
	if not (who in seat_owner.values()): return
	wanted_char[who] = clampi(char_id, 0, FighterDB.defs.size() - 1)
	ready_peers[who] = false
	_refresh_lobby()

## Host -> a peer that joined mid-match (or a watcher, at a rematch): watch this match from this state.
@rpc("authority", "call_remote", "reliable")
func _rpcz_spectate(g: int, sd: Dictionary, chars: Array, names: Array, stage: int, rules: Array) -> void:
	if halted or (started and not spectating) or chars.size() != 4: return
	gen = g
	for s in 4:
		main.slots[s]["char"] = maxi(int(chars[s]), 0)
		main.slots[s]["kind"] = "human"
		main.slots[s]["name"] = GameConfig.clean_name(str(names[s])) if s < names.size() else ""
	start_chars = chars.duplicate()
	start_stage = stage
	start_rules = rules.duplicate()
	my_seats.clear()
	state = ReplayStore.dict_to_state(sd)
	spec_buf.clear()
	spec_last = state.frame
	spec_playing = false
	spectating = true
	started = true
	if is_instance_valid(lobby_layer): lobby_layer.visible = false
	if is_instance_valid(banner_box) and not halted: banner_box.visible = false
	var hud: Variant = main.get("hud")
	if hud is CanvasLayer: (hud as CanvasLayer).visible = true
	main.start_match(state)
	_status("Watching the match in progress: you'll join the lobby after it")

## Host -> watcher: frames start.. of the match, four inputs each.
@rpc("authority", "call_remote", "unreliable_ordered")
func _rpcz_spec(g: int, start: int, bytes: PackedByteArray) -> void:
	if not spectating or g != gen: return
	for i in bytes.size() / 4:
		var f := start + i
		if f > spec_last and not spec_buf.has(f): spec_buf[f] = bytes.slice(i * 4, i * 4 + 4)
	while spec_buf.has(spec_last + 1): spec_last += 1

## Watcher -> host: everything up to frame f has arrived.
@rpc("any_peer", "call_remote", "unreliable")
func _rpcz_spec_ack(g: int, f: int) -> void:
	if not is_host or g != gen: return
	var who := multiplayer.get_remote_sender_id()
	if spectators.has(who): spectators[who] = maxi(int(spectators[who]), f)

## The host went back to the lobby (or seated us there after we waited out a match).
@rpc("authority", "call_remote", "reliable")
func _rpcz_to_lobby(g: int) -> void:
	if halted or g <= gen: return
	_to_lobby(g)

## We connected while a match was running: wait (connected) for the host to go back to the lobby.
@rpc("authority", "call_remote", "reliable")
func _rpcz_wait(text: String) -> void:
	if started or halted: return
	_status("Waiting for a seat…")
	if is_instance_valid(lobby_layer): lobby_layer.visible = false   # (not seated: the lobby isn't ours to use)
	_show_banner(text)

## Opens (and later removes) the router port mapping on a thread of its own: discovery alone can take
## two seconds, and a router that doesn't answer must never freeze the game. Kept alive in an Engine meta
## list after the session node is gone, until its thread has finished removing the mapping.
class UpnpJob extends RefCounted:
	var port := 0
	var thread := Thread.new()
	var mutex := Mutex.new()
	var done := false
	var ok := false
	var mapped := false
	var release := false
	var reported := false   # (main thread only)
	var external := ""
	var error := ""
	var upnp: UPNP = null

	func start(p: int) -> void:
		port = p
		thread.start(_open)

	func _open() -> void:
		var u := UPNP.new()
		var good := false
		var ext := ""
		var why := ""
		var err := u.discover(2000, 2, "InternetGatewayDevice")
		var gw: UPNPDevice = u.get_gateway() if err == UPNP.UPNP_RESULT_SUCCESS else null
		if gw == null or not gw.is_valid_gateway():
			why = "no UPnP router found (%d)" % err
		else:
			var m := u.add_port_mapping(port, port, "Clobberstone", "UDP", 0)
			if m != UPNP.UPNP_RESULT_SUCCESS:   # some routers only hand out leases that expire
				m = u.add_port_mapping(port, port, "Clobberstone", "UDP", 7200)
			if m != UPNP.UPNP_RESULT_SUCCESS:
				why = "the router refused the mapping (%d)" % m
			else:
				good = true
				ext = u.query_external_address()
		mutex.lock()
		upnp = u
		ok = good
		mapped = good
		external = ext
		error = why
		done = true
		var rel := release
		mutex.unlock()
		if rel and good: _remove()   # the session ended while we were at it

	func _remove() -> void:
		if upnp != null: upnp.delete_port_mapping(port, "UDP")
		mutex.lock()
		mapped = false
		mutex.unlock()

	func is_done() -> bool:
		mutex.lock()
		var d := done
		mutex.unlock()
		return d

	## The session is over: remove the mapping, on a thread (never the caller's). True when that thread
	## (or the still-running _open, which then removes it itself) needs to be kept until it finishes.
	func close() -> bool:
		mutex.lock()
		release = true
		var d := done
		var m := mapped
		mutex.unlock()
		if not d: return true
		thread.wait_to_finish()   # (_open has returned, or is just returning)
		if not m: return false
		thread = Thread.new()
		thread.start(_remove)
		return true

## Holds a closing UpnpJob after the session is gone (a child of the root, so it outlives the scene)
## and joins its thread once it's done, then frees itself.
class UpnpKeeper extends Node:
	var job: UpnpJob

	func _process(_d: float) -> void:
		if job != null and not job.thread.is_alive():
			job.thread.wait_to_finish()
			job = null
			queue_free()

func _waiting_for() -> String:
	var m := _min_remote_conf()
	var who := PackedStringArray()
	for s in 4:
		if s in my_seats or last_conf[s] != m: continue
		who.append("P%d" % (s + 1))
	if who.is_empty(): return tr("the other players")
	return ", ".join(who)

func _report() -> void:
	print("[net] stall breakdown: input limit %d, time sync %d, delay %d, ping %s" % [limit_stalls, sync_stalls, input_delay, _ping_text()])
	print("[net] RESULT role=%s seats=%s frame=%d round=%d wins=%s checksum@%d=%d stats=%s%s" % ["host" if is_host else "client", str(my_seats), state.frame, state.round_no, str(state.wins), quit_at, final_sum, str(stats),
		(" party=%d pts=%s" % [state.party, str(Array(state.pts).map(func(v): return v / 60))]) if state.party != 0 else ""])
