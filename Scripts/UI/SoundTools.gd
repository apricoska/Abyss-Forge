# SoundTools.gd
# Звук из Assets (правая кнопка → Sound tools…): форма волны (рисуется, пока звук играет), длина и пик,
# как он звучит под водой и издалека (как в песочнице), громкость и дальность в игре — сразу для всех мест, где он
# используется. Обрезать нельзя: игра читает только OGG, а записывать OGG редактор не умеет
class_name SoundTools
extends PickerWindow

const BUS = "SoundTools"
const CHUNK = 512
static var _waves := {}       # имя ассета → [пики кусков]

var ui
var asset: AssetEntry
var _stream: AudioStream
var _player: AudioStreamPlayer
var _wave: Control
var _info: Label
var _peaks: Array = []
var _capture: AudioEffectCapture
var _volume: HSlider
var _range: SpinBox

func _init(p_ui, p_asset: AssetEntry):
	ui = p_ui; asset = p_asset
	_init_window("Sound: %s" % asset.name, Vector2i(680, 470))
	_stream = ui.load_audio_stream(asset.ref_string())
	_peaks = _waves.get(asset.name, [])
	_ensure_bus()
	var col = UIStyle.vbox(10); set_content(col)
	_info = UIStyle.label("", 13, UIStyle.TEXT_2); col.add_child(_info)
	_wave = Control.new(); _wave.custom_minimum_size = Vector2(0, 120); _wave.clip_contents = true; _wave.name = "Wave"
	_wave.draw.connect(_draw_wave); col.add_child(_wave)
	var row = UIStyle.hbox(8); col.add_child(row)
	row.add_child(UIStyle.button("▶ Play", "Plays it and draws its waveform", func(): _play(BUS, 1.0)))
	row.add_child(UIStyle.button("Underwater", "How it sounds in a flooded room", func(): _play(GameSound.MUFFLED_BUS, 1.0)))
	row.add_child(UIStyle.button("Far away", "At 70% of its range", func(): _play(GameSound.BUS, 0.5)))
	row.add_child(UIStyle.button("■ Stop", "", _stop))
	col.add_child(UIStyle.section("In the game (every place that uses it)"))
	var uses = _sound_uses()
	var first = uses[0][1] if not uses.is_empty() else null
	var vol_row = UIStyle.hbox(8); col.add_child(vol_row)
	vol_row.add_child(UIStyle.label("Volume", 13))
	_volume = HSlider.new(); _volume.min_value = 0.0; _volume.max_value = 2.0; _volume.step = 0.05
	_volume.value = ItemPreview._attr(first, "volume", "1").to_float() if first else 1.0
	_volume.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER; vol_row.add_child(_volume)
	var vol_label = UIStyle.label("×%s" % _volume.value, 12, UIStyle.TEXT_2); vol_label.custom_minimum_size.x = 44; vol_row.add_child(vol_label)
	_volume.value_changed.connect(func(v): vol_label.text = "×%s" % snappedf(v, 0.05))
	var range_row = UIStyle.hbox(8); col.add_child(range_row)
	range_row.add_child(UIStyle.label("Heard up to", 13))
	_range = SpinBox.new(); _range.min_value = 50; _range.max_value = 20000; _range.step = 50; _range.suffix = "px"
	_range.custom_minimum_size.x = 130; _range.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_range.value = ItemPreview._attr(first, "range", "1000").to_float() if first else 1000.0; range_row.add_child(_range)
	var range_note = UIStyle.label("full volume up to 40% of that", 12, UIStyle.TEXT_2); range_note.name = "RangeNote"
	range_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER; range_row.add_child(range_note)
	var apply = UIStyle.button("Apply to %d place%s" % [uses.size(), "" if uses.size() == 1 else "s"], "Sets volume and range on every sound part that uses this file", _apply, "PrimaryButton")
	apply.disabled = uses.is_empty(); apply.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; col.add_child(apply)
	var note = UIStyle.muted("Cutting or re-encoding isn't possible here: the game reads only OGG files, and the editor can't write OGG.", 11)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(note)
	_update_info()
	close_requested.connect(_stop)

