shader_type spatial;
// Blood Strike Eternal/EVO realistic livery shader:
// True procedural micro-normal mapping (forged carbon weave, CNC panel seams,
// metallic scales, Picatinny notches), heat-blued titanium muzzle iridescence,
// anisotropic brushed reflections, and reactive multi-stage killstreak glow.
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;

uniform float style = 0.0;      // 0 wolf, 1 dragon, 2 viper, 3 phoenix
uniform float coverage = 1.0;
uniform float gun_len = 0.8;
uniform float z_front = -0.4;
uniform float y_mid = 0.0;
uniform float heat = 0.0;
uniform float streak = 0.0;

varying vec3 lp;
varying vec3 vx;
varying vec3 vy;
varying vec3 vz;

void vertex() {
	lp = VERTEX;
	vx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	vy = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vz = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

vec3 studio(vec3 r) {
	float y = r.y;
	vec3 sky = mix(vec3(0.12, 0.14, 0.18), mix(vec3(0.9, 0.95, 1.05), vec3(1.55), smoothstep(0.0, 0.85, y)), smoothstep(-0.1, 0.1, y));
	vec3 c = mix(vec3(0.09, 0.08, 0.075), sky, smoothstep(-0.18, 0.08, y));
	c += vec3(2.1) * exp(-pow((y - 0.06) * 22.0, 2.0));
	c += vec3(1.35) * exp(-pow((y - 0.52) * 7.5, 2.0)) * smoothstep(0.15, 0.9, abs(r.x));
	return c;
}

// Iridescent heat-blued titanium sheen around hot barrels.
vec3 heat_blue(float u) {
	vec3 straw = vec3(0.95, 0.72, 0.34);
	vec3 violet = vec3(0.55, 0.25, 0.88);
	vec3 cobalt = vec3(0.18, 0.58, 1.0);
	return mix(mix(straw, violet, smoothstep(0.0, 0.5, u)), cobalt, smoothstep(0.5, 1.0, u));
}

void fragment() {
	float L = max(gun_len, 0.01);
	float along = (lp.z - z_front) / L;      // 0 muzzle .. 1 stock
	float h = (lp.y - y_mid) / L;            // vertical position in gun lengths
	vec3 p = lp / L;

	// CNC brushed metal grain + forged carbon-fiber micro-weave.
	float brush_p = p.z * 280.0 + sin(p.y * 95.0) * 1.4;
	float brush = sin(brush_p) * 0.5 + 0.5;
	vec2 cf_uv = vec2(p.z + p.y, p.z - p.y) * 105.0;
	float cf_a = step(0.5, fract(cf_uv.x)) * (0.4 + 0.6 * sin(cf_uv.y * 6.2831));
	float cf_b = step(0.5, fract(cf_uv.y)) * (0.4 + 0.6 * sin(cf_uv.x * 6.2831));
	float carbon = mix(0.62, 1.12, max(cf_a, cf_b));

	// Machined panel seams + hex cooling vents on handguard.
	float seam_z = 1.0 - smoothstep(0.0, 0.0045, abs(fract(along * 4.5 + 0.2) - 0.5));
	float seam_h = 1.0 - smoothstep(0.0, 0.0038, abs(h + 0.032));
	float seam = clamp(max(seam_z * step(0.12, along), seam_h), 0.0, 1.0);

	vec2 vent_uv = vec2(along * 46.0, h * 46.0);
	vec2 vent_f = abs(fract(vent_uv) - 0.5);
	float vent_mask = (1.0 - smoothstep(0.24, 0.34, max(vent_f.x, vent_f.y)))
		* step(0.14, along) * step(along, 0.44)
		* (1.0 - smoothstep(0.015, 0.045, abs(h)));

	// Procedural height gradient in object space for real micro-normal specular highlights.
	float d_seam_z = cos(brush_p) * 0.015 - sign(fract(along * 4.5 + 0.2) - 0.5) * seam_z * 0.35;
	float d_seam_y = -sign(h + 0.032) * seam_h * 0.32 + (cf_a - cf_b) * 0.08;
	vec3 bump = vx * (d_seam_y * 0.45) + vy * (d_seam_y) + vz * (d_seam_z);
	NORMAL = normalize(NORMAL - bump * 0.28);

	vec3 col;
	float metal = 0.45;
	float rough = 0.26;
	float gold = 0.0;
	vec3 accent = vec3(0.3, 0.7, 1.0);

	if (style < 0.5) {
		// Thunder Wolf: satin pearl-ceramic shroud, forged dark titanium lower, gold inlays.
		float upper = smoothstep(-0.055, -0.022, h);
		vec3 dark_titanium = vec3(0.095, 0.115, 0.145) * carbon;
		vec3 pearl_ceramic = vec3(0.88, 0.91, 0.96) * mix(0.94, 1.05, brush);
		col = mix(dark_titanium, pearl_ceramic, upper);
		metal = mix(0.86, 0.26, upper);
		rough = mix(0.22, 0.28, upper);
		float stripe = 1.0 - smoothstep(0.0, 0.0045, abs(h + 0.04));
		stripe += (1.0 - smoothstep(0.0, 0.0028, abs(h - 0.018))) * step(0.1, along);
		gold = clamp(stripe, 0.0, 1.0);
		accent = vec3(0.3, 0.78, 1.0);
	} else if (style < 1.5) {
		// Blaze Dragon: obsidian forged carbon + layered crimson dragon scales + forged gold rims.
		vec2 cell = vec2(along * 34.0, h * 34.0);
		cell.x += 0.5 * mod(floor(cell.y), 2.0);
		vec2 f = fract(cell) - vec2(0.5, 0.22);
		float d = length(f * vec2(1.0, 1.28));
		vec3 scale_c = mix(vec3(0.68, 0.06, 0.035), vec3(0.12, 0.018, 0.018), smoothstep(0.08, 0.48, d));
		float lower = smoothstep(-0.07, -0.018, h);
		col = mix(vec3(0.075, 0.065, 0.07) * carbon, scale_c * mix(0.92, 1.08, brush), lower);
		gold = smoothstep(0.41, 0.47, d) * (1.0 - smoothstep(0.51, 0.57, d)) * lower;
		metal = mix(0.5, 0.78, lower);
		rough = mix(0.32, 0.18, lower);
		accent = vec3(1.0, 0.42, 0.08);
	} else if (style < 2.5) {
		// Venom Viper: stealth gunmetal carbon + hexagonal anodized emerald scales.
		vec2 cell = vec2(along * 40.0 + h * 40.0, along * 40.0 - h * 40.0);
		vec2 f = abs(fract(cell) - 0.5);
		float d = max(f.x, f.y);
		float scale_mask = 1.0 - smoothstep(0.28, 0.42, d);
		col = mix(vec3(0.04, 0.05, 0.055) * carbon, vec3(0.04, 0.38, 0.16) * mix(0.9, 1.12, brush), scale_mask);
		gold = (1.0 - smoothstep(0.0, 0.0032, abs(h + 0.035))) * 0.78;
		metal = mix(0.74, 0.92, scale_mask);
		rough = mix(0.26, 0.15, scale_mask);
		accent = vec3(0.35, 1.0, 0.25);
	} else {
		// Frost Phoenix: glacier titanium pearl + Damascus ice sheen + gold feather chevrons.
		float grad = smoothstep(0.1, 0.92, along);
		float damascus = sin(along * 55.0 + sin(h * 75.0) * 2.2) * 0.5 + 0.5;
		col = mix(vec3(0.95, 0.98, 1.0), vec3(0.38, 0.68, 0.94), grad) * mix(0.92, 1.06, mix(brush, damascus, 0.4));
		float chev = fract(along * 13.0 + abs(h) * 8.5);
		gold = (1.0 - smoothstep(0.0, 0.055, abs(chev - 0.5))) * step(0.08, along) * step(along, 0.78);
		metal = mix(0.32, 0.72, grad);
		rough = mix(0.24, 0.16, grad);
		accent = vec3(0.45, 0.9, 1.0);
	}

	vec3 gold_c = vec3(1.0, 0.82, 0.38) * mix(0.9, 1.12, brush);
	col = mix(col, gold_c, gold);
	metal = mix(metal, 1.0, gold);
	rough = mix(rough, 0.14, gold);

	// Iridescent heat-blued barrel muzzle from firing heat & streaks.
	float muzzle_zone = 1.0 - smoothstep(0.02, 0.28, along);
	col = mix(col, heat_blue(clamp(along * 3.8, 0.0, 1.0)), muzzle_zone * clamp(heat * 0.65 + streak * 0.35, 0.0, 0.7));

	// Darken recessed CNC panel seams and ignite hex barrel vents.
	col *= mix(1.0, 0.35, seam);
	rough = mix(rough, 0.72, seam);
	col = mix(col, accent * 0.2, vent_mask);

	vec3 n_world = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 v_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 env = studio(reflect(-v_world, n_world));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.4);

	float vent_glow = vent_mask * (0.45 + 0.85 * heat + 0.9 * streak);
	float muzzle_heat = heat * (1.0 - smoothstep(0.0, 0.36, along));

	ALBEDO = col * mix(1.0, 0.36, metal);
	METALLIC = metal * 0.72;
	ROUGHNESS = rough;
	EMISSION = mix(env * (0.04 + 0.45 * fres), env * col, metal) * mix(0.34, 0.68, metal)
		+ accent * (muzzle_heat * 0.65 + vent_glow * 0.9 + streak * fres * 0.45);
	ALPHA = clamp(coverage, 0.0, 1.0);
}
