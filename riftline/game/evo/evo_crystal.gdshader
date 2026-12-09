shader_type spatial;
// Blood Strike Eternal crystal & plasma core shader:
// Parallax inner refraction shimmer, faceted dispersion rim, and overdrive flare.
render_mode specular_schlick_ggx;

uniform vec4 col : source_color = vec4(0.3, 0.7, 1.0, 1.0);
uniform float energy = 1.0;
uniform float flare = 0.0;
uniform float heat = 0.0;
uniform float streak = 0.0;

void fragment() {
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 1.75);
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Internal parallax depth refraction waves.
	vec3 refr = wp - VIEW * 0.04;
	float spd = 2.8 + streak * 2.8 + heat * 3.2;
	float wave_a = 0.5 + 0.5 * sin(TIME * spd + dot(wp, vec3(12.0, 16.0, 10.0)));
	float wave_b = 0.5 + 0.5 * cos(TIME * (spd * 1.35) + dot(refr, vec3(24.0, -19.0, 22.0)));
	float shimmer = mix(0.65, 1.35, wave_a * 0.65 + wave_b * 0.35);

	ALBEDO = col.rgb * 0.14;
	METALLIC = 0.45;
	ROUGHNESS = 0.03;
	float boost = energy * (0.65 + fres * 2.35) * shimmer * (1.0 + streak * 0.8 + heat * 0.65) + flare * 3.1;
	vec3 core_col = mix(col.rgb, vec3(1.0, 0.98, 0.96), clamp(flare * 0.45 + heat * 0.25 + streak * 0.2 + ndv * 0.15, 0.0, 0.6));
	EMISSION = core_col * boost;
}
