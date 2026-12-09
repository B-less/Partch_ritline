extends Node3D
const Prof := preload("res://game/util/prof.gd")
## Evo gun effects: themed tracers and impacts, kill bursts, spirit animals made
## of light, the drifting trail particles on the gun, the glowing skin material,
## and the Evo banner ("THUNDER WOLF  -  EVO KILL").
##
## Uses CPU particles throughout: they are cheap for these small counts and run
## on every phone GPU (no float textures needed).

const Evo := preload("res://game/evo/evo.gd")
const Shapes := preload("res://game/evo/evo_shapes.gd")
const SKIN := preload("res://game/evo/evo_skin.gdshader")
const PAINT := preload("res://game/evo/evo_paint.gdshader")

const STYLE := {"wolf": 0.0, "dragon": 1.0, "viper": 2.0, "phoenix": 3.0}

var sfx: Node
var quality: int = 1

var _tracers: Array[Dictionary] = []
var _tracer_next: int = 0
var _bursts: Array[CPUParticles3D] = []
var _burst_next: int = 0
var _big: Array[CPUParticles3D] = []
var _big_next: int = 0
var _pillars: Array[Dictionary] = []
var _pillar_next: int = 0
var _rings: Array[Dictionary] = []
var _ring_next: int = 0
var _spirits: Array[Dictionary] = []
var _banner_layer: CanvasLayer
var _banner: Label
var _banner_sub: Label
var _banner_bar_top: ColorRect
var _banner_bar_bot: ColorRect
var _banner_style: StyleBoxFlat
var _banner_t: float = 10.0

static var _soft: GradientTexture2D
static var _ring_tex: ImageTexture
static var _pillar_tex: GradientTexture2D


# ==============================================================================
# Shared builders (static so the menu and remote players can use them too)
# ==============================================================================

static func soft_texture() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.55))
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 32
		_soft.height = 32
	return _soft


static func glow_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft_texture()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	return m


static func _ramp(a: Color, b: Color, start_alpha: float = 1.0) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(b.r, b.g, b.b, start_alpha))
	g.set_color(1, Color(a.r, a.g, a.b, 0.0))
	g.add_point(0.4, Color(a.r, a.g, a.b, start_alpha * 0.85))
	return g


static func _fade_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.3))
	c.add_point(Vector2(0.2, 1.0))
	c.add_point(Vector2(1.0, 0.0))
	return c


static func _quad(size: float, mat: Material) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = mat
	return q


## Glowing skin, put on top of the gun's own materials. Returns the material so
## the caller can flash it (surge) during inspects and kills.
static func apply_skin(mesh: MeshInstance3D, gun: String, level: int) -> ShaderMaterial:
	if mesh == null:
		return null
	if level <= 0 or not Evo.is_evo(gun):
		mesh.material_overlay = null
		return null
	var th := Evo.theme(gun)
	var mat := ShaderMaterial.new()
	mat.shader = SKIN
	mat.set_shader_parameter("col_a", th["a"])
	mat.set_shader_parameter("col_b", th["b"])
	mat.set_shader_parameter("level", float(level))
	mat.set_shader_parameter("style", float(STYLE.get(th["animal"], 0.0)))
	var aabb := mesh.get_aabb()
	mat.set_shader_parameter("gun_len", maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z)))
	mat.set_shader_parameter("z_front", aabb.position.z)
	mesh.material_overlay = mat
	if level >= 5:
		# Full Evo livery: the gun is repainted, with the glow drawn on top.
		var paint := ShaderMaterial.new()
		paint.shader = PAINT
		paint.set_shader_parameter("style", float(STYLE.get(th["animal"], 0.0)))
		paint.set_shader_parameter("coverage", 1.0)
		paint.set_shader_parameter("gun_len", maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z)))
		paint.set_shader_parameter("z_front", aabb.position.z)
		paint.set_shader_parameter("y_mid", aabb.get_center().y)
		paint.next_pass = mat
		mesh.material_overlay = paint
	return mat


