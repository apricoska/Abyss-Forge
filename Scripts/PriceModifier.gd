# PriceModifier.gd
# Старый формат проекта: нужен, чтобы открывать такие .tres (см. ItemData._convert_old_format). Не удалять.
extends Resource
class_name PriceModifier

@export var store_identifier: String = "merchantoutpost"
@export var multiplier: float = 1.0
@export var min_available: int = 0
