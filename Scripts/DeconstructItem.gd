# DeconstructItem.gd
# Старый формат проекта: нужен, чтобы открывать такие .tres (см. ItemData._convert_old_format). Не удалять.
extends Resource
class_name DeconstructItem

@export var identifier: String = ""
@export var amount: int = 1
@export var min_condition: float = 0.0
@export var max_condition: float = 0.0
