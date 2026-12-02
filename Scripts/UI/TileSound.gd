# TileSound.gd
# Звук на плитке части: настоящая форма волны файла (раскодирована сразу, без проигрывания: AudioStreamPlayback.mix_audio),
# длина, кнопка ▶/■ и бегущая отметка, пока он играет. Одновременно играет только один такой звук
class_name TileSound
extends Control

const BINS = 40
const MAX_SECONDS = 20.0
static var _cache := {}                 # файл → [пики по кускам]
static var _playing: TileSound = null

var ui
var file := ""
var _stream: AudioStream
var _peaks: Array = []
var _player: AudioStreamPlayer

func _init(p_ui, p_file: String):
	ui = p_ui; file = p_file; name = "Play"
	custom_minimum_size = Vector2(110, 40); size_flags_horizontal = Control.SIZE_EXPAND_FILL; size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "Play " + file.get_file()

func _ready() -> void:
	_stream = ui.load_audio_stream(file) if ui else null
	if _stream == null: return
	if not _cache.has(file): _cache[file] = peaks_of(_stream)
	_peaks = _cache[file]
	queue_redraw()

# Пики громкости по BINS кускам (первые MAX_SECONDS секунд)
static func peaks_of(stream: AudioStream) -> Array:
	var playback = stream.instantiate_playback()
	if playback == null or not playback.has_method("mix_audio"): return []
	var rate = AudioServer.get_mix_rate()
	var total = int(minf(stream.get_length(), MAX_SECONDS) * rate)
	if total <= 0: return []
	playback.start(0.0)
	var per_bin = maxi(total / BINS, 1)
	var out = []; var peak = 0.0; var in_bin = 0; var done = 0
	while done < total:
		var buffer: PackedVector2Array = playback.mix_audio(1.0, mini(4096, total - done))
		if buffer.is_empty(): break
		var i = 0
		while i < buffer.size():
			var v = buffer[i]
			peak = maxf(peak, maxf(absf(v.x), absf(v.y)))
			in_bin += 4; i += 4
			if in_bin >= per_bin:
				out.append(peak); peak = 0.0; in_bin = 0
		done += buffer.size()
	if in_bin > 0: out.append(peak)
	playback.stop()
	return out

func playing() -> bool:
	return _player != null and _player.playing

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if playing(): stop()
		else: play()

func play() -> void:
	if _stream == null: ui.toast("Can't find " + file.get_file()); return
	if _playing and is_instance_valid(_playing) and _playing != self: _playing.stop()
	stop()
	_player = AudioStreamPlayer.new(); _player.stream = _stream; _player.bus = GameSound.BUS
	add_child(_player); _player.finished.connect(stop); _player.play()
	_playing = self
	set_process(true)

func stop() -> void:
	if _player: _player.queue_free()
	_player = null
	queue_redraw()

func _process(_delta: float) -> void:
	if playing(): queue_redraw()
	else: set_process(false)

func _draw() -> void:
	var accent = Color("#7CC8F2")
	# Кнопка
	var c = Vector2(16, size.y / 2.0)
	draw_circle(c, 13.0, Color(accent, 0.22 if not playing() else 0.4))
	if playing(): draw_rect(Rect2(c - Vector2(4.5, 4.5), Vector2(9, 9)), accent)
	else: draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -6), c + Vector2(6, 0), c + Vector2(-4, 6)]), accent)
	# Волна
	var area = Rect2(36, 4, size.x - 42, size.y - 16)
	var mid = area.position.y + area.size.y / 2.0
	if _peaks.is_empty():
		draw_line(Vector2(area.position.x, mid), Vector2(area.end.x, mid), Color(accent, 0.3), 1.0)
	else:
		var top = maxf(_peaks.max(), 0.05)
		var w = area.size.x / _peaks.size()
		var k = _player.get_playback_position() / maxf(_stream.get_length(), 0.01) if playing() else -1.0
		for i in _peaks.size():
			var h = maxf(_peaks[i] / top * area.size.y * 0.5, 1.0)
			var played = k >= 0.0 and float(i) / _peaks.size() <= k
			draw_rect(Rect2(area.position.x + i * w + w * 0.2, mid - h, maxf(w * 0.6, 1.0), h * 2.0), Color(accent, 0.95 if played else 0.5))
		if k >= 0.0: draw_line(Vector2(area.position.x + area.size.x * k, area.position.y), Vector2(area.position.x + area.size.x * k, area.end.y), Color.WHITE, 1.0)
	if _stream:
		var font = get_theme_default_font()
		draw_string(font, Vector2(area.position.x, size.y - 2), "%s s" % str(snappedf(_stream.get_length(), 0.1)), HORIZONTAL_ALIGNMENT_RIGHT, area.size.x, UIStyle.fs(9), Color(accent, 0.7))
