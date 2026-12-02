# PropertyDef.gd
extends RefCounted
class_name PropertyDef

enum Type {
	STRING,
	INT,
	FLOAT,
	BOOL,
	ENUM,
	TAGS,
	STRING_LIST,
	ITEM_LIST,
	PRICE_MODIFIERS
}

var name: String               # отображаемое имя
var property: String           # имя свойства в ItemData
var type: Type
var hint: Variant = null       # для ENUM: массив строк; для INT/FLOAT: словарь {"min":, "max":, "step":}
var default_value: Variant
var category: String = ""      # группа для вкладки
var tooltip: String = ""

func _init(p_name: String, p_property: String, p_type: Type, p_default, p_hint = null, p_category = "", p_tooltip = ""):
	name = p_name
	property = p_property
	type = p_type
	default_value = p_default
	hint = p_hint
	category = p_category
	tooltip = p_tooltip
