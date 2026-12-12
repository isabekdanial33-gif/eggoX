extends Node
## Audio: buses (Music / SFX with stairwell reverb / UI), pooled 3D one-shots, music crossfade.
## Sounds are looked up by base name in res://assets/audio/sfx/ ("step_tile" picks step_tile_1..N).

const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC_DIR := "res://assets/audio/music/"

var _variants: Dictionary = {}
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_cur := ""
var _pool: Array[AudioStreamPlayer3D] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	_music_a = AudioStreamPlayer.new(); _music_a.bus = "Music"; add_child(_music_a)
	_music_b = AudioStreamPlayer.new(); _music_b.bus = "Music"; add_child(_music_b)
	_music_a.finished.connect(_on_music_finished.bind(_music_a))
	_music_b.finished.connect(_on_music_finished.bind(_music_b))
	for i in 24:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = 4.0
		p.max_distance = 40.0
		p.attenuation_filter_cutoff_hz = 6000.0
		add_child(p)
		_pool.append(p)
	Settings.changed.connect(apply_volumes)
	apply_volumes()

func _setup_buses() -> void:
	for n in ["Music", "SFX", "UI"]:
		if AudioServer.get_bus_index(n) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, n)
			AudioServer.set_bus_send(i, "Master")
	var sfx := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(sfx) == 0:
		var rv := AudioEffectReverb.new()
		rv.room_size = 0.85
		rv.damping = 0.35
		rv.wet = 0.28
		rv.dry = 0.9
		rv.spread = 0.8
		rv.predelay_msec = 35.0
		AudioServer.add_bus_effect(sfx, rv)

func apply_volumes() -> void:
	AudioServer.set_bus_volume_db(0, Settings.db(Settings.vol_master))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), Settings.db(Settings.vol_music))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), Settings.db(Settings.vol_sfx))

func stream(name: String, loop := false) -> AudioStream:
	if not _variants.has(name):
		var list: Array = []
		var single := SFX_DIR + name + ".ogg"
		if ResourceLoader.exists(single):
			list.append(single)
		for i in range(1, 9):
			var p := SFX_DIR + "%s_%d.ogg" % [name, i]
			if ResourceLoader.exists(p):
				list.append(p)
		_variants[name] = list
	var l: Array = _variants[name]
	if l.is_empty():
		return null
	var s: AudioStream = load(l.pick_random())
	if loop and s is AudioStreamOggVorbis:
		s = s.duplicate()
		(s as AudioStreamOggVorbis).loop = true
	return s

## One-shot 3D sound at a world position.
func play_at(name: String, pos: Vector3, volume_db := 0.0, pitch_var := 0.08) -> void:
	var s := stream(name)
	if s == null:
		return
	for p in _pool:
		if not p.playing:
			p.stream = s
			p.global_position = pos
			p.volume_db = volume_db
			p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
			p.play()
			return

## Non-positional sound (UI, the player's own body).
func play_ui(name: String, volume_db := 0.0) -> void:
	var s := stream(name)
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s; p.bus = "UI"; p.volume_db = volume_db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func music(name: String, fade := 3.0) -> void:
	if name == _music_cur:
		return
	_music_cur = name
	var path := MUSIC_DIR + name + ".ogg"
	var nxt := _music_b if _music_a.playing else _music_a
	var old := _music_a if nxt == _music_b else _music_b
	if old.playing:
		var tw := create_tween()
		tw.tween_property(old, "volume_db", -60.0, fade)
		tw.tween_callback(old.stop)
	if name == "" or not ResourceLoader.exists(path):
		return
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis:
		s = s.duplicate()
		# in-game ambience is not looped: after each pass comes a random silence (author: music must not get monotonous)
		(s as AudioStreamOggVorbis).loop = not (name.begins_with("stinger") or name.begins_with("ending") or name.begins_with("ambient"))
	nxt.stream = s
	nxt.volume_db = -60.0
	nxt.play()
	var tw2 := create_tween()
	tw2.tween_property(nxt, "volume_db", 0.0, fade)

## An ambient track finished: let the building alone be heard for a while, then play it again.
func _on_music_finished(p: AudioStreamPlayer) -> void:
	var name := _music_cur
	if not name.begins_with("ambient") or p.stream == null:
		return
	await get_tree().create_timer(randf_range(25.0, 70.0)).timeout
	if _music_cur != name or p.playing or (_music_a.playing or _music_b.playing):
		return
	p.volume_db = -60.0
	p.play(0.0)
	create_tween().tween_property(p, "volume_db", 0.0, 6.0)

func stinger(name := "stinger_anomaly") -> void:
	var path := MUSIC_DIR + name + ".ogg"
	if ResourceLoader.exists(path):
		var p := AudioStreamPlayer.new()
		p.stream = load(path); p.bus = "Music"; add_child(p)
		p.finished.connect(p.queue_free)
		p.play()