## A spirit animal made of light, facing +Z, about `size` metres tall.
## Particles keep spawning until `emitting` is turned off.
static func make_spirit(gun: String, size: float, dense: bool = true, glow: float = 1.0) -> Node3D:
	var th := Evo.theme(gun)
	var root := Node3D.new()
	root.name = "EvoSpirit"
	root.scale = Vector3.ONE * size * 0.5
	var pts := Shapes.points(String(th.get("animal", "wolf")))
	var core_mat := glow_material()
	var core := CPUParticles3D.new()
	core.name = "Core"
	core.amount = 900 if dense else 560
	core.lifetime = 1.2
	core.local_coords = true
	core.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	core.emission_points = pts
	core.direction = Vector3(0, 1, 0)
	core.spread = 180.0
	core.initial_velocity_min = 0.0
	core.initial_velocity_max = 0.05
	core.gravity = Vector3(0, 0.08, 0)
	core.scale_amount_min = 0.6
	core.scale_amount_max = 1.5
	core.scale_amount_curve = _fade_curve()
	core.color_ramp = _ramp(th["a"], th["b"], glow)
	core.mesh = _quad(0.09, core_mat)
	root.add_child(core)
	var mist_mat := glow_material()
	var mist := CPUParticles3D.new()
	mist.name = "Mist"
	mist.amount = 70 if dense else 36
	mist.lifetime = 1.1
	mist.local_coords = true
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	mist.emission_points = pts
	mist.spread = 180.0
	mist.initial_velocity_min = 0.0
	mist.initial_velocity_max = 0.08
	mist.gravity = Vector3(0, 0.1, 0)
	mist.scale_amount_curve = _fade_curve()
	mist.color_ramp = _ramp(th["a"], th["a"], 0.22 * glow * glow)
	mist.mesh = _quad(0.42, mist_mat)
	root.add_child(mist)
	root.set_meta("mats", [core_mat, mist_mat])
	root.set_meta("emitters", [core, mist])
	return root


static func set_spirit_alpha(spirit: Node3D, a: float) -> void:
	for m: StandardMaterial3D in spirit.get_meta("mats", []):
		m.albedo_color = Color(1, 1, 1, clampf(a, 0.0, 1.0))


static func set_spirit_emitting(spirit: Node3D, on: bool) -> void:
	for e: CPUParticles3D in spirit.get_meta("emitters", []):
		e.emitting = on


## Particles drifting off the gun (sparks, embers, venom bubbles or snow).
## `length` is the gun's length; place the node at the middle of the gun.
static func make_trail(gun: String, length: float) -> CPUParticles3D:
	var th := Evo.theme(gun)
	var p := CPUParticles3D.new()
	p.name = "EvoTrail"
	p.local_coords = false
	p.amount = 28
	p.lifetime = 0.9
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.012, 0.018, length * 0.42)
	p.spread = 180.0
	p.scale_amount_curve = _fade_curve()
	p.color_ramp = _ramp(th["a"], th["b"])
	var size := 0.016
	match String(th["trail"]):
		"spark":
			p.lifetime = 0.35
			p.amount = 34
			p.initial_velocity_min = 0.25
			p.initial_velocity_max = 0.7
			p.gravity = Vector3.ZERO
			p.damping_min = 1.5
			p.damping_max = 3.0
			size = 0.011
		"ember":
			p.direction = Vector3(0, 1, 0)
			p.spread = 40.0
			p.initial_velocity_min = 0.05
			p.initial_velocity_max = 0.2
			p.gravity = Vector3(0, 0.45, 0)
			size = 0.014
		"bubble":
			p.direction = Vector3(0, 1, 0)
			p.spread = 30.0
			p.initial_velocity_min = 0.03
			p.initial_velocity_max = 0.12
			p.gravity = Vector3(0, 0.25, 0)
			p.lifetime = 1.2
			size = 0.02
		_:
			p.direction = Vector3(0, -1, 0)
			p.spread = 60.0
			p.initial_velocity_min = 0.02
			p.initial_velocity_max = 0.08
			p.gravity = Vector3(0, -0.3, 0)
			p.lifetime = 1.3
			size = 0.014
	p.mesh = _quad(size, glow_material())
	return p


# ==============================================================================
# World effects
# ==============================================================================

static func _ring_texture() -> ImageTexture:
	if _ring_tex == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var p := Vector2(x - 31.5, y - 31.5) / 31.5
				var r := p.length()
				var ring := exp(-pow((r - 0.72) * 8.5, 2.0))
				var inner := exp(-pow((r - 0.42) * 12.0, 2.0)) * 0.45
				var a := clampf((ring + inner) * (1.0 - smoothstep(0.92, 1.0, r)), 0.0, 1.0)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
		_ring_tex = ImageTexture.create_from_image(img)
	return _ring_tex


