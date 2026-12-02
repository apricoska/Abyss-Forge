# TextureSlot.gd
# Старый формат проекта: нужен, чтобы открывать такие .tres (см. ItemData._convert_old_format). Не удалять.
extends Resource
class_name TextureSlot

@export var slot_name: String = "Sprite"
@export var atlas_path: String = ""
@export var source_rect: Rect2 = Rect2(0, 0, 0, 0)
@export var scale: float = 1.0
@export var color: Color = Color.WHITE
@export var depth: float = 0.5
@export var origin: Vector2 = Vector2(0.5, 0.5)  # в относительных координатах (0..1) или абсолютных? В Barotrauma обычно 0.5,0.5
