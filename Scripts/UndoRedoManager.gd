# UndoRedoManager.gd
extends Node
class_name UndoRedoManager

signal history_changed(can_undo: bool, can_redo: bool)

var _undo_stack: Array[ItemData] = []
var _redo_stack: Array[ItemData] = []
var _max_history: int = 50
var _current_item: ItemData = null
var _is_processing: bool = false

func set_current_item(item: ItemData):
	_current_item = item

func take_snapshot(item: ItemData = null) -> void:
	if _is_processing:
		return
	
	var source = item if item else _current_item
	if not source:
		return
	
	# Создаём глубокую копию текущего состояния
	var snapshot = source.deep_copy()
	
	# Добавляем в историю
	_undo_stack.push_back(snapshot)
	_redo_stack.clear()
	
	# Ограничиваем размер истории
	while _undo_stack.size() > _max_history:
		_undo_stack.pop_front()
	
	_emit_signals()

func undo() -> ItemData:
	if _undo_stack.size() <= 1:
		return null
	
	_is_processing = true
	
	# Сохраняем текущее состояние в redo
	var current_snapshot = _current_item.deep_copy()
	_redo_stack.push_back(current_snapshot)
	
	# Удаляем последнее состояние (оно текущее)
	_undo_stack.pop_back()
	
	# Восстанавливаем предыдущее состояние
	var previous_state = _undo_stack.back()
	var restored = previous_state.deep_copy()
	
	_is_processing = false
	_emit_signals()
	
	return restored

func redo() -> ItemData:
	if _redo_stack.is_empty():
		return null
	
	_is_processing = true
	
	var next_state = _redo_stack.pop_back()
	_undo_stack.push_back(next_state)
	
	var restored = next_state.deep_copy()
	
	_is_processing = false
	_emit_signals()
	
	return restored

func can_undo() -> bool:
	return _undo_stack.size() > 1

func can_redo() -> bool:
	return not _redo_stack.is_empty()

func clear():
	_undo_stack.clear()
	_redo_stack.clear()
	_emit_signals()

func _emit_signals():
	history_changed.emit(can_undo(), can_redo())