static func _pillar_texture() -> GradientTexture2D:
	if _pillar_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.0))
		g.add_point(0.18, Color(1, 1, 1, 0.95))
		g.add_point(0.55, Color(1, 1, 1, 0.45))
		g.set_color(1, Color(1, 1, 1, 0.0))
		_pillar_tex = GradientTexture2D.new()
		_pillar_tex.gradient = g
		_pillar_tex.fill = GradientTexture2D.FILL_LINEAR
		_pillar_tex.fill_from = Vector2(0.5, 1.0)
		_pillar_tex.fill_to = Vector2(0.5, 0.0)
		_pillar_tex.width = 16
		_pillar_tex.height = 64
	return _pillar_tex


func _ready() -> void:
	for i in 12:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1, 1, 1)
		mi.mesh = box
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.disable_receive_shadows = true
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_tracers.append({"mi": mi, "mat": m, "t": 10.0, "col": Color.WHITE})
	for i in 6:
		_bursts.append(_make_burst(16, 0.4, 0.018))
	for i in 4:
		_big.append(_make_burst(85, 1.05, 0.055))
	for i in 4:
		var pi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.55
		cm.bottom_radius = 0.24
		cm.height = 5.4
		cm.radial_segments = 16
		cm.cap_top = false
		cm.cap_bottom = false
		pi.mesh = cm
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		pm.cull_mode = BaseMaterial3D.CULL_DISABLED
		pm.albedo_texture = _pillar_texture()
		pm.disable_receive_shadows = true
		pi.material_override = pm
		pi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pi.visible = false
		add_child(pi)
		_pillars.append({"mi": pi, "mat": pm, "t": 10.0, "col": Color.WHITE, "base": Vector3.ZERO})
		var ri := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1.0, 1.0)
		ri.mesh = qm
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		rm.cull_mode = BaseMaterial3D.CULL_DISABLED
		rm.albedo_texture = _ring_texture()
		rm.disable_receive_shadows = true
		ri.material_override = rm
		ri.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ri.visible = false
		add_child(ri)
		_rings.append({"mi": ri, "mat": rm, "t": 10.0, "col": Color.WHITE})
	_build_banner()


func _make_burst(amount: int, life: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.direction = Vector3(0, 0, 1)
	p.spread = 70.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 5.0
	p.damping_min = 2.0
	p.damping_max = 5.0
	p.gravity = Vector3(0, -2.0, 0)
	p.scale_amount_curve = _fade_curve()
	p.mesh = _quad(size, glow_material())
	add_child(p)
	return p


## Bright themed beam from the muzzle to where the bullet landed.
func tracer(from: Vector3, to: Vector3, gun: String) -> void:
	var dist := from.distance_to(to)
	if dist < 0.5 or not Evo.is_evo(gun):
		return
	var d: Dictionary = _tracers[_tracer_next]
	_tracer_next = (_tracer_next + 1) % _tracers.size()
	var mi: MeshInstance3D = d["mi"]
	var dir := (to - from) / dist
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var b := Basis.looking_at(dir, up)
	mi.global_transform = Transform3D(b.scaled(Vector3(0.017, 0.017, dist)), from + dir * dist * 0.5)
	mi.visible = true
	d["t"] = 0.0
	d["col"] = (Evo.theme(gun)["b"] as Color)


## Themed spark burst where a bullet hits.
func impact(pos: Vector3, normal: Vector3, gun: String) -> void:
	if not Evo.is_evo(gun):
		return
	var p := _bursts[_burst_next]
	_burst_next = (_burst_next + 1) % _bursts.size()
	_reset_burst(p)
	_fire_burst(p, pos, normal, gun)


func _reset_burst(p: CPUParticles3D) -> void:
	p.spread = 70.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -2.0, 0)


func _fire_burst(p: CPUParticles3D, pos: Vector3, normal: Vector3, gun: String) -> void:
	var th := Evo.theme(gun)
	p.color_ramp = _ramp(th["a"], th["b"])
	var n := normal.normalized() if normal.length() > 0.01 else Vector3.UP
	var up := Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT
	p.global_transform = Transform3D(Basis.looking_at(-n, up), pos + n * 0.02)
	p.restart()


