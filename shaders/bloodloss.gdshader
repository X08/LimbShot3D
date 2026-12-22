shader_type canvas_item;
// Full-screen blur + vignette + desaturation for low blood.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur : hint_range(0.0, 6.0) = 0.0;
uniform float vignette = 0.0;
uniform float desat = 0.0;

void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, blur).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(g), desat);
	float d = distance(SCREEN_UV, vec2(0.5));
	c *= 1.0 - vignette * smoothstep(0.2, 0.8, d);
	COLOR = vec4(c, 1.0);
}
