# AmbientSounds.gd
# Тихие звуки подлодки из файлов игры (sounds.xml: ambient и hull): в песочнице (вкладка Character) — фоновый гул
# Ambient*.ogg по кругу, и время от времени скрип корпуса; на главном экране — только редкие скрипы под музыкой.
# Включается в Options (Ambient sounds)
class_name AmbientSounds
extends Node

const LOOPS = ["Content/Sounds/Ambient/Ambient1.ogg", "Content/Sounds/Ambient/Ambient3.ogg", "Content/Sounds/Ambient/Ambient5.ogg", "Content/Sounds/Ambient/Ambient8.ogg"]
const CREAKS = ["Content/Sounds/Damage/Creak1.ogg", "Content/Sounds/Damage/Creak2.ogg", "Content/Sounds/Damage/Creak3.ogg", "Content/Sounds/Damage/Creak4.ogg",
	"Content/Sounds/Hull/Hull1.ogg", "Content/Sounds/Hull/Hull3.ogg"]
const LOOP_DB = -24.0
const CREAK_DB = -20.0

var ui
var _loop: AudioStreamPlayer
var _creak_in := 6.0

func _init(p_ui):
	ui = p_ui; name = "AmbientSounds"

# Где сейчас звучать: sandbox — гул и скрипы, home — только скрипы, "" — тихо
func where() -> String:
	if not ui.user_settings.ambient_sounds: return ""
	if ui.home_shown: return "home"
	if ui.preview and ui.preview.mode == ItemPreview.Mode.CHARACTER and ui.preview.is_visible_in_tree(): return "sandbox"
	return ""

func _process(delta: float) -> void:
	var place = where()
	if place == "sandbox" and _loop == null: _start_loop()
	elif place != "sandbox" and _loop != null: _stop_loop()
	if place == "": return
	_creak_in -= delta
	if _creak_in <= 0.0:
		_creak_in = randf_range(10.0, 22.0) if place == "sandbox" else randf_range(18.0, 40.0)
		var stream = ui.load_audio_stream(CREAKS.pick_random())
		if stream:
			var p = AudioStreamPlayer.new(); p.stream = stream; p.volume_db = CREAK_DB; p.bus = GameSound.BUS
			add_child(p); p.finished.connect(p.queue_free); p.play()

func _start_loop() -> void:
	var stream = ui.load_audio_stream(LOOPS.pick_random())
	if stream == null: return
	stream = stream.duplicate()
	if stream is AudioStreamOggVorbis: stream.loop = true
	_loop = AudioStreamPlayer.new(); _loop.stream = stream; _loop.volume_db = -50.0; _loop.bus = GameSound.BUS
	add_child(_loop); _loop.play()
	create_tween().tween_property(_loop, "volume_db", LOOP_DB, 2.0)

func _stop_loop() -> void:
	var player = _loop; _loop = null
	var tween = create_tween(); tween.tween_property(player, "volume_db", -50.0, 0.8)
	tween.finished.connect(player.queue_free)

func playing() -> bool:
	return _loop != null