## Themed burst for Evo reload moments: lightning sparks, embers, venom drips
## or frost. `dir` is where it should spray.
func flare(pos: Vector3, dir: Vector3, gun: String, strong: bool) -> void:
	if not Evo.is_evo(gun):
		return
	var th := Evo.theme(gun)
	var p: CPUParticles3D
	if strong:
		p = _big[_big_next]
		_big_next = (_big_next + 1) % _big.size()
	else:
		p = _bursts[_burst_next]
		_burst_next = (_burst_next + 1) % _bursts.size()
	p.spread = 55.0 if strong else 80.0
	match String(th["trail"]):
		"spark":
			p.gravity = Vector3.ZERO
			p.initial_velocity_min = 1.5
			p.initial_velocity_max = 4.5
		"ember":
			p.gravity = Vector3(0, 1.5, 0)
			p.initial_velocity_min = 0.6
			p.initial_velocity_max = 2.5
		"bubble":
			p.gravity = Vector3(0, -3.0, 0)
			p.initial_velocity_min = 0.3
			p.initial_velocity_max = 1.2
		_:
			p.gravity = Vector3(0, -0.8, 0)
			p.initial_velocity_min = 0.4
			p.initial_velocity_max = 2.0
	_fire_burst(p, pos, dir, gun)


## Sound for an Evo reload moment.
func moment_sound(gun: String) -> String:
	match String(Evo.theme(gun).get("animal", "")):
		"wolf":
			return "evo_zap"
		"dragon":
			return "evo_flame"
		"viper":
			return "evo_hiss"
	return "evo_frost"


## Evo kill finisher: twin energy bursts, 3D vortex pillar + shockwave ground ring,
## towering spirit beast (level 6+), Blood Strike banner, and kill chime.
func kill(pos: Vector3, gun: String, level: int, headshot: bool, streak: int = 0) -> void:
	if level < 5 or not Evo.is_evo(gun):
		return
	var th := Evo.theme(gun)
	var p := _big[_big_next]
	_big_next = (_big_next + 1) % _big.size()
	_reset_burst(p)
	p.spread = 180.0
	p.gravity = Vector3(0, 1.8, 0)
	_fire_burst(p, pos, Vector3.UP, gun)
	# Erupt 3D energy vortex pillar + ground shockwave ring.
	var col_a: Color = th["a"]
	var col_b: Color = th["b"]
	var pd: Dictionary = _pillars[_pillar_next]
	_pillar_next = (_pillar_next + 1) % _pillars.size()
	var pm: MeshInstance3D = pd["mi"]
	pm.global_position = pos + Vector3(0.0, 1.4, 0.0)
	pm.scale = Vector3(0.85, 0.1, 0.85)
	pm.visible = true
	pd["t"] = 0.0
	pd["col"] = col_a.lerp(col_b, 0.35)
	pd["base"] = pos
	var rd: Dictionary = _rings[_ring_next]
	_ring_next = (_ring_next + 1) % _rings.size()
	var rm: MeshInstance3D = rd["mi"]
	rm.global_transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-90.0), 0.0, 0.0)), pos + Vector3(0.0, -0.82, 0.0))
	rm.visible = true
	rd["t"] = 0.0
	rd["col"] = col_b
	if level >= 6:
		summon_world(pos, gun, 3.1, 2.2)
	var sub := "EVO HEADSHOT" if headshot else "EVO ELIMINATION"
	if streak >= 4:
		sub += "   •   %dX OVERDRIVE" % streak
	elif streak >= 2:
		sub += "   •   %dX STREAK" % streak
	banner(String(th["name"]), sub, col_a)
	if sfx != null:
		sfx.play("evo_kill", -2.0, 0.04)


## Spirit animal standing in the world (faces the camera, rises and fades).
func summon_world(pos: Vector3, gun: String, size: float, duration: float) -> void:
	var s := make_spirit(gun, size, quality > 0)
	add_child(s)
	s.global_position = pos + Vector3(0, size * 0.4, 0)
	_spirits.append({"node": s, "t": 0.0, "dur": duration, "world": true, "base": s.global_position, "size": size})


## Spirit animal inside the first-person view (child of `parent`, which should
## sit under the camera so the animal faces you).
func summon_view(parent: Node3D, offset: Vector3, gun: String, size: float, duration: float) -> void:
	# Close to the eye the particles overlap a lot, so draw it fainter and thinner.
	var s := make_spirit(gun, size, false, 0.56)
	parent.add_child(s)
	var origin := Vector3(0.05, -0.02, -0.74)
	s.position = origin
	_spirits.append({"node": s, "t": 0.0, "dur": duration, "world": false, "origin": origin, "base": offset, "size": size})
	if sfx != null:
		sfx.play("evo_summon", -3.0, 0.02)


