# RequiredItem.gd
# Старый формат проекта: нужен, чтобы открывать такие .tres (см. ItemData._convert_old_format). Не удалять.
extends Resource
class_name RequiredItem

@export var tag: String = ""
@export var description: String = ""
@export var identifier: String = "steel"
@export var amount: int = 1
@export var usecondition: bool = true
@export var mincondition : float = 100.0
@export var maxcondition : float = 100.0
