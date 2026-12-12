class_name Mats
## Shared material library. Uses world-space triplanar mapping so procedural geometry
## needs no UVs and textures stay continuous across streamed floors.

const TEX := "res://assets/textures/"
static var _cache: Dictionary = {}

static func _tex(n: String) -> Texture2D:
	var p := TEX + n
	if ResourceLoader.exists(p):
		return load(p)
	return null

static func _tri(m: StandardMaterial3D, tile: float) -> void:
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / tile
	m.uv1_triplanar_sharpness = 4.0

static func _mk(key: String, albedo: String, tile: float, normal: String, rough: float, tint := Color.WHITE, nstr := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = key
	if albedo != "":
		m.albedo_texture = _tex(albedo)
	m.albedo_color = tint
	m.roughness = rough
	if normal != "":
		m.normal_enabled = true
		m.normal_texture = _tex(normal)
		m.normal_scale = nstr
	_tri(m, tile)
	return m

const PBR := "res://assets/textures/pbr/"
const SURFACE_SHADER := preload("res://src/world/surface.gdshader")

## Physically based stairwell surface (src/world/surface.gdshader).
## world = true: world-space box projection (code-built boxes); false: mesh UV in metres (Blender template).
static func _surf(base: String, tile: float, tint: Vector3, bright: float, contrast: float, pivot: float,
		rough_lo: float, rough_hi: float, nstr: float, wear: int, world: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SURFACE_SHADER
	m.set_shader_parameter("albedo_tex", load(PBR + base + "_diff.jpg"))
	m.set_shader_parameter("normal_tex", load(PBR + base + "_nor.jpg"))
	m.set_shader_parameter("rough_tex", load(PBR + base + "_rough.jpg"))
	m.set_shader_parameter("use_world", world)
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("gray_mix", 1.0)
	m.set_shader_parameter("bright", bright)
	m.set_shader_parameter("contrast", contrast)
	m.set_shader_parameter("pivot", pivot)
	m.set_shader_parameter("rough_lo", rough_lo)
	m.set_shader_parameter("rough_hi", rough_hi)
	m.set_shader_parameter("normal_strength", nstr)
	m.set_shader_parameter("grime", [0.0, 0.25, 0.5, 0.8, 1.0][clampi(wear, 0, 4)])
	return m

static func _surface_mat(key: String, wear: int, world: bool) -> ShaderMaterial:
	var raw := wear >= 4
	var m: ShaderMaterial
	match key:
		"wall":
			if raw:
				m = _surf("concrete_wall_004", 1.65, Vector3(1, 1, 0.97), 0.30 / 0.17, 1.6, 0.17, 0.75, 0.95, 1.0, wear, world)
			else:
				m = _surf("painted_plaster_wall", 1.65, Vector3(0.118, 0.142, 0.052), 1.0 / 0.383, 1.6, 0.383, 0.72, 0.9, 0.5, wear, world)
				m.set_shader_parameter("scratch_tex", load("res://assets/textures/scratches.png"))
				m.set_shader_parameter("scratch_amount", 0.3 + 0.12 * wear)
				m.set_shader_parameter("scratch_scale", 0.32)
		"ceiling":
			if raw:
				m = _surf("dirty_concrete", 2.5, Vector3.ONE, 0.32 / 0.236, 1.0, 0.236, 0.8, 0.95, 0.8, wear, world)
			else:
				m = _surf("plastered_wall_04", 2.5, Vector3.ONE, 0.45 / 0.263, 1.5, 0.263, 0.85, 0.95, 0.3, wear, world)
		"tile", "step", "concrete":
			if raw or key == "concrete":
				m = _surf("dirty_concrete", 1.6, Vector3.ONE, 0.3 / 0.236, 1.0, 0.236, 0.75, 0.95, 1.0, wear, world)
			else:
				var target := 0.42 if key == "tile" else 0.46
				m = _surf("concrete_floor_worn_001", 1.8 if key == "tile" else 1.25, Vector3.ONE, target / 0.092, 2.0, 0.092,
					0.2 + wear * 0.08, 0.55 + wear * 0.08, 0.35, wear, world)
	return m

const LM_ALL := "res://assets/lightmaps/storey_all.hdr"
const LM_FRAC := "res://assets/lightmaps/storey_frac.png"
const LM_FRAC2 := "res://assets/lightmaps/storey_frac2.png"
const LM_SCALE := 1.0
const LM_AO := "res://assets/lightmaps/storey_ao.png"
## how much dust collects in the corners of each lightmapped surface
const DIRT := {"wall": 0.55, "ceiling": 0.2, "tile": 0.8, "step": 0.8, "concrete": 0.7, "plastic": 0.35,
	"wood": 0.25, "grout": 0.5, "door": 0.15}
## Flat (untextured) surface that still receives the baked lighting.
static func _flat_lm(col: Color, rough: float, wear: int, tex := "") -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SURFACE_SHADER
	if tex != "":
		m.set_shader_parameter("albedo_tex", _tex(tex))
	m.set_shader_parameter("tint", Vector3(col.r, col.g, col.b))
	m.set_shader_parameter("rough_lo", rough)
	m.set_shader_parameter("rough_hi", rough)
	m.set_shader_parameter("normal_strength", 0.0)
	m.set_shader_parameter("grime", [0.0, 0.1, 0.2, 0.3, 0.4][clampi(wear, 0, 4)])
	return m

static func _lightmapped(m: ShaderMaterial) -> void:
	m.set_shader_parameter("use_lightmap", true)
	m.set_shader_parameter("lm_all", load(LM_ALL))
	m.set_shader_parameter("lm_frac", load(LM_FRAC))
	m.set_shader_parameter("lm_frac2", load(LM_FRAC2))
	m.set_shader_parameter("lm_scale", LM_SCALE)
	if ResourceLoader.exists(LM_AO):
		m.set_shader_parameter("lm_ao", load(LM_AO))

## wear: 0 new .. 4 unfinished concrete. world = false for Blender models (UV in metres);
## lm = true for the storey template, which carries the baked lighting on UV2.
static func get_mat(key: String, wear: int = 0, world: bool = true, lm: bool = false) -> Material:
	var ck := "%s@%d@%s@%s" % [key, wear, world, lm]
	if _cache.has(ck):
		return _cache[ck]
	if key in ["wall", "ceiling", "tile", "step", "concrete"]:
		var sm := _surface_mat(key, wear, world)
		if lm:
			_lightmapped(sm)
			sm.set_shader_parameter("dirt", DIRT.get(key, 0.0))
			if key == "wall":
				sm.set_shader_parameter("waves", 0.35)
		_cache[ck] = sm
		return sm
	if lm:
		var fm: ShaderMaterial = null
		var dk: float = [1.0, 0.93, 0.82, 0.68, 0.55][clampi(wear, 0, 4)]
		match key:
			"black": fm = _flat_lm(Color(0.017, 0.017, 0.019), 0.5, wear)
			"plastic": fm = _flat_lm(Color(0.76, 0.76, 0.74) * dk, 0.35, wear)
			"grout": fm = _flat_lm(Color(0.22, 0.22, 0.215) * dk, 0.9, wear)
			"rubber": fm = _flat_lm(Color(0.05, 0.05, 0.05), 0.7, wear)
			"door": fm = _flat_lm(Color(0.035, 0.037, 0.04), 0.45, wear)
			"wood": fm = _flat_lm(Color(dk, dk * 0.97, dk * 0.94), 0.45, wear, "wood_rail_diff.jpg")   # colour measured on the reference frames
		if fm:
			_lightmapped(fm)
			fm.set_shader_parameter("dirt", DIRT.get(key, 0.0))
			_cache[ck] = fm
			return fm
	var m: StandardMaterial3D
	var dark: float = [1.0, 0.93, 0.82, 0.68, 0.55][clampi(wear, 0, 4)]
	match key:
		"grout":
			m = _mk(key, "", 1.0, "", 0.9, Color(0.22, 0.22, 0.215) * dark)
		"bucket_blue":
			m = _mk(key, "", 1.0, "", 0.45, Color(0.06, 0.25, 0.62))
		"tape":
			m = _mk(key, "", 1.0, "", 0.35, Color(0.62, 0.5, 0.33))
		"rubber":
			m = _mk(key, "", 1.0, "", 0.7, Color(0.05, 0.05, 0.05))
		"door":
			m = _mk(key, "", 1.0, "", 0.45, Color(0.035, 0.037, 0.04))
			m.metallic = 0.6
		"wood":
			m = _mk(key, "wood_rail_diff.jpg", 1.0, "", 0.45, Color(dark, dark * 0.97, dark * 0.94))
			m.clearcoat_enabled = wear < 2
			m.clearcoat = 0.4
		"steel":
			m = _mk(key, "", 1.0, "", 0.18 + wear * 0.08, Color(0.8, 0.8, 0.82))
			m.metallic = 1.0
			m.metallic_specular = 0.6
		"black":
			m = _mk(key, "", 1.0, "", 0.55, Color(0.02, 0.02, 0.022))
		"glass":
			m = _mk(key, "", 1.0, "", 0.04, Color(0.75, 0.85, 0.82, 0.18))
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.metallic = 0.2
		"plastic":
			m = _mk(key, "", 1.0, "", 0.38, Color(0.78, 0.78, 0.76))
		"hall":
			m = _mk(key, "ceil_diff.jpg", 2.5, "plaster_nor.jpg", 0.8, Color(0.7, 0.7, 0.68), 0.3)
		"green_line":
			m = _mk(key, "", 1.0, "", 0.5, Color(0.05, 0.42, 0.18))
		"cardboard":
			m = _mk(key, "", 1.0, "", 0.9, Color(0.45, 0.33, 0.2))
		"board":
			m = _mk(key, "ceil_diff.jpg", 1.0, "", 0.55, Color(0.86, 0.8, 0.7))
		"lid":
			m = _mk(key, "", 1.0, "", 0.4, Color(0.06, 0.2, 0.38))
		"barrel_out":
			m = _mk(key, "", 1.0, "", 0.5, Color(0.42, 0.15, 0.06))
			m.metallic = 0.4
		"barrel_in":
			m = _mk(key, "", 1.0, "", 0.6, Color(0.12, 0.26, 0.46))
		"rust":
			m = _mk(key, "", 1.0, "", 0.8, Color(0.35, 0.18, 0.08))
			m.metallic = 0.3
		"jacket":
			m = _mk(key, "", 1.0, "", 0.85, Color(0.1, 0.13, 0.16))
		"cloth":
			m = _mk(key, "", 1.0, "", 0.9, Color(0.32, 0.3, 0.27))
		"monster":
			m = _mk(key, "", 1.0, "", 0.7, Color(0.015, 0.014, 0.014))
		"rat":
			m = _mk(key, "", 1.0, "", 0.85, Color(0.22, 0.18, 0.15))
		"label":
			m = StandardMaterial3D.new()
			m.albedo_texture = _tex("paint_label.png")
			m.roughness = 0.35
		"exit_sign":
			m = StandardMaterial3D.new()
			m.albedo_texture = _tex("exit_sign.png")
			m.emission_enabled = true
			m.emission_texture = _tex("exit_sign.png")
			m.emission_energy_multiplier = 1.4
		_:
			m = _mk(key, "", 1.0, "", 0.6, Color(1, 0, 1))
	_cache[ck] = m
	return m

## Unique emissive material (lamps, LEDs) — callers animate its energy.
static func emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.3
	return m

static func table(wear: int) -> Dictionary:
	var d := {}
	for k in ["wall", "ceiling", "tile", "step", "wood", "steel", "black", "glass", "plastic", "hall",
			"green_line", "cardboard", "board", "lid", "barrel_out", "barrel_in", "rust", "jacket", "cloth", "concrete", "label"]:
		d[k] = get_mat(k, wear)
	return d
