shader_type spatial;
// Blood Strike–style reactive Evo energy overlay:
// Sharp aerospace circuit conduits, branching plasma arcs, barrel-vent surge,
// firing-heat glow, and Stage II/III overdrive pulse.
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled;

uniform vec4 col_a : source_color = vec4(0.25, 0.65, 1.0, 1.0);
uniform vec4 col_b : source_color = vec4(0.75, 0.95, 1.0, 1.0);
uniform float level = 1.0;      // 1..7
uniform float surge = 0.0;      // 0..1, spikes on inspect / reload / kill
uniform float heat = 0.0;       // 0..1, firing heat buildup
uniform float streak = 0.0;     // 0..1, reactive killstreak intensity
uniform float gun_len = 0.8;
uniform float z_front = -0.4;
uniform float style = 0.0;      // 0 wolf, 1 dragon, 2 venom, 3 frost

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float speed = 1.0 + streak * 1.1 + heat * 0.85;
	float t = TIME * speed;
	vec3 p = lp / max(gun_len, 0.01);
	float along = (lp.z - z_front) / max(gun_len, 0.01);   // 0 muzzle .. 1 stock

	// Dual sweeping energy pulses from receiver core to muzzle.
	float band1 = fract(along * 2.5 + t * (0.58 + 0.09 * style));
	float flow1 = smoothstep(0.0, 0.04, band1) * (1.0 - smoothstep(0.04, 0.27, band1));
	float band2 = fract(along * 4.5 + t * 0.95 + 0.5);
	float flow2 = smoothstep(0.0, 0.03, band2) * (1.0 - smoothstep(0.03, 0.16, band2)) * 0.55;
	float flow = flow1 + flow2;

	// Diagonal tech conduits + organic warped plasma veins.
	float warp = sin(p.z * 30.0 + t * 1.6) * 0.048;
	float diag_a = abs(fract((p.z + p.y * 0.85 + warp) * 11.5) - 0.5);
	float diag_b = abs(fract((p.z - p.y * 0.85 - warp) * 11.5) - 0.5);
	float lw = 0.03 + 0.018 * streak + 0.014 * surge;
	float conduit = 1.0 - smoothstep(0.0, lw, min(diag_a, diag_b));
	float cell_mask = step(0.4, hash(floor(vec2(p.z * 11.5, p.y * 11.5))));
	float lines = conduit * mix(0.55, 1.0, cell_mask);

	// Extra Overdrive plasma cracks appear across the weapon during Stage II/III streaks.
	float crack_w = abs(sin(p.z * 42.0 + sin(p.y * 55.0 + t * 2.0) * 1.8));
	float cracks = (1.0 - smoothstep(0.0, 0.16, crack_w)) * smoothstep(0.25, 0.75, streak);

	// Theme flicker signature.
	float flick = 1.0;
	if (style < 0.5) {
		flick = 0.65 + 0.8 * step(0.79, hash(vec2(floor(t * 16.0), floor(along * 10.0))));
	} else if (style < 1.5) {
		flick = 0.78 + 0.25 * sin(t * 10.5 + along * 22.0) * sin(t * 5.7 + p.y * 28.0);
	} else if (style < 2.5) {
		flick = 0.72 + 0.28 * sin(t * 3.5 - p.y * 26.0);
	} else {
		flick = 0.82 + 0.18 * sin(t * 1.9 + along * 7.0);
	}

	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.7);
	float lv = clamp(level / 7.0, 0.0, 1.0);
	float muzzle_heat = heat * (1.0 - smoothstep(0.0, 0.44, along));

	float k = lines * (0.42 + 1.15 * flow) * flick * (0.45 + 0.65 * lv + 0.55 * streak);
	k += cracks * (0.65 + 0.65 * flow);
	k += rim * (0.14 + 0.58 * lv + 0.55 * streak + 0.38 * heat);
	k += flow * (0.3 * lv + 0.32 * streak);
	k += muzzle_heat * (0.7 + 0.55 * lines);
	k += step(6.5, level) * (0.06 + 0.06 * sin(t * 3.4 + along * 10.0));
	k += surge * (0.8 + rim * 1.8 + lines * 1.4);

	vec3 c = mix(col_a.rgb, col_b.rgb, 0.5 + 0.5 * sin(along * 10.0 - t * 2.8));
	c = mix(c, vec3(1.0, 0.97, 0.92), clamp(muzzle_heat * 0.45 + surge * 0.35 + streak * 0.18, 0.0, 0.7));
	ALBEDO = c * k;
}