## Removes every running effect at once (used after the loading warm-up).
func clear() -> void:
	for sp: Dictionary in _spirits:
		if is_instance_valid(sp["node"]):
			(sp["node"] as Node).queue_free()
	_spirits.clear()
	for d: Dictionary in _tracers:
		(d["mi"] as MeshInstance3D).visible = false
		d["t"] = 10.0
	for pd: Dictionary in _pillars:
		(pd["mi"] as MeshInstance3D).visible = false
		pd["t"] = 10.0
	for rd: Dictionary in _rings:
		(rd["mi"] as MeshInstance3D).visible = false
		rd["t"] = 10.0
	for p in _bursts + _big:
		p.emitting = false
	_banner_t = 10.0


func banner(title: String, sub: String, col: Color) -> void:
	_banner.text = title
	_banner_sub.text = sub
	var light := col.lightened(0.32)
	_banner.add_theme_color_override("font_color", light)
	_banner.add_theme_color_override("font_outline_color", col.darkened(0.65))
	_banner_bar_top.color = light
	_banner_bar_bot.color = col
	_banner_style.border_color = light
	_banner_t = 0.0


func _build_banner() -> void:
	_banner_layer = CanvasLayer.new()
	_banner_layer.layer = 24
	add_child(_banner_layer)
	var wrap := PanelContainer.new()
	wrap.set_anchors_preset(Control.PRESET_CENTER_TOP)
	wrap.offset_left = -280.0
	wrap.offset_right = 280.0
	wrap.offset_top = 86.0
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_style = StyleBoxFlat.new()
	_banner_style.bg_color = Color(0.04, 0.05, 0.075, 0.86)
	_banner_style.border_width_left = 5
	_banner_style.border_width_right = 5
	_banner_style.border_color = Color(0.4, 0.85, 1.0)
	_banner_style.corner_radius_top_left = 4
	_banner_style.corner_radius_top_right = 4
	_banner_style.corner_radius_bottom_left = 4
	_banner_style.corner_radius_bottom_right = 4
	_banner_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	_banner_style.shadow_size = 10
	wrap.add_theme_stylebox_override("panel", _banner_style)
	_banner_layer.add_child(wrap)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	wrap.add_child(box)

	_banner_bar_top = ColorRect.new()
	_banner_bar_top.custom_minimum_size = Vector2(0, 3)
	_banner_bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_banner_bar_top)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_bottom", 6)
	pad.add_theme_constant_override("margin_left", 18)
	pad.add_theme_constant_override("margin_right", 18)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(pad)

	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", -3)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(inner)

	var font_res := load("res://assets/fonts/Rajdhani-Bold.ttf")
	_banner = Label.new()
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_res is Font:
		_banner.add_theme_font_override("font", font_res)
	_banner.add_theme_font_size_override("font_size", 36)
	_banner.add_theme_constant_override("outline_size", 8)
	inner.add_child(_banner)

	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_res is Font:
		_banner_sub.add_theme_font_override("font", font_res)
	_banner_sub.add_theme_font_size_override("font_size", 18)
	_banner_sub.add_theme_constant_override("outline_size", 5)
	_banner_sub.add_theme_color_override("font_color", Color(0.94, 0.96, 1.0))
	_banner_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	inner.add_child(_banner_sub)

	_banner_bar_bot = ColorRect.new()
	_banner_bar_bot.custom_minimum_size = Vector2(0, 2)
	_banner_bar_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_banner_bar_bot)

	wrap.pivot_offset = Vector2(280, 40)
	wrap.modulate.a = 0.0
	_banner.set_meta("box", wrap)


func _process(delta: float) -> void:
	var _pt := Time.get_ticks_usec()
	_process_body(delta)
	Prof.add("evofx", Time.get_ticks_usec() - _pt)


