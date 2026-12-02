# GameLauncher.gd
# «Test in game»: мод включается в списке модов игры (config_player.xml → <regularpackages>, копия файла
# настроек делается один раз до первой правки) и проверяется, запущена ли игра
class_name GameLauncher
extends RefCounted

const CONFIG_BACKUP = "user://config_player_backup.xml"

# Путь к filelist.xml так, как его пишет игра: внутри папки игры — относительно неё (LocalMods/…), иначе полный
static func package_path(game_folder: String, mod_folder: String) -> String:
	var game = game_folder.replace("\\", "/").trim_suffix("/")
	var mod = mod_folder.replace("\\", "/").trim_suffix("/")
	var rel = mod.trim_prefix(game + "/") if mod.to_lower().begins_with(game.to_lower() + "/") else mod
	return rel + "/filelist.xml"

static func is_enabled(config_text: String, package: String) -> bool:
	return ('path="%s"' % package).to_lower() in config_text.to_lower()

# Включить мод; "" — получилось (или уже был включён), иначе — что не так
static func enable_mod(game_folder: String, mod_folder: String, mod_name := "") -> String:
	var config = game_folder.path_join("config_player.xml")
	if not FileAccess.file_exists(config): return "The game's config_player.xml isn't there — start Barotrauma once first."
	var text = FileAccess.get_file_as_string(config)
	var package = package_path(game_folder, mod_folder)
	if is_enabled(text, package): return ""
	var at = text.find("</regularpackages>")
	if at < 0: return "Couldn't find the mod list in config_player.xml."
	if not FileAccess.file_exists(CONFIG_BACKUP):
		var b = FileAccess.open(CONFIG_BACKUP, FileAccess.WRITE)
		if b: b.store_string(text); b.close()
	var entry = "  <!--%s-->\n      <package\n        path=\"%s\" />\n    " % [mod_name if mod_name != "" else mod_folder.get_file(), package]
	text = text.substr(0, at) + entry + text.substr(at)
	var f = FileAccess.open(config, FileAccess.WRITE)
	if f == null: return "Couldn't write config_player.xml."
	f.store_string(text); f.close()
	return ""

static func game_running() -> bool:
	if OS.get_name() != "Windows": return false
	var out = []
	OS.execute("tasklist", ["/FI", "IMAGENAME eq Barotrauma.exe", "/NH"], out)
	return not out.is_empty() and "barotrauma.exe" in str(out[0]).to_lower()
