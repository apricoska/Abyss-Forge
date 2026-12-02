# Recorder.gd
# Запись песочницы: кадры превью (вполовину меньше, 15 в секунду, не дольше MAX_SECONDS) копятся в памяти,
# по «Stop» сохраняются PNG в Documents/Abyss Forge/Recordings/<время>/, а если в PATH есть ffmpeg — ещё и GIF рядом
class_name Recorder
extends Node

const FPS = 15.0
const MAX_SECONDS = 20.0

var target: Control
var frames: Array[Image] = []
var recording := false
var _wait := 0.0
var on_stopped: Callable       # (папка, сообщение)

func start(p_target: Control) -> void:
	target = p_target; frames.clear(); recording = true; _wait = 0.0

func seconds() -> float:
	return frames.size() / FPS

func _process(dt: float) -> void:
	if not recording or not is_instance_valid(target): return
	_wait -= dt
	if _wait > 0.0: return
	_wait = 1.0 / FPS
	var frame = capture()
	if frame: frames.append(frame)
	if seconds() >= MAX_SECONDS: stop()

# Кадр: область превью с экрана, вдвое меньше
func capture() -> Image:
	var shot = target.get_viewport().get_texture().get_image()
	if shot == null: return null
	var rect = Rect2i(target.get_global_rect()).intersection(Rect2i(Vector2i.ZERO, shot.get_size()))
	if rect.size.x < 4 or rect.size.y < 4: return null
	var frame = shot.get_region(rect)
	frame.resize(maxi(rect.size.x / 2, 2), maxi(rect.size.y / 2, 2), Image.INTERPOLATE_BILINEAR)
	return frame

static func default_folder() -> String:
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("Abyss Forge").path_join("Recordings")

func stop(base := "") -> String:
	recording = false
	if frames.is_empty(): return ""
	var folder = (base if base != "" else default_folder()).path_join(Time.get_datetime_string_from_system().replace(":", "-"))
	DirAccess.make_dir_recursive_absolute(folder)
	for i in frames.size(): frames[i].save_png(folder.path_join("frame_%04d.png" % (i + 1)))
	var count = frames.size()
	frames.clear()
	var message = "Saved %d frames to %s" % [count, folder]
	if has_ffmpeg():
		var gif = folder.path_join("recording.gif")
		OS.create_process("ffmpeg", ["-y", "-loglevel", "error", "-framerate", str(int(FPS)), "-i", folder.path_join("frame_%04d.png"),
			"-vf", "split[a][b];[a]palettegen[p];[b][p]paletteuse", gif])
		message += " (recording.gif is being made next to them)"
	if on_stopped.is_valid(): on_stopped.call(folder, message)
	return folder

static func has_ffmpeg() -> bool:
	var out = []
	return OS.execute("where" if OS.get_name() == "Windows" else "which", ["ffmpeg"], out) == 0
