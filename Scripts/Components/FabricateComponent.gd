# FabricateComponent.gd
extends Resource
class_name FabricateComponent

@export var component_name: String = "Fabricate"
@export var attributes: Dictionary = {}
@export var subcomponents: Array = []  # Может содержать RequiredItem или RequiredSkill

func add_attribute(key: String, value) -> void:
	attributes[key] = value

func remove_attribute(key: String) -> void:
	attributes.erase(key)

func add_subcomponent(sub) -> void:
	subcomponents.append(sub)

func remove_subcomponent(sub) -> void:
	subcomponents.erase(sub)
