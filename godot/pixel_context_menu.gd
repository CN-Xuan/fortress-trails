extends PanelContainer

signal requested(action: String)

const Menus = preload("res://menus.gd")
const GREEN := Color("#a8c4a7")
const LINE := Color("#566457")

var _anchor := Vector2.ZERO
var _title: Label
var _meta: Label
var _icon: TextureRect
var _rows: VBoxContainer
var _scroll: ScrollContainer

func _ready() -> void:
	var surface := Menus.box_style(Color("#202821"),LINE,10,10)
	surface.shadow_size = 10
	surface.shadow_color = Color("#0b100ea8")
	surface.shadow_offset = Vector2(0,4)
	add_theme_stylebox_override("panel",surface)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",8)
	add_child(content)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",8)
	content.add_child(header)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(34,34)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_icon)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_theme_constant_override("separation",1)
	header.add_child(identity)
	_title = Menus.label("",17,Menus.INK,false)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_meta = Menus.label("",12,GREEN,false)
	_meta.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	identity.add_child(_title)
	identity.add_child(_meta)
	var close_button := Menus.button("×",close)
	close_button.tooltip_text = "关闭 · Esc"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(28,32)
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(close_button)
	content.add_child(HSeparator.new())
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	content.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation",4)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows)
	get_viewport().size_changed.connect(_fit)
	hide()

func present(anchor: Vector2, title: String, meta: String, icon: Texture2D, entries: Array[Dictionary]) -> void:
	_anchor = anchor
	_title.text = title
	_title.tooltip_text = title
	_meta.text = meta
	_icon.texture = icon
	_icon.visible = icon != null
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var first: Button
	for entry in entries:
		var action := str(entry.action)
		var hint := str(entry.get("hint",""))
		var button := Menus.button(str(entry.label),requested.emit.bind(action),entry.get("disabled",false))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.tooltip_text = hint
		button.custom_minimum_size.y = 37 if hint.is_empty() else 49
		var accent: Color = entry.get("color",GREEN)
		var arrow := Menus.label(str(entry.get("glyph","›")),16,accent,false)
		button.add_child(arrow)
		arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT,Control.PRESET_MODE_MINSIZE)
		arrow.position.x -= 21
		if not hint.is_empty():
			button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			var secondary := Menus.label(hint,11,Menus.MUTED,false)
			secondary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			button.add_child(secondary)
			secondary.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
			secondary.offset_left = 10
			secondary.offset_right = -30
			secondary.offset_top = -19
			secondary.offset_bottom = -3
			for state in ["normal","hover","pressed","disabled"]:
				var style := button.get_theme_stylebox(state).duplicate() as StyleBox
				style.content_margin_bottom = 19
				style.content_margin_right = 30
				button.add_theme_stylebox_override(state,style)
		if entry.has("color"):
			button.add_theme_color_override("font_color",accent)
		_rows.add_child(button)
		if first == null and not button.disabled:
			first = button
	_scroll.scroll_vertical = 0
	show()
	_fit()
	if first != null:
		first.grab_focus()

func close() -> void:
	hide()

func _fit() -> void:
	if not visible:
		return
	var screen := get_viewport_rect().size
	var rows_height := _rows.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = minf(rows_height,maxf(30.0,screen.y-116.0))
	var dimensions := Vector2(minf(326.0,screen.x-20.0),get_combined_minimum_size().y)
	size = dimensions
	var place := _anchor+Vector2(12,8)
	if place.x+size.x>screen.x-10:
		place.x = _anchor.x-size.x-12
	if place.y+size.y>screen.y-10:
		place.y = _anchor.y-size.y-8
	position = place.clamp(Vector2(10,10),(screen-size-Vector2(10,10)).max(Vector2(10,10))).floor()
