# ModTexts.gd
# Названия и описания предметов на разных языках (Texts/<Язык>.xml мода). Два вида файлов:
#  - игры: <infotexts language="Russian"><entityname.id>…</entityname.id><entitydescription.id>…</…></infotexts>
#  - <LanguageFiles><LanguageFile type="Item"><Replace identifier="id" name="…" description="…"/></…></…>
# Каждый язык помнит свой вид и путь и записывается обратно так же; прочие строки игрового вида сохраняются.
# В проекте: texts = {язык: {format, file, attrs, items: {id: {name, description}}, other: {ключ: текст}}}
class_name ModTexts
extends RefCounted

const LANGUAGES = {"English": "English", "Russian": "Русский", "German": "Deutsch", "French": "Français", "Polish": "Polski",
	"Brazilian Portuguese": "Português brasileiro", "Castilian Spanish": "Castellano", "Latinamerican Spanish": "Español latinoamericano",
	"Simplified Chinese": "中文(简体)", "Traditional Chinese": "中文(繁體)", "Japanese": "日本語", "Korean": "한국어", "Turkish": "Türkçe"}

static func new_language(language: String) -> Dictionary:
	return {"format": "infotexts", "file": "Texts/%s.xml" % language.replace(" ", ""), "attrs": {}, "items": {}, "other": {}}

# Прочитать один файл; язык — из атрибута language или из имени файла
static func read_file(path: String, rel_path: String) -> Dictionary:
	var parser = XMLParser.new()
	if parser.open(path) != OK: return {}
	var out = {"language": rel_path.get_file().get_basename().capitalize(), "data": new_language("x")}
	var data = out.data; data.file = rel_path
	var current_key = ""
	while parser.read() == OK:
		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				var name = parser.get_node_name()
				var attrs = {}
				for i in parser.get_attribute_count(): attrs[parser.get_attribute_name(i)] = parser.get_attribute_value(i)
				if name.to_lower() == "infotexts":
					data.format = "infotexts"; data.attrs = attrs
					if attrs.has("language"): out.language = attrs.language
				elif name == "LanguageFiles": data.format = "languagefiles"
				elif name == "Replace" and attrs.has("identifier"):
					data.items[attrs.identifier] = {"name": attrs.get("name", ""), "description": attrs.get("description", "")}
				elif data.format == "infotexts" and not parser.is_empty(): current_key = name
			XMLParser.NODE_TEXT:
				if current_key != "":
					_put(data, current_key, parser.get_node_data().strip_edges())
					current_key = ""
			XMLParser.NODE_ELEMENT_END:
				current_key = ""
	return out

static func _put(data: Dictionary, key: String, text: String) -> void:
	var lower = key.to_lower()
	for kind in ["entityname.", "entitydescription."]:
		if lower.begins_with(kind):
			var id = key.substr(kind.length())
			if not data.items.has(id): data.items[id] = {"name": "", "description": ""}
			data.items[id]["name" if kind == "entityname." else "description"] = text
			return
	data.other[key] = text

# Все тексты из filelist.xml мода (записи <Text file="…">)
static func import_from_mod(mod_folder: String) -> Dictionary:
	var out = {}
	var filelist = ModExporter.read_filelist(mod_folder.path_join("filelist.xml"))
	for entry in filelist.entries:
		if entry[0].to_lower() != "text": continue
		var rel = str(entry[1]).trim_prefix("%ModDir%/").trim_prefix("%ModDir%\\")
		var full = mod_folder.path_join(rel)
		if not FileAccess.file_exists(full): continue
		var got = read_file(full, rel)
		if not got.is_empty(): out[got.language] = got.data
	return out

# Файл языка в его виде
static func write_xml(language: String, data: Dictionary) -> String:
	var lines = ['<?xml version="1.0" encoding="utf-8"?>']
	if data.format == "languagefiles":
		lines.append("<LanguageFiles>"); lines.append('  <LanguageFile type="Item">')
		for id in data.items:
			var t = data.items[id]
			if t.name == "" and t.description == "": continue
			lines.append('    <Replace identifier="%s" name="%s" description="%s" />' % [XMLGenerator._escape_attr(id), XMLGenerator._escape_attr(t.name), XMLGenerator._escape_attr(t.description)])
		lines.append("  </LanguageFile>"); lines.append("</LanguageFiles>")
	else:
		var attrs: Dictionary = data.attrs.duplicate()
		attrs["language"] = language
		if not attrs.has("nowhitespace"): attrs["nowhitespace"] = "true" if language in ["Simplified Chinese", "Traditional Chinese", "Japanese"] else "false"
		if not attrs.has("translatedname"): attrs["translatedname"] = LANGUAGES.get(language, language)
		var head = "<infotexts"
		for key in attrs: head += ' %s="%s"' % [key, XMLGenerator._escape_attr(attrs[key])]
		lines.append(head + ">")
		for id in data.items:
			var t = data.items[id]
			if t.name != "": lines.append("  <entityname.%s>%s</entityname.%s>" % [id, t.name.xml_escape(), id])
			if t.description != "": lines.append("  <entitydescription.%s>%s</entitydescription.%s>" % [id, t.description.xml_escape(), id])
		for key in data.other: lines.append("  <%s>%s</%s>" % [key, str(data.other[key]).xml_escape(), key])
		lines.append("</infotexts>")
	return "\n".join(lines) + "\n"
