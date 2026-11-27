// Photo mode looks (view/photo_mode.gd): a full-screen grade over the 3D picture. Works on every renderer
// (Forward+ and Compatibility), and in the 2x picture's SubViewport the same way.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform int look = 0;          // 0 normal, 1 warm, 2 cool, 3 black & white, 4 high contrast, 5 vignette
uniform float vignette = 0.0;  // 0..1, how dark the corners get

vec3 sat(vec3 c, float k) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	return mix(vec3(l), c, k);
}

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	if (look == 1) {
		c = c * vec3(1.08, 1.0, 0.84) + vec3(0.025, 0.01, 0.0);
		c = sat(c, 1.1);
	} else if (look == 2) {
		c = c * vec3(0.88, 0.98, 1.12) + vec3(0.0, 0.005, 0.02);
		c = sat(c, 0.92);
	} else if (look == 3) {
		float l = dot(c, vec3(0.299, 0.587, 0.114));
		l = clamp((l - 0.5) * 1.15 + 0.5, 0.0, 1.0);
		c = vec3(l);
	} else if (look == 4) {
		c = clamp((c - 0.5) * 1.35 + 0.5, 0.0, 1.0);
		c = sat(c, 1.25);
	}
	if (vignette > 0.0) {
		vec2 d = (SCREEN_UV - 0.5) * vec2(1.0, 0.8);
		float v = smoothstep(0.72, 0.22, length(d));
		c *= mix(1.0, v, vignette);
	}
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
