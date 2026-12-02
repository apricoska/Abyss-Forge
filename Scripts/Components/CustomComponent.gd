# CustomComponent.gd
extends Resource
class_name CustomComponent

@export var component_name: String = "Component"
@export var attributes: Dictionary = {}
@export var subcomponents: Array[CustomComponent] = []

func add_attribute(key: String, value):
	attributes[key] = value
	emit_changed()

func remove_attribute(key: String):
	attributes.erase(key)
	emit_changed()

func add_subcomponent(comp: CustomComponent):
	subcomponents.append(comp)
	emit_changed()

func remove_subcomponent(comp: CustomComponent):
	subcomponents.erase(comp)
	emit_changed()

func deep_copy() -> CustomComponent:
	var copy = CustomComponent.new()
	copy.component_name = component_name
	copy.attributes = attributes.duplicate(true)
	for sub in subcomponents: copy.subcomponents.append(sub.deep_copy())
	return copy

func to_xml_element(indent: String = "") -> String:
	var attrs = ""
	for key in attributes:
		var val = attributes[key]
		var str_val = ""
		match typeof(val):
			TYPE_BOOL:
				str_val = str(val).to_lower()
			TYPE_VECTOR2:
				str_val = "%d,%d" % [val.x, val.y]
			TYPE_COLOR:
				str_val = "%f,%f,%f,%f" % [val.r, val.g, val.b, val.a]
			_:
				str_val = str(val)
		attrs += ' %s="%s"' % [key, str_val]
	
	if subcomponents.is_empty():
		return indent + "<%s%s />" % [component_name, attrs]
	
	var xml = indent + "<%s%s>\n" % [component_name, attrs]
	for sub in subcomponents:
		xml += sub.to_xml_element(indent + "  ") + "\n"
	xml += indent + "</%s>" % component_name
	return xml
