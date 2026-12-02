# SoundEntry.gd
extends Resource
class_name SoundEntry

@export var file: String = ""
@export var type: String = "OnUse"          # OnUse, OnImpact, OnFire и т.д.
@export var range: float = 1000.0
@export var selection_mode: String = "Random"  # Random, Sequential, All

func to_xml_element() -> String:
	var attrs = 'file="%s" type="%s" range="%d" selectionmode="%s"' % [file, type, int(range), selection_mode]
	return "<Sound %s />" % attrs
