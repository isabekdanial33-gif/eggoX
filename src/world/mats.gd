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

## wear: 0 new .. 4 unfinished concrete
static func get_mat(key: String, wear: int = 0) -> Material:
	var ck := "%s@%d" % [key, wear]
	if _cache.has(ck):
		return _cache[ck]
	var m: StandardMaterial3D
	var dark: float = [1.0, 0.93, 0.82, 0.68, 0.55][clampi(wear, 0, 4)]
	match key:
		"wall":
			if wear >= 4:
				m = _mk(key, "step_diff.jpg", 1.6, "stone_nor.jpg", 0.95, Color(0.55, 0.55, 0.53), 1.0)
			else:
				m = _mk(key, "wall_diff.jpg", 2.5, "plaster_nor.jpg", 0.86, Color(dark, dark, dark * 0.97), 0.5)
		"ceiling":
			m = _mk(key, "ceil_diff.jpg", 2.5, "plaster_nor.jpg", 0.92, Color(dark, dark, dark), 0.35)
		"tile":
			if wear >= 4:
				m = _mk(key, "step_diff.jpg", 1.4, "stone_nor.jpg", 0.9, Color(0.5, 0.5, 0.49), 1.0)
			else:
				m = _mk(key, "floor_diff.jpg", 1.2, "stone_nor.jpg", 0.42 + wear * 0.1, Color(dark, dark, dark), 0.3)
		"step":
			m = _mk(key, "step_diff.jpg", 0.8, "stone_nor.jpg", 0.5 + wear * 0.1, Color(dark, dark, dark), 0.35)
		"wood":
			m = _mk(key, "wood_diff.jpg", 1.0, "", 0.45, Color(dark, dark * 0.95, dark * 0.9))
			m.clearcoat_enabled = wear < 2
			m.clearcoat = 0.4
		"steel":
			m = _mk(key, "", 1.0, "", 0.2 + wear * 0.08, Color(0.78, 0.78, 0.8))
			m.metallic = 0.9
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
		"concrete":
			m = _mk(key, "step_diff.jpg", 1.4, "stone_nor.jpg", 0.9, Color(0.48, 0.48, 0.47), 1.0)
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
