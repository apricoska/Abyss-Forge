# ItemTipButton.gd
# Кнопка предмета, у которой подсказка — как всплывающее окно предмета в инвентаре игры
# (название, категория, описание, урон, цена), а не просто текст
class_name ItemTipButton
extends Button

var ui
var tip_item: ItemData

func _init(p_ui = null, p_item: ItemData = null):
	ui = p_ui; tip_item = p_item

func _make_custom_tooltip(for_text: String) -> Object:
	if ui == null or tip_item == null: return null
	return ItemShowcase.hover_card(ui, tip_item, for_text)
