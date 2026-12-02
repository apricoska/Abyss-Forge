# EffectBuilder.gd
# Новый эффект по шагам, без знания XML: КОГДА (при использовании, при попадании, пока надето…) → КОМУ (предмету,
# тому, кто держит, тому, в кого попали, всем рядом…) → ЧТО (недуг, звук, частицы, взрыв, состояние, предмет…)
# и время (задержка, длительность). Внизу — что получится, простыми словами. «Add effect» кладёт <StatusEffect>
# в выбранную часть
class_name EffectBuilder
extends PickerWindow

const WHEN = [["OnUse", "When used"], ["OnImpact", "When it hits"], ["OnSecondaryUse", "On right-click use"], ["OnWearing", "While worn"],
	["OnActive", "While held / turned on"], ["Always", "All the time"], ["OnContaining", "While something's inside"], ["OnBroken", "When it breaks"]]
const WHO = [["This", "This item"], ["Character", "Whoever holds or wears it"], ["UseTarget", "Who it hits"], ["Contained", "What's inside it"],
	["NearbyCharacters", "Everyone nearby"]]

var ui
var parent: CustomComponent
var draft: CustomComponent
var _when := "OnUse"
var _who := "Character"
var _parts: VBoxContainer
var _summary: Label
var _range: SpinBox
var _delay: SpinBox
var _duration: SpinBox

func _init(p_ui, p_parent: CustomComponent):
	ui = p_ui; parent = p_parent
	draft = CustomComponent.new(); draft.component_name = "StatusEffect"
	_init_window("New effect", Vector2i(780, 640))
	var scroll = ScrollContainer.new(); scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; set_content(scroll)
	var col = UIStyle.vbox(12); col.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(col)
	col.add_child(UIStyle.muted("Adds an effect to: %s" % FriendlyNames.part_title(parent), 12))
	col.add_child(UIStyle.section("1 · When"))
	col.add_child(_choices(WHEN, func(v): _when = v; _update(), _when))
	col.add_child(UIStyle.section("2 · To whom"))
	col.add_child(_choices(WHO, func(v): _who = v; _range.get_parent().visible = v == "NearbyCharacters"; _update(), _who))
	var range_row = UIStyle.hbox(8); col.add_child(range_row); range_row.visible = false
	range_row.add_child(UIStyle.label("Within", 13))
	_range = _spin(50, 5000, 300, " px"); range_row.add_child(_range)
	col.add_child(UIStyle.section("3 · What happens"))
	_parts = UIStyle.vbox(6); col.add_child(_parts)
	var adds = HFlowContainer.new(); adds.add_theme_constant_override("h_separation", 6); adds.add_theme_constant_override("v_separation", 6); col.add_child(adds)
	for a in [["+ Affliction", _add_affliction], ["+ Sound", _add_sound], ["+ Particles", _add_particles], ["+ Explosion", _add_explosion],
		["+ Change condition", _add_condition], ["+ Use what's inside", _add_use], ["+ Spawn an item", _add_spawn]]:
		var b = UIStyle.button(a[0], "", a[1]); b.name = a[0].trim_prefix("+ ").replace(" ", "_"); adds.add_child(b)
	col.add_child(UIStyle.section("4 · Timing (optional)"))
	var timing = UIStyle.hbox(10); col.add_child(timing)
	timing.add_child(UIStyle.label("Wait", 13)); _delay = _spin(0, 60, 0, " s"); timing.add_child(_delay)
	timing.add_child(UIStyle.label("Keep going for", 13)); _duration = _spin(0, 600, 0, " s"); timing.add_child(_duration)
	var card = UIStyle.panel("Card"); col.add_child(card)
	_summary = UIStyle.label("", 14, UIStyle.TEXT); _summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; card.add_child(_summary)
	var buttons = UIStyle.hbox(8); buttons.alignment = BoxContainer.ALIGNMENT_END; col.add_child(buttons)
	buttons.add_child(UIStyle.button("Cancel", "", close))
	var add = UIStyle.button("Add effect", "", _create, "PrimaryButton"); add.name = "AddEffect"; buttons.add_child(add)
	_update()

func _spin(lo: float, hi: float, value: float, suffix: String) -> SpinBox:
	var s = SpinBox.new(); s.min_value = lo; s.max_value = hi; s.step = 0.1 if suffix == " s" else 1.0; s.value = value; s.suffix = suffix
	s.value_changed.connect(func(_v): _update())
	return s

