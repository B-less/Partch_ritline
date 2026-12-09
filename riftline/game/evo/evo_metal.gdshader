shader_type spatial;
// Blood Strike Ultra-grade armor kit metals & enamels:
// CNC brushed micro-normal grain, crisp studio anisotropic specular highlights,
// illuminated energy conduits, and heat/streak reactive rim flares.
render_mode specular_schlick_ggx, cull_back;

uniform vec4 base_color : source_color = vec4(1.0, 0.8, 0.36, 1.0);
uniform float metal = 1.0;          // 1 polished metal, 0 satin enamel
uniform float rough = 0.18;
uniform float shine = 1.0;
uniform vec4 tint_sky : source_color = vec4(1.0, 0.97, 0.9, 1.0);
uniform vec4 tint_floor : source_color = vec4(0.14, 0.12, 0.1, 1.0);
uniform vec4 glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float veins = 0.0;
uniform float flare = 0.0;
uniform float heat = 0.0;
uniform float streak = 0.0;

varying vec3 lp;
varying vec3 vy;
varying vec3 vz;

void vertex() {
	lp = VERTEX;
	vy = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vz = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

vec3 studio(vec3 r) {
	float y = r.y;
	vec3 sky = mix(tint_sky.rgb * 0.72, tint_sky.rgb * 1.4, smoothstep(0.0, 0.85, y));
	vec3 c = mix(tint_floor.rgb, sky, smoothstep(-0.14, 0.08, y));
	c += vec3(1.9) * exp(-pow((y - 0.05) * 20.0, 2.0));
	c += vec3(1.35) * exp(-pow((y - 0.54) * 7.0, 2.0)) * smoothstep(0.16, 0.9, abs(r.x));
	return c;
}

void fragment() {
	float g_phase = lp.z * 320.0 + lp.y * 85.0;
	float grain = sin(g_phase) * 0.045;
	// Subtle CNC micro-normal perturbation along Z/Y grain.
	NORMAL = normalize(NORMAL - (vz * cos(g_phase) * 0.12 + vy * cos(lp.y * 220.0) * 0.06));

	vec3 n_world = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 v_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 r = reflect(-v_world, n_world);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.4);
	vec3 env = studio(r);

	vec3 base = base_color.rgb * (1.0 + grain);
	vec3 refl = mix(env * (0.05 + 0.58 * fres), env * base, metal);
	ALBEDO = base * mix(1.0, 0.32, metal);
	METALLIC = metal * 0.75;
	ROUGHNESS = clamp(rough + grain * 0.45, 0.05, 0.9);

	vec3 e = refl * shine * mix(0.38, 0.66, metal);
	if (veins > 0.0) {
		float t = TIME * (1.1 + streak * 1.1 + heat * 0.9);
		float w = sin(lp.y * 230.0 + sin(lp.z * 85.0 + lp.x * 45.0) * 2.4);
		float line = 1.0 - smoothstep(0.0, 0.15, abs(w));
		line *= smoothstep(0.15, 0.85, sin(lp.z * 32.0 + lp.y * 45.0) * 0.5 + 0.5);
		float pulse = 0.55 + 0.45 * sin(t * 3.4 + lp.z * 38.0);
		e += glow.rgb * line * veins * (0.7 + pulse + heat * 1.05 + streak * 0.95);
	}
	e += glow.rgb * (flare * (0.75 + fres * 2.4) + fres * (heat * 0.55 + streak * 0.55));
	EMISSION = e;
}
