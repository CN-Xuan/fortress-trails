extends Control

signal opened
signal requested(route: String)
signal fullscreen_requested
signal names_requested
signal zoom_requested(value: int)

const Menus = preload("res://menus.gd")
const Icons = preload("res://item_icons.gd")
const GOLD := Color("#dfbb83")
const INK := Color("#f2e8d4")
const SUBTLE := Color("#bcb4a5")
const BORDER := Color("#635644")
const TABS := [["gear","随身","pack"],["act","行动","tool"],["world","行旅","map"],["display","显示","lamp"]]
const ENTRIES := {
	"gear":[
		["背包与装备","换装、整理背包和查看物品详情","pack","I","/inventory"],
		["人物与伤势","查看属性、技能和受伤部位","helm","P","profile"],
		["生存补给","选择原版允许食用的物品和饮品","food","C","/survival"]],
	"act":[
		["冒险行动","调整步态与姿态，潜行、攀爬或投掷","weapon","X","actions"],
		["远程瞄准","用鼠标选择射击目标和部位","weapon","Q","aim"],
		["制作与加工","挑选配方、材料与工具","tool","","/action/craft"],
		["原地休息","睡觉、等待或等到天亮","rest","","/action/rest"],
		["角色能力","查看原版当前可用的能力","shield","","/action/ability"]],
	"world":[
		["冒险日志","查看约定、人物与发现的地点","book","J","/journal"],
		["世界地图","追踪目的地或开始快速旅行","map","M","/travel/map"],
		["追踪感知","查看可见足迹和附近气味","map","T","tracking"],
		["同行者","查看当前跟随你的角色","helm","","/action/companions"],
		["冒险消息","回顾刚才发生的事件","lamp","","/action/reports"],
		["暂停","继续冒险，或切回原版保存和调整设置","tool","Esc","/action/game_menu"]]
}

var page := "gear"
var trigger: Button
var _veil: ColorRect
var _sheet: PanelContainer
var _body: VBoxContainer
var _context: Label
var _tabs := {}
var _icons := Icons.new()
var _available := {}
var _view_state := ""
var _zoom := 2
var _show_names := false
var _fullscreen := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil = ColorRect.new()
	_veil.color = Color("#10120f69")
	_veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_veil)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.gui_input.connect(_dismiss_outside)
	_sheet = PanelContainer.new()
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.add_theme_stylebox_override("panel",_window_style())
	add_child(_sheet)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation",12)
	_sheet.add_child(outer)
	_build_heading(outer)
	var main := HBoxContainer.new()
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation",12)
	outer.add_child(main)
	_build_tabs(main)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation",7)
	scroll.add_child(_body)
	trigger = _pressable(toggle)
	trigger.tooltip_text = "打开系统菜单"
	trigger.focus_mode = Control.FOCUS_NONE
	trigger.accessibility_name = "系统菜单"
	trigger.add_theme_stylebox_override("normal",Menus.box_style(Color("#292720f6"),GOLD,7,8))
	trigger.add_theme_stylebox_override("hover",Menus.box_style(Color("#3f382b"),GOLD.lightened(.2),7,8))
	trigger.add_theme_stylebox_override("pressed",Menus.box_style(Color("#544533"),GOLD,7,8))
	add_child(trigger)
	var contents := _row(trigger,9,10)
	contents.add_child(_icon("menu",25))
	var caption := Menus.label("系统菜单",16,INK,false)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contents.add_child(caption)
	contents.add_child(_key("Tab"))
	resized.connect(_fit)
	_fit()
	close()

func _window_style() -> StyleBoxFlat:
	var style := Menus.box_style(Color("#212521"),Color("#ac9063"),10,16)
	style.shadow_color = Color("#080a0889")
	style.shadow_size = 14
	style.shadow_offset = Vector2(0,6)
	return style

