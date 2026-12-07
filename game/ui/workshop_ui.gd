class_name WorkshopUi
extends RefCounted
## P5: the workshop panel's rows (GameMenus owns the panel, opening and closing). One row per
## upgrade: name, what it changes, what it costs (icons, red when storage lacks it), and a Make button
## or why it cannot be made yet. Every make goes through Equipment.make (the simulation decides).

const ICON_SIZE: int = 22
const MISSING_COLOR: String = "#ff8a7a"
const REASONS: Dictionary[String, String] = {
	Equipment.REASON_OWNED: "Owned",
	Equipment.REASON_BLUEPRINT: "Blueprint not found yet",
	Equipment.REASON_WORKSHOP: "Build the workshop first",
	Equipment.REASON_MATERIALS: "Not enough in storage",
}


## Adds the rows to the panel's row list; returns equipment id -> {"cost", "button", "status"}.
static func build(rows: VBoxContainer, make: Callable) -> Dictionary[String, Dictionary]:
	var built: Dictionary[String, Dictionary] = {}
	var defs: Array[EquipmentDef] = Equipment.DEFS.duplicate()
	defs.sort_custom(func(a: EquipmentDef, b: EquipmentDef) -> bool: return a.order < b.order)
	for def: EquipmentDef in defs:
		var row: HBoxContainer = HBoxContainer.new()
		row.name = "Equipment_" + def.id
		row.add_theme_constant_override(&"separation", 12)
		var text: VBoxContainer = VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_theme_constant_override(&"separation", -2)
		var title: Label = Label.new()
		title.text = def.display_name
		title.theme_type_variation = &"HeaderLabel"
		text.add_child(title)
		var effect: Label = Label.new()
		effect.text = def.effect
		effect.theme_type_variation = &"CaptionLabel"
		effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(effect)
		var cost: RichTextLabel = RichTextLabel.new()
		cost.bbcode_enabled = true
		cost.fit_content = true
		cost.scroll_active = false
		cost.autowrap_mode = TextServer.AUTOWRAP_OFF
		text.add_child(cost)
		row.add_child(text)
		var status: Label = Label.new()
		status.theme_type_variation = &"CaptionLabel"
		row.add_child(status)
		var button: Button = Button.new()
		button.name = "Make_" + def.id
		button.text = "Make"
		button.custom_minimum_size = Vector2(96, 40)
		button.pressed.connect(make.bind(def.id))
		row.add_child(button)
		rows.add_child(row)
		built[def.id] = {"cost": cost, "button": button, "status": status}
	return built


static func refresh(built: Dictionary[String, Dictionary]) -> void:
	var equipment: Equipment = Sim.simulation.equipment
	for equipment_id: String in built:
		var def: EquipmentDef = Equipment.get_def(equipment_id)
		var parts: PackedStringArray = []
		for resource_id: String in def.cost_milli:
			var short: bool = equipment.spare(resource_id) < def.cost_milli[resource_id]
			var amount: String = str(ceili(def.cost_milli[resource_id] / float(ResourceLedger.MILLI_PER_UNIT)))
			parts.append("%s %s" % [Icons.bbcode(resource_id, ICON_SIZE), "[color=%s]%s[/color]" % [MISSING_COLOR, amount] if short else amount])
		var cost: RichTextLabel = built[equipment_id]["cost"]
		var text: String = "   ".join(parts)
		if cost.text != text:
			cost.text = text
		var blocker: String = equipment.blocker(equipment_id)
		(built[equipment_id]["button"] as Button).visible = blocker.is_empty()
		var status: Label = built[equipment_id]["status"]
		status.visible = not blocker.is_empty()
		status.text = REASONS.get(blocker, "")