func _choices(options: Array, on_pick: Callable, selected: String) -> HFlowContainer:
	var flow = HFlowContainer.new(); flow.add_theme_constant_override("h_separation", 6); flow.add_theme_constant_override("v_separation", 6)
	for o in options:
		var b = UIStyle.button(o[1], o[0], null, "ProjectTabSelected" if o[0] == selected else "ProjectTab"); b.custom_minimum_size.y = 30
		b.name = "Choice_" + o[0]
		b.pressed.connect(func():
			for c in flow.get_children(): c.theme_type_variation = "ProjectTab"
			b.theme_type_variation = "ProjectTabSelected"
			on_pick.call(o[0]))
		flow.add_child(b)
	return flow

# Строка части: что это и «×» убрать
func _add_part(part: CustomComponent, text: String) -> void:
	draft.subcomponents.append(part)
	var row = UIStyle.hbox(8); _parts.add_child(row)
	var l = UIStyle.label("• " + text, 13); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(l)
	row.add_child(UIStyle.button("×", "Remove", func(): draft.subcomponents.erase(part); row.queue_free(); _update(), "FlatButton"))
	_update()

func _add_affliction() -> void:
	Pickers.for_attribute(ui, _fake("Affliction"), "identifier").call("", func(id: String):
		var a = CustomComponent.new(); a.component_name = "Affliction"; a.attributes = {"identifier": id, "strength": "10"}
		_add_part(a, "%s, strength 10 (change it after adding)" % WeaponStats.affliction_name(ui, id)))

func _add_sound() -> void:
	Pickers.open_assets(ui, "sound", "", func(ref: String):
		var s = CustomComponent.new(); s.component_name = "Sound"; s.attributes = {"file": ref, "range": "1000"}
		_add_part(s, "sound " + ref.trim_prefix(AssetEntry.PREFIX)))

func _add_particles() -> void:
	Pickers.for_attribute(ui, _fake("ParticleEmitter"), "particle").call("", func(id: String):
		var e = CustomComponent.new(); e.component_name = "ParticleEmitter"; e.attributes = {"particle": id, "particleamount": "5"}
		_add_part(e, "5 × %s particles" % id))

func _add_explosion() -> void:
	var e = CustomComponent.new(); e.component_name = "Explosion"; e.attributes = {"range": "250", "force": "3"}
	_add_part(e, "an explosion (range 250, force 3)")

func _add_condition() -> void:
	draft.attributes["condition"] = "-10"
	_add_part(CustomComponent.new(), "its condition goes down by 10")

func _add_use() -> void:
	var u = CustomComponent.new(); u.component_name = "Use"
	_add_part(u, "uses what's inside (fires ammo, triggers a magazine)")

func _add_spawn() -> void:
	Pickers.open_items(ui, "", true, func(id: String):
		var s = CustomComponent.new(); s.component_name = "SpawnItem"; s.attributes = {"identifiers": id, "spawnposition": "This"}
		_add_part(s, "spawns " + id), true, "Which item does it spawn?")

func _fake(name: String) -> CustomComponent:
	var c = CustomComponent.new(); c.component_name = name
	return c

func build() -> CustomComponent:
	var out = CustomComponent.new(); out.component_name = "StatusEffect"
	out.attributes = {"type": _when, "target": _who}
	if _who == "NearbyCharacters": out.attributes["range"] = str(int(_range.value))
	if _delay.value > 0.0: out.attributes["delay"] = XMLGenerator._format_number_for_export(_delay.value)
	if _duration.value > 0.0: out.attributes["duration"] = XMLGenerator._format_number_for_export(_duration.value)
	if draft.attributes.has("condition"): out.attributes["condition"] = draft.attributes.condition
	for part in draft.subcomponents:
		if part.component_name != "": out.subcomponents.append(part.deep_copy())
	return out

func _update() -> void:
	if _summary == null: return
	var who = {"This": "this item", "Character": "whoever holds or wears it", "UseTarget": "who it hits", "Contained": "what's inside it", "NearbyCharacters": "everyone within %d px" % int(_range.value)}[_who]
	_summary.text = EffectTimeline.describe(build()).trim_suffix(".") + " — to " + who + "."
	if build().subcomponents.is_empty() and not draft.attributes.has("condition"): _summary.text += "\nAdd at least one thing that happens."

func _create() -> void:
	var effect = build()
	if effect.subcomponents.is_empty() and not effect.attributes.has("condition"): ui.toast("Add something that happens first."); return
	parent.add_subcomponent(effect)
	ui._maybe_take_snapshot(); ui.open_page("component", effect)
	ui.toast("Added: " + _summary.text.split("\n")[0])
	close()