static func _ensure_bus() -> void:
	GameSound.ensure_buses()
	if AudioServer.get_bus_index(BUS) != -1: return
	AudioServer.add_bus()
	var i = AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, BUS); AudioServer.set_bus_send(i, "Master")
	AudioServer.add_bus_effect(i, AudioEffectCapture.new())

func _sound_uses() -> Array:
	return ui.current_project.asset_uses(asset).filter(func(u): return u[1].component_name in ["Sound", "ChargeSound", "SnapSound", "ReelSound"])

func _apply() -> void:
	for u in _sound_uses():
		u[1].attributes["volume"] = XMLGenerator._format_number_for_export(snappedf(_volume.value, 0.05))
		u[1].attributes["range"] = XMLGenerator._format_number_for_export(_range.value)
	ui._maybe_take_snapshot(); ui._rebuild_page()
	ui.toast("Volume ×%s and range %d px set on %d sound part%s." % [snappedf(_volume.value, 0.05), _range.value, _sound_uses().size(), "" if _sound_uses().size() == 1 else "s"])

func _play(bus: String, gain: float) -> void:
	_stop()
	if _stream == null: return
	_player = AudioStreamPlayer.new(); _player.stream = _stream; _player.bus = bus; _player.volume_db = linear_to_db(gain)
	add_child(_player); _player.play()
	if bus == BUS:
		_capture = AudioServer.get_bus_effect(AudioServer.get_bus_index(BUS), 0)
		_capture.clear_buffer(); _peaks = []

func _stop() -> void:
	if _player: _player.queue_free()
	_player = null

func _process(_delta: float) -> void:
	if _capture == null or _player == null: return
	var frames = _capture.get_frames_available()
	if frames <= 0: return
	var buffer = _capture.get_buffer(frames)
	var i = 0
	while i < buffer.size():
		var peak = 0.0
		for j in range(i, mini(i + CHUNK, buffer.size())): peak = maxf(peak, maxf(absf(buffer[j].x), absf(buffer[j].y)))
		_peaks.append(peak); i += CHUNK
	_waves[asset.name] = _peaks
	_update_info(); _wave.queue_redraw()
	if not _player.playing: _capture = null

func _update_info() -> void:
	var length = _stream.get_length() if _stream else 0.0
	var peak = _peaks.max() if not _peaks.is_empty() else 0.0
	_info.text = "%s · %s s · %s%s" % [asset.name, snappedf(length, 0.01), "embedded" if asset.embedded else "linked file",
		(" · peak %d%%" % roundi(peak * 100.0) + (" (louder than full scale: it may crackle in the game)" if peak > 1.0 else "")) if not _peaks.is_empty() else " · press Play to see its waveform"]

func _draw_wave() -> void:
	var r = Rect2(Vector2.ZERO, _wave.size)
	_wave.draw_rect(r, UIStyle.INPUT)
	_wave.draw_line(Vector2(0, r.size.y / 2.0), Vector2(r.size.x, r.size.y / 2.0), Color(1, 1, 1, 0.08))
	if _peaks.is_empty(): return
	var total = maxf((_stream.get_length() if _stream else 1.0) * AudioServer.get_mix_rate() / CHUNK, _peaks.size())
	# Громче полной шкалы — рисуем в масштабе, а 100% отмечаем красными линиями
	var top = maxf(_peaks.max(), 1.0)
	if top > 1.0:
		for side in [-1.0, 1.0]:
			var y = r.size.y / 2.0 + side * r.size.y * 0.48 / top
			_wave.draw_line(Vector2(0, y), Vector2(r.size.x, y), Color(UIStyle.DANGER, 0.5))
	for i in _peaks.size():
		var x = i / total * r.size.x
		var h = _peaks[i] / top * r.size.y * 0.48
		_wave.draw_line(Vector2(x, r.size.y / 2.0 - h), Vector2(x, r.size.y / 2.0 + h), UIStyle.ACCENT, maxf(r.size.x / total, 1.0))