func _build_heading(outer: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",11)
	outer.add_child(header)
	var seal := PanelContainer.new()
	seal.add_theme_stylebox_override("panel",Menus.box_style(Color("#2e2b23"),BORDER,5,6))
	header.add_child(seal)
	seal.add_child(_icon("menu",32))
	var title := VBoxContainer.new()
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_constant_override("separation",3)
	header.add_child(title)
	title.add_child(Menus.label("系统菜单",25,INK,false))
	_context = Menus.label("",12,SUBTLE)
	title.add_child(_context)
	var close_button := _pressable(close)
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_button.text = "返回  Esc"
	header.add_child(close_button)
	var rule := ColorRect.new()
	rule.color = BORDER
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(rule)

func _build_tabs(layout: HBoxContainer) -> void:
	var rail := PanelContainer.new()
	rail.custom_minimum_size.x = 127
	rail.add_theme_stylebox_override("panel",Menus.box_style(Color("#191d1a"),BORDER.darkened(.28),6,6))
	layout.add_child(rail)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation",5)
	rail.add_child(list)
	for entry in TABS:
		var tab := _pressable(_select.bind(entry[0]))
		tab.accessibility_name = entry[1]
		tab.custom_minimum_size.y = 42
		tab.toggle_mode = true
		list.add_child(tab)
		_tabs[entry[0]] = tab
		var text := _row(tab)
		text.add_child(_icon(entry[2],20))
		text.add_child(Menus.label(entry[1],15,INK,false))

func _fit() -> void:
	trigger.size = Vector2(163,45)
	trigger.position = Vector2(size.x-185,size.y-63).floor()
	var width := clampf(size.x-40,1,606)
	var height := clampf(size.y-105,1,438)
	_sheet.size = Vector2(width,height)
	_sheet.position = Vector2(size.x-width-22,size.y-height-77).floor()

func is_open() -> bool:
	return is_instance_valid(_sheet) and _sheet.visible

func configure(show_trigger: bool, view_state: String, available: Dictionary) -> void:
	trigger.visible = show_trigger
	if not show_trigger:
		close()
	var changed := _available != available or _view_state != view_state
	_available = available
	_view_state = view_state
	if is_open() and changed:
		_render()

func display_state(value: int, names: bool, fullscreen: bool) -> void:
	if _zoom==value and _show_names==names and _fullscreen==fullscreen:
		return
	_zoom = value
	_show_names = names
	_fullscreen = fullscreen
	if is_open() and page == "display":
		_render()

func toggle() -> void:
	if is_open():
		close()
	elif trigger.visible:
		_veil.show()
		_sheet.show()
		trigger.tooltip_text = "收起系统菜单"
		_render()
		_tabs[page].grab_focus()
		opened.emit()

func close() -> void:
	_veil.hide()
	_sheet.hide()
	trigger.tooltip_text = "打开系统菜单"

func _dismiss_outside(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		accept_event()
		close()

func _select(tab: String) -> void:
	page = tab
	_render()

func _render() -> void:
	_context.text = {
		"preview":"离线试玩 · 联动后可用全部入口",
		"waiting":"等待原版冒险存档联动",
		"busy":"原版正在处理操作",
		"live":"",
	}.get(_view_state,"")
	_context.visible = not _context.text.is_empty()
	for id in _tabs:
		_tabs[id].set_pressed_no_signal(id==page)
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	if page == "display":
		_render_display()
		return
	for entry in ENTRIES[page]:
		var item := _card(entry[0],entry[1],entry[2],entry[3],requested.emit.bind(entry[4]))
		item.disabled = not _available.has(entry[4])
		if item.disabled:
			item.modulate = Color(1,1,1,.62)
			item.tooltip_text = "需要连接原版冒险存档" if _view_state in ["preview","waiting"] else "当前暂不可用"
		_body.add_child(item)
	if _view_state == "waiting":
		_body.add_child(_card("离线试玩","先体验像素场景和背包","map","F2",requested.emit.bind("preview")))

func _render_display() -> void:
	_body.add_child(_card("切回窗口" if _fullscreen else "全屏显示","切换窗口和全屏","lamp","F11",fullscreen_requested.emit))
	_body.add_child(_card("附近名称 · 常显" if _show_names else "附近名称 · 按需显示",
		"点击切换，也可按住 Alt 临时查看","book","Alt",names_requested.emit))
	var group := PanelContainer.new()
	group.add_theme_stylebox_override("panel",Menus.box_style(Color("#262c26"),BORDER,6,8))
	_body.add_child(group)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",6)
	group.add_child(row)
	var caption := Menus.label("地图缩放",15,INK,false)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption)
	for value in [1,2,3]:
		var zoom_button := Menus.button("%d 倍" % value,zoom_requested.emit.bind(value))
		zoom_button.toggle_mode = true
		zoom_button.set_pressed_no_signal(value==_zoom)
		row.add_child(zoom_button)
	var help := Menus.label("点地面寻路 · 方向键移动 · Shift 斜走\nQ 远程瞄准 · 方向键选格 · 回车确认 · R 装填\nCtrl + 滚轮切换观察层 · 滚轮缩放\nT 追踪感知 · Page Up / Down 请求角色上下层",13,SUBTLE)
	_body.add_child(help)

func _card(title: String, description: String, icon_name: String, key: String, action: Callable) -> Button:
	var button := _pressable(action)
	button.custom_minimum_size.y = 66
	var row := _row(button,10,9)
	var tile := PanelContainer.new()
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_theme_stylebox_override("panel",Menus.box_style(Color("#1b221c"),Color("#515b4d"),5,5))
	row.add_child(tile)
	tile.add_child(_icon(icon_name,25))
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override("separation",3)
	row.add_child(text)
	text.add_child(Menus.label(title,17,INK,false))
	text.add_child(Menus.label(description,12,SUBTLE))
	if not key.is_empty():
		row.add_child(_key(key))
	button.accessibility_name = title
	return button

func _pressable(action: Callable) -> Button:
	var button := Menus.button("",action)
	button.add_theme_stylebox_override("normal",Menus.box_style(Color("#2c352d"),Color("#525b4b"),6,8))
	button.add_theme_stylebox_override("hover",Menus.box_style(Color("#3a473b"),Color("#aa966f"),6,8))
	button.add_theme_stylebox_override("pressed",Menus.box_style(Color("#463e30"),GOLD,6,8))
	button.add_theme_stylebox_override("disabled",Menus.box_style(Color("#222822"),Color("#424941"),6,8))
	return button

func _row(parent: Control, separation := 7, pad := 8) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation",separation)
	parent.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = pad
	line.offset_right = -pad
	return line

func _icon(name: String, side: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = _icons.get_icon(name)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(side,side)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon

func _key(text: String) -> PanelContainer:
	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.add_theme_stylebox_override("panel",Menus.box_style(Color("#202620"),BORDER,4,4))
	cap.add_child(Menus.label(text,12,GOLD,false))
	return cap