func _process_body(delta: float) -> void:
	for d: Dictionary in _tracers:
		var t: float = d["t"]
		if t > 1.0:
			continue
		t += delta
		d["t"] = t
		var a := clampf(1.0 - t / 0.17, 0.0, 1.0)
		var c: Color = d["col"]
		(d["mat"] as StandardMaterial3D).albedo_color = Color(c.r, c.g, c.b, a)
		if a <= 0.0:
			(d["mi"] as MeshInstance3D).visible = false
			d["t"] = 10.0
	for pd: Dictionary in _pillars:
		var pt: float = pd["t"]
		if pt > 2.0:
			continue
		pt += delta
		pd["t"] = pt
		var pm: MeshInstance3D = pd["mi"]
		var u := clampf(pt / 1.15, 0.0, 1.0)
		var sy := 0.2 + 1.35 * (1.0 - pow(1.0 - minf(1.0, pt / 0.35), 3.0))
		var sx := 0.9 + u * 0.85
		pm.scale = Vector3(sx, sy, sx)
		pm.rotate_y(delta * 2.2)
		var base: Vector3 = pd["base"]
		pm.global_position = base + Vector3(0.0, sy * 2.2 - 0.5, 0.0)
		var pa := clampf(1.0 - pt / 1.15, 0.0, 1.0)
		var pc: Color = pd["col"]
		(pd["mat"] as StandardMaterial3D).albedo_color = Color(pc.r, pc.g, pc.b, pa * 0.78)
		if u >= 1.0:
			pm.visible = false
			pd["t"] = 10.0
	for rd: Dictionary in _rings:
		var rt: float = rd["t"]
		if rt > 2.0:
			continue
		rt += delta
		rd["t"] = rt
		var rm: MeshInstance3D = rd["mi"]
		var ru := clampf(rt / 0.72, 0.0, 1.0)
		var rs := 0.4 + 4.2 * (1.0 - pow(1.0 - ru, 2.5))
		rm.scale = Vector3(rs, rs, rs)
		var rc: Color = rd["col"]
		(rd["mat"] as StandardMaterial3D).albedo_color = Color(rc.r, rc.g, rc.b, (1.0 - ru) * 0.9)
		if ru >= 1.0:
			rm.visible = false
			rd["t"] = 10.0
	_update_spirits(delta)
	# Blood Strike banner: punchy slam in, brief neon hold, crisp fade.
	var box: Control = _banner.get_meta("box")
	if _banner_t < 3.0:
		_banner_t += delta
		var a := clampf(_banner_t / 0.1, 0.0, 1.0) * clampf((2.2 - _banner_t) / 0.4, 0.0, 1.0)
		box.modulate.a = a
		var s := 1.0 + 0.38 * exp(-_banner_t * 14.0)
		box.scale = Vector2(s, s)
	else:
		box.modulate.a = 0.0


func _update_spirits(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	for i in range(_spirits.size() - 1, -1, -1):
		var sp: Dictionary = _spirits[i]
		var node: Node3D = sp["node"]
		if not is_instance_valid(node):
			_spirits.remove_at(i)
			continue
		var t: float = float(sp["t"]) + delta
		sp["t"] = t
		var dur: float = sp["dur"]
		var size: float = sp["size"]
		# Grow in with a little overshoot, then fade out near the end.
		var grow := clampf(t / 0.35, 0.0, 1.0)
		grow = 1.0 + 2.7 * pow(grow - 1.0, 3.0) + 1.7 * pow(grow - 1.0, 2.0)
		node.scale = Vector3.ONE * size * 0.5 * maxf(0.05, grow)
		var fade := clampf((dur - t) / 0.45, 0.0, 1.0)
		set_spirit_alpha(node, fade)
		if t > dur - 0.5:
			set_spirit_emitting(node, false)
		if bool(sp["world"]):
			var base: Vector3 = sp["base"]
			node.global_position = base + Vector3(0, t * 0.6, 0)
			if cam != null:
				var to_cam := cam.global_position - node.global_position
				to_cam.y = 0.0
				if to_cam.length() > 0.01:
					node.global_basis = Basis.looking_at(-to_cam.normalized(), Vector3.UP).scaled(node.scale)
		else:
			var base_v: Vector3 = sp["base"]
			var origin_v: Vector3 = sp.get("origin", base_v)
			var u := clampf(t / 0.55, 0.0, 1.0)
			var ease_u := 1.0 - pow(1.0 - u, 3.0)
			var pos_v := origin_v.lerp(base_v, ease_u)
			node.position = pos_v + Vector3(sin(t * 1.45) * 0.018, sin(t * 2.2) * 0.012, 0.0)
			node.rotation_degrees = Vector3(sin(t * 1.3) * 3.0, -14.0 * ease_u + sin(t * 1.1) * 4.5, 0.0)
		if t >= dur:
			node.queue_free()
			_spirits.remove_at(i)
