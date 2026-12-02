# AssetEntry.gd
# Файл проекта в библиотеке Assets: текстура, звук или другой файл. Либо ссылка на файл на компьютере (source_path),
# либо встроен в сам проект (embedded: байты лежат в data). В атрибутах предметов на него ссылаются как asset://имя;
# в XML мода это становится %ModDir%/Textures/имя (Sounds/, Other/) — туда его и кладёт Export Mod
class_name AssetEntry
extends Resource

const PREFIX = "asset://"
const TEXTURE_EXTENSIONS = ["png", "jpg", "jpeg", "webp", "bmp"]
const SOUND_EXTENSIONS = ["ogg", "wav", "mp3"]
const CACHE = "user://asset_cache"

@export var name := ""                       # уникальное в проекте, с расширением: Samogon.ogg
@export var source_path := ""                # файл на компьютере (у встроенного — откуда его взяли)
@export var embedded := false
@export var data := PackedByteArray()        # содержимое встроенного файла

var _cache_path := ""

static func kind_of(file_name: String) -> String:
	var ext = file_name.get_extension().to_lower()
	if ext in TEXTURE_EXTENSIONS: return "texture"
	if ext in SOUND_EXTENSIONS: return "sound"
	return "other"

func kind() -> String:
	return kind_of(name)

# Папка в моде по виду файла
static func export_path_for(file_name: String) -> String:
	return {"texture": "Textures", "sound": "Sounds"}.get(kind_of(file_name), "Other").path_join(file_name)

func export_path() -> String:
	return export_path_for(name)

# asset://имя → %ModDir%/Textures/имя — так ссылка выглядит в XML мода
static func mod_reference(reference: String) -> String:
	return "%ModDir%/" + export_path_for(reference.trim_prefix(PREFIX))

func ref_string() -> String:
	return PREFIX + name

func is_missing() -> bool:
	return not embedded and not FileAccess.file_exists(source_path)

func bytes() -> PackedByteArray:
	if embedded: return data
	return FileAccess.get_file_as_bytes(source_path) if FileAccess.file_exists(source_path) else PackedByteArray()

# Путь к файлу на диске: у ссылки — сам файл, у встроенного — копия в кэше приложения (её читают картинки и звуки)
func full_path() -> String:
	if not embedded: return source_path
	if _cache_path != "" and FileAccess.file_exists(_cache_path): return _cache_path
	var folder = CACHE.path_join(_data_hash())
	DirAccess.make_dir_recursive_absolute(folder)
	var path = folder.path_join(name)
	if not FileAccess.file_exists(path):
		var f = FileAccess.open(path, FileAccess.WRITE)
		if f: f.store_buffer(data); f.close()
	_cache_path = ProjectSettings.globalize_path(path)
	return _cache_path

func _data_hash() -> String:
	var ctx = HashingContext.new(); ctx.start(HashingContext.HASH_MD5); ctx.update(data)
	return ctx.finish().hex_encode()

# Встроить: содержимое файла — в проект (файл на компьютере больше не нужен)
func embed() -> bool:
	if embedded: return true
	if not FileAccess.file_exists(source_path): return false
	data = FileAccess.get_file_as_bytes(source_path); embedded = true; _cache_path = ""
	return true

# Снова ссылкой: встроенное сохраняется в файл path, проект ссылается на него
func save_as_link(path: String) -> bool:
	var f = FileAccess.open(path, FileAccess.WRITE)
	if f == null: return false
	f.store_buffer(bytes()); f.close()
	source_path = path; embedded = false; data = PackedByteArray(); _cache_path = ""
	return true
