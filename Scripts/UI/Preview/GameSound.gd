# GameSound.gd
# Звук песочницы, как SoundPlayer в игре: звуки по тегам из Content/Sounds/sounds.xml (удары о пол, шаги, всплески,
# звуки инвентаря), громкость по расстоянию до слушателя (головы персонажа): полная ближе 0.4 × range, к range — тишина
# (как near/far у SoundChannel). Под водой всё глушится фильтром низких частот (muffle)
class_name GameSound
extends RefCounted

const BUS = "Game"
const MUFFLED_BUS = "GameMuffled"
const MUFFLE_CUTOFF = 700.0
const MAX_PLAYING = 24

var ui
var host: Node
var tags := {}                          # тег → [{file, volume, range}]
var listener := Vector2.ZERO            # где слушатель (мировые пиксели)
var muffled := false
var enabled := true
var _streams := {}
var _players: Array = []                # играющие звуки

func _init(p_ui, p_host: Node):
	ui = p_ui; host = p_host
	ensure_buses()
	_load_tags()

static func ensure_buses() -> void:
	if AudioServer.get_bus_index(BUS) == -1:
		AudioServer.add_bus()
		var i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS); AudioServer.set_bus_send(i, "Master")
	if AudioServer.get_bus_index(MUFFLED_BUS) == -1:
		AudioServer.add_bus()
		var i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, MUFFLED_BUS); AudioServer.set_bus_send(i, BUS)
		var lowpass = AudioEffectLowPassFilter.new(); lowpass.cutoff_hz = MUFFLE_CUTOFF
		AudioServer.add_bus_effect(i, lowpass)

# Громкость всего приложения (0..1) — главный канал
static func set_master_volume(value: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(value, 0.0001)))
	AudioServer.set_bus_mute(0, value <= 0.001)

func _load_tags() -> void:
	var folder = ui.game_folder() if ui.has_method("game_folder") else ""
	var path = str(folder).path_join("Content/Sounds/sounds.xml")
	if folder == "" or not FileAccess.file_exists(path): return
	var parser = XMLParser.new()
	if parser.open(path) != OK: return
	while parser.read() == OK:
		if parser.get_node_type() != XMLParser.NODE_ELEMENT: continue
		var a = EffectsSim._attrs(parser)
		if not a.has("file"): continue
		var tag = parser.get_node_name().to_lower()
		if tag == "guisound": tag = "gui_" + a.get("guisoundtype", "").to_lower()
		elif tag == "damagesound": tag = "damage_" + a.get("damagesoundtype", "").to_lower()
		if not tags.has(tag): tags[tag] = []
		tags[tag].append({"file": a.file, "volume": a.get("volume", "1").to_float(), "range": a.get("range", "1000").to_float()})

# Звук по тегу (impact_metal_light, footstep_metal, gui_dropitem...) в точке мира
func play_tag(tag: String, pos: Vector2, volume := 1.0) -> AudioStreamPlayer:
	var list: Array = tags.get(tag.to_lower(), [])
	if list.is_empty(): return null
	var s = list.pick_random()
	return play(s.file, pos, s.range, s.volume * volume)

# Звук интерфейса (взять, положить): без расстояния и без приглушения водой
func play_ui(tag: String) -> void:
	var list: Array = tags.get(tag.to_lower(), [])
	if list.is_empty(): return
	var s = list.pick_random()
	play(s.file, listener, 1000.0, s.volume, false)

func play(file: String, pos: Vector2, sound_range := 1000.0, volume := 1.0, muffle := true) -> AudioStreamPlayer:
	if not enabled or file == "": return null
	var gain = attenuation(pos, sound_range) * volume
	if gain <= 0.001: return null
	var stream = _stream(file)
	if stream == null: return null
	_players = _players.filter(func(p): return is_instance_valid(p))
	if _players.size() >= MAX_PLAYING: return null
	var player = AudioStreamPlayer.new(); player.stream = stream
	player.bus = MUFFLED_BUS if muffled and muffle else BUS
	player.volume_db = linear_to_db(gain)
	player.set_meta("muffle", muffle)
	host.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
	_players.append(player)
	return player

# SoundChannel: near = 0.4 × range — полная громкость, дальше линейно до нуля к far = range
func attenuation(pos: Vector2, sound_range: float) -> float:
	var d = pos.distance_to(listener)
	var near = sound_range * 0.4
	if d <= near: return 1.0
	if d >= sound_range: return 0.0
	return 1.0 - (d - near) / maxf(sound_range - near, 0.001)

# Под водой (или снова на воздухе) — уже играющие звуки тоже переключаются
func set_muffled(on: bool) -> void:
	if on == muffled: return
	muffled = on
	for p in _players:
		if is_instance_valid(p) and p.get_meta("muffle", true): p.bus = MUFFLED_BUS if on else BUS

# Зацикленные звуки: играет, пока его просят снова и снова (каждое использование), без новых копий;
# не просили 0.4 с — затихает
var _loops := {}     # ключ → {player, last}

func play_loop(key: String, file: String, pos: Vector2, sound_range := 1000.0, volume := 1.0) -> void:
	var now = Time.get_ticks_msec() / 1000.0
	var entry = _loops.get(key)
	var gain = attenuation(pos, sound_range) * volume
	if entry and is_instance_valid(entry.player):
		entry.last = now; entry.player.volume_db = linear_to_db(maxf(gain, 0.0001)); return
	if not enabled: return
	var stream = _stream(file)
	if stream == null: return
	stream = stream.duplicate()
	if stream is AudioStreamOggVorbis: stream.loop = true
	elif stream is AudioStreamMP3: stream.loop = true
	var player = AudioStreamPlayer.new(); player.stream = stream; player.bus = MUFFLED_BUS if muffled else BUS
	player.volume_db = linear_to_db(maxf(gain, 0.0001)); player.set_meta("muffle", true)
	host.add_child(player); player.play()
	_loops[key] = {"player": player, "last": now}

func update_loops() -> void:
	var now = Time.get_ticks_msec() / 1000.0
	for key in _loops.keys():
		var entry = _loops[key]
		if not is_instance_valid(entry.player) or now - entry.last > 0.4:
			if is_instance_valid(entry.player): entry.player.queue_free()
			_loops.erase(key)

func loops_playing() -> int:
	return _loops.size()

func _stream(file: String) -> AudioStream:
	if _streams.has(file): return _streams[file]
	var stream = ui.load_audio_stream(file)
	if stream == null and FileAccess.file_exists(file):
		match file.get_extension().to_lower():
			"ogg": stream = AudioStreamOggVorbis.load_from_file(file)
			"mp3": stream = AudioStreamMP3.load_from_file(file)
	_streams[file] = stream
	return stream
