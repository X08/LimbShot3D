shader_type spatial;
// Colours a limb with the damage zones as seen from the camera.
// The maths mirrors Body.ray_hit() in scripts/body.gd: the zone depends on how close the
// line of sight passes to the limb's centre line (radially) and to its middle (axially).
// Keep radius/half_len/axial_w/limits in sync with the script.

uniform vec4 base_color : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float radius = 0.1;
uniform float half_len = 0.2;
uniform float overlay = 1.0;
uniform float axial_w = 0.35;
uniform vec3 limits = vec3(0.5, 0.8, 1.0);

varying vec3 v_pos;
varying vec3 v_cam;

void vertex() {
	v_pos = VERTEX;
	v_cam = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX[3]).xyz;
}

void fragment() {
	vec3 o = v_cam;
	vec3 d = normalize(v_pos - v_cam);
	vec3 pa = vec3(0.0, -half_len, 0.0);
	vec3 ba = vec3(0.0, 2.0 * half_len, 0.0);
	float e = dot(ba, ba);
	vec3 r = o - pa;
	float dist;
	float ax = 0.0;
	if (e < 1e-6) {
		float s = max(0.0, -dot(r, d));
		dist = length(o + d * s - pa);
	} else {
		float b = dot(d, ba);
		float c = dot(d, r);
		float f = dot(ba, r);
		float denom = e - b * b;
		float u = denom > 1e-6 ? (f - b * c) / denom : 0.5;
		u = clamp(u, 0.0, 1.0);
		float s = max(0.0, u * b - c);
		dist = length(o + d * s - (pa + ba * u));
		ax = (u - 0.5) * sqrt(e) / (0.5 * sqrt(e) + radius);
	}
	float n = sqrt((dist / radius) * (dist / radius) + (axial_w * ax) * (axial_w * ax));
	vec3 zc = vec3(0.2, 0.9, 0.3);
	if (n <= limits.x) {
		zc = vec3(0.95, 0.1, 0.1);
	} else if (n <= limits.y) {
		zc = vec3(1.0, 0.85, 0.1);
	}
	ALBEDO = mix(base_color.rgb, zc, overlay * 0.6);
	ROUGHNESS = 0.85;
}
