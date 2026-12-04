extends CanvasLayer

signal action_requested(path: String)
signal pile_selected(row: Array, context: bool)

const Atlas = preload("res://atlas.gd")
const Icons = preload("res://item_icons.gd")
const PANEL := Color("#242825")
const SURFACE := Color("#1b201e")
const LINE := Color("#50534a")
const INK := Color("#eee6d7")
const MUTED := Color("#bcb6a9")
const ACCENT := Color("#e1bc7b")
const SUCCESS := Color("#93bba5")
const DANGER := Color("#efb3a1")
const CRAFT_TERMS := {"Blunt small rock":"钝石块","Edged small rock":"尖石","Plant branch":"树枝",
	"Unrotten bone body part":"未腐烂的骨料","Edged item":"带刃工具","Helve":"木柄",
	"No butchery tool available.":"手边没有可用的屠宰工具","No available item.":"手边没有可用材料"}
const ITEM_NAMES := {"WEAPON":"武器","ARMOR":"护甲","SHIELD":"盾牌","HELM":"头盔","PANTS":"腿部装备",
	"GLOVES":"手套","SHOES":"鞋靴","AMMO":"弹药","FOOD":"食物","MEAT":"食物","FISH":"食物","PLANT":"植物",
	"DRINK":"饮品","LIQUID_MISC":"液体","BOOK":"书册","TOOL":"工具","BACKPACK":"背包","BOX":"容器",
	"BAG":"袋子","FLASK":"水囊","QUIVER":"箭袋","COIN":"钱币","GEM":"宝石"}
const NAMES := {"popup":"游戏提示","inventory":"背包与装备","conversation":"交谈",
	"identity":"选择身份","options":"可用动作","storage":"容器","object_rest":"休息",
	"object_detail":"详情","combat":"近身战斗","combat_report":"战斗记录","journal":"冒险日志",
	"travel_plan":"世界地图","travel":"快速旅行","survival":"生存补给","adjacent_pickup":"拾取物品"}
const PAGES := [["agreements","约定"],["events","事件"],["sites","地点"],["people","人物"],
	["factions","势力"],["regions","地理"],["bestiary","生物图鉴"],["artifacts","神器"],["intrigue","阴谋"]]
const JOURNAL_BATCH := 18
const NEEDS := [["hunger","饥饿"],["thirst","口渴"],["fatigue","疲劳"]]
const PHYSICAL := {"STRENGTH":"力量","AGILITY":"敏捷","TOUGHNESS":"韧性",
	"ENDURANCE":"耐力","RECUPERATION":"恢复能力","DISEASE_RESISTANCE":"抗病能力"}
const MENTAL := {"ANALYTICAL_ABILITY":"分析能力","FOCUS":"专注","WILLPOWER":"意志力",
	"CREATIVITY":"创造力","INTUITION":"直觉","PATIENCE":"耐心","MEMORY":"记忆力",
	"LINGUISTIC_ABILITY":"语言能力","SPATIAL_SENSE":"空间感","MUSICALITY":"音乐感",
	"KINESTHETIC_SENSE":"肢体协调","EMPATHY":"共情","SOCIAL_AWARENESS":"社交洞察"}
const SKILLS := {"AXE":"斧术","SWORD":"剑术","DAGGER":"匕首","SPEAR":"矛术","MACE":"钉头锤",
	"HAMMER":"战锤","WHIP":"鞭术","BOW":"弓术","CROSSBOW":"弩术","RANGED_COMBAT":"远程战斗",
	"ARMOR":"护甲运用","SHIELD":"持盾","DODGING":"闪避","WRESTLING":"摔跤",
	"MELEE_COMBAT":"近身战斗","SWIMMING":"游泳","CLIMBING":"攀爬","SNEAK":"潜行",
	"SITUATIONAL_AWARENESS":"观察","TEACHING":"教学","READING":"阅读","THROW":"投掷",
	"TRACKING":"追踪","DISCIPLINE":"自律","MISC_WEAPON":"临时武器","SPEAKING":"演说"}
const RANKS := ["初学","新手","达标","胜任","熟练","精通","能手","专家","职业","卓越",
	"杰出","大师","高阶大师","宗师","大宗师","传奇"]

class ItemRow extends Button:
	var payload := {}
	var caption := ""
	func _get_drag_data(_position: Vector2) -> Variant:
		if payload.is_empty() or disabled:
			return null
		var preview := Label.new()
		preview.text = caption
		set_drag_preview(preview)
		return payload

class ItemColumn extends VBoxContainer:
	signal dropped(payload: Dictionary, destination: String)
	var side := ""
	func _can_drop_data(_position: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.has("side") and data["side"] != side
	func _drop_data(_position: Vector2, data: Variant) -> void:
		dropped.emit(data,side)

var current := {}
var nav := {}
var tracked := {}
var selected_target := false
var _session_key := ""
var _sort := false
var _group := false
var _close: Button
var _title: Label
var _subtitle: Label
var _status: Label
var _body: VBoxContainer
var _mask: ColorRect
var _frame: PanelContainer
var _atlas: Control
var _travel_start: Button
var _travel_target: Button
var _travel_status: Label
var _travel_arrival: Label
var _waiting := false
var _native_close := {}
var _confirm_index := 0
var _journal_filter := ""
var _journal_batch := 0
var _latest := {}
var _local_panel := ""
var _pile_cell := Vector3i.ZERO
var _pile_context := false
var _profile_page := "overview"
var _supplies_tab := ""
var _vitals: HBoxContainer
var _item_filter := ""
var _item_view: VBoxContainer
var _burden_label: Label
var _icons := Icons.new()

func _ready() -> void:
	layer = 4
	_mask = ColorRect.new()
	_mask.theme = chinese_theme()
	_mask.color = Color("#11130fba")
	_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_mask)
	_frame = PanelContainer.new()
	_frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_MINSIZE)
	_frame.offset_left = -525
	_frame.offset_right = 525
	_frame.offset_top = -293
	_frame.offset_bottom = 293
	var frame := box_style(PANEL,Color("#817457"),10,20)
	frame.shadow_color = Color("#080a086e")
	frame.shadow_size = 14
	frame.shadow_offset = Vector2(0,5)
	_frame.add_theme_stylebox_override("panel",frame)
	_mask.add_child(_frame)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation",12)
	_frame.add_child(outer)
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_BEGIN
	header.add_theme_constant_override("separation",12)
	outer.add_child(header)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_constant_override("separation",3)
	header.add_child(heading)
	_title = label("",25)
	heading.add_child(_title)
	_subtitle = label("",13,MUTED)
	heading.add_child(_subtitle)
	_close = button("关闭 · Esc", func(): close_menu())
	_close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	header.add_child(_close)
	var divider := ColorRect.new()
	divider.color = LINE
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.custom_minimum_size.y = 1
	outer.add_child(divider)
	var scroller := ScrollContainer.new()
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroller.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroller)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation",8)
	scroller.add_child(_body)
	_status = label("",14,ACCENT)
	_status.hide()
	outer.add_child(_status)
	_mask.hide()
	get_viewport().size_changed.connect(_fit)
	_fit()

func _fit() -> void:
	var dim := get_viewport().get_visible_rect().size
	var throw_confirm: bool = current.get("kind") == "throw_options"
	var limit := Vector2(320,178) if throw_confirm else Vector2(540,310)
	match current.get("kind"):
		"actions": limit.y = 213
		"popup": limit = Vector2(435,175)
		"game_menu": limit = Vector2(270,215)
		"pile": limit = Vector2(335,265)
		"object_rest", "field_rest": limit = Vector2(430,180)
	if current.get("workbench") is Dictionary:
		limit = Vector2(480,250)
	if current.get("item_detail") is Dictionary:
		limit = Vector2(330,155 if current.get("rows",[]).is_empty() else 230)
	if is_instance_valid(_item_view):
		limit.y = clampf((_body.get_combined_minimum_size().y+128.0)*.5,160,limit.y)
	var half := Vector2(minf(dim.x*.5-18,limit.x),minf(dim.y*.5-18,limit.y))
	_frame.offset_left = -half.x
	_frame.offset_right = half.x
	_frame.offset_top = -half.y
	_frame.offset_bottom = half.y

static func box_style(fill: Color,outline: Color,corner: int,margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(1)
	style.set_corner_radius_all(corner)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	return style

static func chinese_theme() -> Theme:
	var result := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
	result.default_font = font
	result.set_stylebox("normal","LineEdit",box_style(SURFACE,LINE,5,8))
	var focus := box_style(Color.TRANSPARENT,ACCENT,5,0)
	result.set_stylebox("focus","LineEdit",focus)
	result.set_color("font_color","LineEdit",INK)
	result.set_color("font_placeholder_color","LineEdit",MUTED)
	result.set_color("caret_color","LineEdit",ACCENT)
	result.set_color("selection_color","LineEdit",Color("#525c4e"))
	result.set_stylebox("panel","TooltipPanel",box_style(Color("#222824"),Color("#897959"),5,10))
	result.set_color("font_color","TooltipLabel",INK)
	result.set_stylebox("separator","HSeparator",box_style(Color("#515147"),Color.TRANSPARENT,0,0))
	return result

static func label(text: String, size := 16, color := INK, wrap := true) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size",size)
	node.add_theme_color_override("font_color",color)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node

static func speech_card(line: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var accent := Color("#86c8b2") if line.get("own",false) else Color("#e3bd7a")
	var style := box_style(Color("#1b241ef8"),Color("#526957"),6,10)
	style.border_width_left = 3
	style.border_color = style.border_color.lerp(accent,.40)
	card.add_theme_stylebox_override("panel",style)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation",3)
	card.add_child(content)
	content.add_child(label(str(line.get("speaker","交谈")),13,accent))
	var words := label(str(line.get("text","")),16)
	words.custom_minimum_size.y = 22.0
	content.add_child(words)
	return card

static func pile_groups(items: Array) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	var indices := {}
	for item: Array in items:
		var title := str(item[5])
		var count := maxi(1,int(item[7].get("quantity",1)))
		var tail := " [%d]" % count
		if count>1 and title.ends_with(tail):
			title = title.trim_suffix(tail)
		var key := [item[0],item[6],item[7].get("material"),title]
		if indices.has(key):
			groups[indices[key]].quantity += count
		else:
			indices[key] = groups.size()
			groups.append({"title":title.trim_prefix("$").trim_suffix("$"),"quantity":count,"entry":item})
	return groups

static func skin(node: Button) -> void:
	node.add_theme_stylebox_override("normal",box_style(Color("#303630"),LINE,5,8))
	node.add_theme_stylebox_override("hover",box_style(Color("#3c453b"),Color("#a28c65"),5,8))
	node.add_theme_stylebox_override("pressed",box_style(Color("#494533"),ACCENT,5,8))
	node.add_theme_stylebox_override("disabled",box_style(Color("#252b26"),LINE.darkened(.18),5,8))
	node.add_theme_stylebox_override("focus",box_style(Color.TRANSPARENT,ACCENT,5,0))
	node.add_theme_color_override("font_color",INK)
	node.add_theme_color_override("font_disabled_color",MUTED)

static func button(text: String, action: Callable, disabled := false) -> Button:
	var node := Button.new()
	node.text = text
	node.disabled = disabled
	node.pressed.connect(action)
	skin(node)
	return node

func update(snapshot: Dictionary) -> void:
	var session_changed: bool = snapshot.get("session") != _latest.get("session")
	if session_changed:
		_local_panel = ""
		_session_key = ""
		nav = {}
		tracked = {}
		selected_target = false
		_native_close.clear()
	_latest = snapshot
	var next: Variant = snapshot.get("menu")
	if next is Dictionary or not snapshot.get("ready",false):
		_local_panel = ""
	elif _local_panel == "profile":
		next = {"kind":"profile","revision":-1,"title":"人物",
			"profile":snapshot.get("profile",{}),"needs":snapshot.get("needs",{})}
	elif _local_panel == "actions":
		next = {"kind":"actions","revision":-2,"title":"冒险行动"}
	elif _local_panel == "pile":
		next = _read_pile(snapshot)
		if next == null:
			_local_panel = ""
	var location: Variant = next.get("navigation", snapshot.get("navigation")) if next is Dictionary else snapshot.get("navigation")
	if location is Dictionary and location.has("key"):
		var key := str(location["key"])
		if key != _session_key:
			_session_key = key
			selected_target = false
			tracked = {}
			var saved := ConfigFile.new()
			if saved.load("user://waypoints.cfg") == OK:
				tracked = saved.get_value("waypoints",key,{})
		nav = location
	var was := str(current.get("kind",""))
	if next is Dictionary and next.get("kind") == "journal" and next.get("page") != current.get("page"):
		_journal_filter = ""
		_journal_batch = 0
	if was != str(next.get("kind","") if next is Dictionary else ""):
		_supplies_tab = ""
		_item_filter = ""
	_waiting = bool(snapshot.get("world_action_busy",false)) or bool(snapshot.get("inventory_busy",false))
	if next is not Dictionary:
		current = {}
		_native_close.clear()
		_mask.hide()
		return
	if next.get("kind")=="conversation":
		next = next.duplicate()
		next["speech"] = snapshot.get("speech",{})
	var changed: bool = session_changed or int(next.get("revision",0)) != int(current.get("revision",-1)) or next.get("kind") != was
	if next.get("kind") == "profile":
		changed = changed or next.get("profile") != current.get("profile") or next.get("needs") != current.get("needs")
	if next.get("kind") == "conversation":
		changed = changed or next.get("speech") != current.get("speech")
	elif next.get("kind") == "pile":
		changed = changed or next.get("items") != current.get("items") or next.get("fixtures") != current.get("fixtures")
	current = next
	_mask.visible = current.get("kind") != "world_target"
	if changed:
		_confirm_index = 0
		_render()
	else:
		_refresh_travel()
		if current.get("kind") == "survival":
			_refresh_vitals(current.get("needs",{}))
		if is_instance_valid(_burden_label):
			_refresh_burden(_latest.get("burden",{}))
	var result := str(snapshot.get("result",""))
	var message: String = {
		"travel_blocked":"原版当前无法开始快速旅行","travel_end_blocked":"原版当前无法在此结束旅行",
		"travel_stationary":"本次旅行未改变位置","storage_unavailable":"物品当前无法转移",
		"rest_blocked":"床被占用、挡住或已超出可触及范围","rest_unavailable":"原版未能开始休息",
		"jump_needs_stance":"当前处于伏地状态，调整姿态后再试跳跃",
		"action_unavailable":"原版当前没有打开这个操作",
		"survival_unavailable":"原版未完成这次补给操作",
		"menu_changed":"可用选项已更新，请重新选择","inventory_transfer_prompt":"请选择物品的放置位置"
	}.get(result,"")
	_status.text = message if not _waiting else "正在处理…"
	_status.visible = not _status.text.is_empty()
	_retry_native_close(snapshot)

func _retry_native_close(snapshot: Dictionary) -> void:
	if _native_close.is_empty():
		return
	if current.get("kind") != "native_action" or current.get("action_panel") != _native_close.panel or snapshot.get("session") != _native_close.session:
		_native_close.clear()
		return
	if int(snapshot.get("ack",0)) <= int(_native_close.ack):
		return
	var revision: int = _native_close.revision
	_native_close.clear()
	# The native screen can redraw between opening and pressing Esc.
	if snapshot.get("result")=="menu_changed" and int(current.get("revision",0))!=revision:
		_choose(0)

func handle_key(event: InputEventKey) -> bool:
	if current.is_empty() or not event.pressed:
		return false
	var kind := str(current.get("kind",""))
	if kind == "travel":
		var keys := {KEY_W:"N",KEY_UP:"N",KEY_A:"W",KEY_LEFT:"W",KEY_S:"S",KEY_DOWN:"S",KEY_D:"E",KEY_RIGHT:"E"}
		if keys.has(event.physical_keycode):
			_send("/travel/move/"+keys[event.physical_keycode])
			return true
		if event.physical_keycode in [KEY_ESCAPE,KEY_ENTER] and not event.echo:
			_send("/travel/end")
			return true
	if event.echo:
		return false
	match event.physical_keycode:
		KEY_ESCAPE:
			close_menu()
		KEY_ENTER:
			if kind != "popup" and _confirm_index == 0:
				return false
			_choose(_confirm_index)
		KEY_J:
			if kind == "travel_plan":
				_send("/journal")
			elif kind == "journal":
				close_menu()
			else:
				return false
		KEY_M:
			if kind == "journal":
				_send("/travel/map")
			elif kind == "travel_plan":
				close_menu()
			else:
				return false
		KEY_I:
			if kind == "inventory" or kind == "inventory_detail":
				close_menu()
			else:
				return false
		KEY_P, KEY_C:
			if (kind == "profile" and event.physical_keycode == KEY_P) or (kind == "survival" and event.physical_keycode == KEY_C):
				close_menu()
			else:
				return false
		KEY_X:
			if kind != "actions":
				return false
			close_menu()
		KEY_PAGEUP:
			if current.get("can_scroll_up",false):
				_choose(-1)
		KEY_PAGEDOWN:
			if current.get("scrolling",false) and current.get("can_scroll_down",true):
				_choose(-2)
		_:
			return false
	return true

func close_menu() -> void:
	if current.get("kind") in ["profile","actions","pile"]:
		_local_panel = ""
		update(_latest)
	elif _confirm_index > 0:
		_confirm_index = 0
		_render()
	elif current.get("kind") == "travel":
		_send("/travel/end")
	else:
		if current.get("kind") == "native_action" and not _waiting:
			_native_close = {"panel":current.get("action_panel"),"session":_latest.get("session"),
				"ack":_latest.get("ack",0),"revision":int(current.get("revision",0))}
		_choose(0)

func open_local_panel(panel: String) -> bool:
	if not current.is_empty() or not _latest.get("ready",false):
		return false
	if panel == "profile" and not _latest.has("profile"):
		return false
	_local_panel = panel
	update(_latest)
	return true

func open_pile(tile: Vector3i, context: bool) -> void:
	_pile_cell = tile
	_pile_context = context
	open_local_panel("pile")

func _read_pile(snapshot: Dictionary) -> Variant:
	var pos: Array = snapshot.get("pos",[])
	if pos.size()<3 or int(pos[2])!=_pile_cell.z:
		return null
	var items := []
	var fixtures := []
	for row: Array in snapshot.get("entities",[]):
		if Vector3i(int(row[2]),int(row[3]),int(row[4]))!=_pile_cell:
			continue
		if row[0] in ["item","display"]:
			items.append(row)
		elif row[0]=="fixture":
			fixtures.append(row)
	if items.is_empty():
		return null
	return {"kind":"pile","revision":-3,"title":"此处物品","items":items,"fixtures":fixtures}

func _send(path: String) -> void:
	if not _waiting and not current.is_empty() and current.get("kind") != "profile":
		action_requested.emit(path)

func _choose(index: int) -> void:
	_send("/menu/%d/%d" % [int(current.get("revision",0)),index])

func _path(prefix: String, id: int, action: String) -> String:
	return "/%s/%d/%d/%s" % [prefix,int(current.get("revision",0)),id,action]

func _clear_body() -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_atlas = null
	_vitals = null
	_item_view = null
	_burden_label = null

func _render() -> void:
	_clear_body()
	_fit()
	var kind := str(current.get("kind",""))
	_title.text = str(current.get("title",NAMES.get(kind,"物品与交互")))
	_subtitle.text = {
		"storage":"点击转移整叠物品，或拖到另一侧",
		"actions":"探索、制作与休息",
		"travel_plan":"选择追踪地点，再开始快速旅行",
	}.get(kind,"")
	if kind == "inventory" and current.get("layout") == "inventory_grid":
		_subtitle.text = "点击查看操作，拖动装备，悬停查看详情"
	_subtitle.visible = not _subtitle.text.is_empty()
	_close.text = "确定" if kind == "popup" else ("结束旅行 · Esc" if kind == "travel" else "关闭 · Esc")
	if kind == "throw_options":
		_close.text = "取消 · Esc"
	elif kind == "game_menu":
		_close.text = "继续冒险 · Esc"
	match kind:
		"game_menu":
			_render_game_menu()
		"object_detail", "inventory_detail":
			if current.get("item_detail") is Dictionary:
				_render_item_detail()
			else:
				_render_rows()
		"pile":
			_render_pile()
		"conversation":
			var line: Dictionary = current.get("speech",{})
			if not line.is_empty():
				_body.add_child(speech_card(line))
			_render_rows()
		"travel", "travel_plan":
			_render_travel(kind == "travel")
		"journal":
			_render_journal()
		"profile":
			_render_profile()
		"unit_detail":
			if current.has("profile"):
				_render_profile()
			else:
				_render_rows()
		"actions":
			_render_actions()
		"native_action":
			if current.get("workbench") is Dictionary:
				_render_workbench()
			else:
				_render_rows()
		"survival":
			_render_survival()
		"storage", "inventory":
			if kind == "storage" or current.get("layout") == "inventory_grid":
				_render_items(kind)
			else:
				_render_rows()
		"barter":
			_render_trade()
		"object_rest", "field_rest":
			if current.get("rest") is Dictionary:
				_render_rest()
			else:
				_render_rows()
		_:
			_render_rows()

func _render_game_menu() -> void:
	_body.add_child(label("保存、退出和游戏设置在原版窗口完成。",15,MUTED))
	var handoff := button("最小化 2.5D 窗口",func(): get_window().mode = Window.MODE_MINIMIZED)
	handoff.custom_minimum_size.y = 40
	handoff.tooltip_text = "切回《矮人要塞》后，原版暂停菜单会保持打开"
	_body.add_child(handoff)
	var options: Array = current.get("rows",[])
	if not options.is_empty():
		var available := PackedStringArray()
		for option: Dictionary in options:
			available.append(str(option.get("label","")))
		_body.add_child(label("原版当前可用",13,ACCENT,false))
		_body.add_child(label("  ·  ".join(available),14,INK))

func _render_item_detail() -> void:
	var detail: Dictionary = current.item_detail
	var facts := HBoxContainer.new()
	facts.add_theme_constant_override("separation",20)
	_body.add_child(facts)
	for field in [["weight","重量"],["material","材质"],["quantity","数量"]]:
		if not detail.has(field[0]):
			continue
		var fact := VBoxContainer.new()
		fact.add_theme_constant_override("separation",2)
		fact.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		facts.add_child(fact)
		fact.add_child(label(field[1],12,MUTED,false))
		fact.add_child(label(str(detail[field[0]]),16))
	if detail.has("inscription"):
		var inscription := PanelContainer.new()
		inscription.add_theme_stylebox_override("panel",box_style(SURFACE,LINE,6,12))
		_body.add_child(inscription)
		var text := VBoxContainer.new()
		text.add_theme_constant_override("separation",5)
		inscription.add_child(text)
		text.add_child(label("铭文",12,ACCENT,false))
		text.add_child(label("“%s”" % detail.inscription,17))
	if detail.has("location"):
		_body.add_child(label(str(detail.location),14,MUTED))
	if not current.get("rows",[]).is_empty():
		_body.add_child(label("容器内",13,ACCENT,false))
		_render_rows()

func _render_pile() -> void:
	var groups := pile_groups(current.items)
	var total := 0
	for group in groups:
		total += int(group.quantity)
	_subtitle.text = "%d 件  ·  %d 种" % [total,groups.size()]
	_subtitle.show()
	for row: Array in current.fixtures:
		var fixture := button("家具  ·  "+str(row[5]),_pick_from_pile.bind(row))
		fixture.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_body.add_child(fixture)
	for group in groups:
		var row: Array = group.entry
		var caption := str(group.title)
		if row[6] in ["TABLE","WEAPONRACK","ARMORSTAND"]:
			caption = "家具  ·  "+caption
		if int(group.quantity)>1:
			caption += "  ×%d" % int(group.quantity)
		var entry := button(caption,_pick_from_pile.bind(row))
		entry.icon = _icons.get_icon(str(row[6]))
		entry.add_theme_constant_override("icon_max_width",20)
		entry.alignment = HORIZONTAL_ALIGNMENT_LEFT
		entry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		entry.tooltip_text = str(row[5])
		_body.add_child(entry)

func _pick_from_pile(row: Array) -> void:
	close_menu()
	pile_selected.emit(row,_pile_context)

func _render_rows() -> void:
	for key in ["phase","summary","reply"]:
		if current.has(key):
			_body.add_child(label(str(current[key]),14,MUTED))
	var rows: Variant = current.get("rows",[])
	if rows is Array:
		for i in rows.size():
			var row: Dictionary = rows[i]
			var text := str(row.get("label",""))
			if row.has("detail"):
				text += "\n"+str(row["detail"]).replace("用 WASD 尝试通过","试着向门所在格移动")
			if row.get("instruction",false):
				_body.add_child(label(text,16,MUTED))
			else:
				if current.get("kind") == "throw_options":
					text = "投向  " + text
				if row.get("modifier",false) and row.get("active",false):
					text = "✓  " + text
				var item := button(text,_row_pressed.bind(i+1,row))
				item.alignment = HORIZONTAL_ALIGNMENT_LEFT
				_body.add_child(item)
	_add_pages()

func _row_pressed(index: int, row: Dictionary) -> void:
	if not row.get("confirm",false):
		_choose(index)
		return
	_confirm_index = index
	_clear_body()
	_body.add_child(label(str(row.get("label","执行动作")),23))
	var choices := HBoxContainer.new()
	_body.add_child(choices)
	choices.add_child(button("返回",func(): close_menu()))
	choices.add_child(button("确认 · Enter",_choose.bind(index)))

func _add_pages() -> void:
	if current.get("scrolling",false):
		var row := HBoxContainer.new()
		row.add_child(button("上一页",_choose.bind(-1),not current.get("can_scroll_up",false)))
		row.add_child(button("下一页",_choose.bind(-2),not current.get("can_scroll_down",true)))
		_body.add_child(row)

func _render_workbench() -> void:
	var bench: Dictionary = current["workbench"]
	var stage := str(bench.get("stage",""))
	var heading: String = {
		"MAIN_LIST":"选择配方",
		"CHOOSE_REACTION_REAGENT":"选择材料",
		"CHOOSE_BUTCHER_TARGET":"选择处理对象",
		"CHOOSE_BUTCHER_CUTTER":"选择切割工具",
		"SPECIFY_REACTION_IMAGES":"设置图案",
		"FINISHED_REACTION_IMAGES":"核对图案",
	}.get(stage,"可用操作")
	var columns := _tabular(heading,"制作进度" if stage != "MAIN_LIST" else "材料来源")
	var list := columns[0]
	var overview := columns[1]
	list.get_parent().size_flags_stretch_ratio = 1.6
	var options: Variant = current.get("rows",[])
	if options is Array and not options.is_empty():
		for i in options.size():
			var row: Dictionary = options[i]
			var text := str(row.get("label",""))
			var detail := str(row.get("detail",""))
			if not detail.is_empty():
				for term in CRAFT_TERMS:
					detail = detail.replace(term,CRAFT_TERMS[term])
				text += "\n" + detail.replace("Needs: ","需要 ").replace("[not consumed]","（保留）").replace("[consumed]","（消耗）")
			var choice := button(text,_row_pressed.bind(i+1,row),row.get("instruction",false))
			choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
			choice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			list.add_child(choice)
	else:
		var art := stage in ["SPECIFY_REACTION_IMAGES","FINISHED_REACTION_IMAGES"]
		var message := "请在原版窗口设置或确认图案。" if art else "当前没有可选项。"
		list.add_child(label(message,15,MUTED))
	_add_pages()
	if stage == "MAIN_LIST":
		overview.add_child(label("制作可用手里拿着的物品，或脚下地格里的物品。",16,MUTED))
		return
	if bench.has("recipe"):
		overview.add_child(label(str(bench["recipe"]),20))
	if bench.has("target"):
		overview.add_child(label(str(bench["target"].get("label","")),17))
	if bench.has("step"):
		overview.add_child(label("材料 %d / %d" % [int(bench.step),int(bench.steps)],13,MUTED))
		var progress := HBoxContainer.new()
		progress.add_theme_constant_override("separation",4)
		overview.add_child(progress)
		for index in int(bench.steps):
			var segment := ColorRect.new()
			segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
			segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			segment.custom_minimum_size.y = 4
			segment.color = SUCCESS if index+1<int(bench.step) else (ACCENT if index+1==int(bench.step) else LINE)
			progress.add_child(segment)
	if bench.has("ingredient"):
		overview.add_child(label(str(bench.ingredient),16))
	if int(bench.get("remaining",0)) > 0:
		overview.add_child(label("当前材料还需 %d" % int(bench.remaining),16))
	if bench.has("preserve"):
		var retained: bool = bench["preserve"]
		overview.add_child(label("使用后保留" if retained else "用于制作，会消耗",15,
			Color("#a9d6c2") if retained else Color("#e8bd88")))
	if bench.has("available"):
		overview.add_child(label("可选项 %d" % int(bench.available),14,MUTED))
	var selected: Variant = bench.get("selected",[])
	if selected is Array and not selected.is_empty():
		overview.add_child(HSeparator.new())
		overview.add_child(label("已选材料",16))
		for item in selected:
			overview.add_child(label(str(item.get("label","")),15,MUTED))

static func need_description(level: int) -> String:
	return ["正常","轻度","中度","严重"][clampi(level,0,3)] if level >= 0 else "无需"

static func burden_name(level: int) -> String:
	return ["负重正常","超重","严重超重"][clampi(level,0,2)]

static func burden_color(level: int) -> Color:
	return DANGER if level >= 2 else (ACCENT if level == 1 else MUTED)

func _add_burden() -> void:
	_burden_label = label("",14)
	_body.add_child(_burden_label)
	_refresh_burden(_latest.get("burden",{}))

func _refresh_burden(burden: Dictionary) -> void:
	_burden_label.visible = not burden.is_empty()
	if burden.is_empty():
		return
	var level := int(burden.get("level",0))
	var text := "%s  ·  %.2f / %.2f Γ" % [burden_name(level),float(burden.weight)/100.0,float(burden.limit)/100.0]
	_burden_label.text = text + "  ·  移动减慢" if level > 0 else text
	_burden_label.add_theme_color_override("font_color",burden_color(level))

func _add_vitals(needs: Dictionary) -> void:
	_vitals = HBoxContainer.new()
	_vitals.add_theme_constant_override("separation",8)
	_body.add_child(_vitals)
	_refresh_vitals(needs)

func _refresh_vitals(needs: Dictionary) -> void:
	if not is_instance_valid(_vitals):
		return
	var revision := hash(needs)
	if _vitals.get_meta("revision",-1) == revision:
		return
	_vitals.set_meta("revision",revision)
	for child in _vitals.get_children():
		_vitals.remove_child(child)
		child.queue_free()
	for entry in NEEDS:
		if needs.has(entry[0]):
			var level := int(needs[entry[0]])
			_vital_card(entry[1],need_description(level),level)
	if needs.has("blood"):
		var blood := int(needs["blood"])
		_vital_card("剩余血量","%d%%" % blood,2 if blood < 60 else (1 if blood < 100 else 0))
	if needs.has("wounds"):
		var wounds := int(needs["wounds"])
		_vital_card("伤势","%d 处" % wounds,1 if wounds > 0 else 0)

func _vital_card(title: String, value: String, severity: int) -> void:
	var tone := DANGER if severity >= 2 else (ACCENT if severity == 1 else Color("#b8d7ca"))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",box_style(SURFACE,tone.darkened(.55),6,10))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vitals.add_child(card)
	var contents := VBoxContainer.new()
	card.add_child(contents)
	var caption := label(title,13,MUTED)
	var text := label(value,20,tone)
	for node in [caption,text]:
		node.autowrap_mode = TextServer.AUTOWRAP_OFF
		contents.add_child(node)

func _render_profile() -> void:
	var profile: Dictionary = current.get("profile",{})
	var header := HBoxContainer.new()
	_body.add_child(header)
	var name := label(str(profile.get("name","冒险者")),20)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name)
	var race := str(profile.get("race",""))
	race = {"DWARF":"矮人","ELF":"精灵","HUMAN":"人类","GOBLIN":"哥布林","KOBOLD":"狗头人"}.get(race,race)
	if profile.has("age"):
		header.add_child(label("%s · %d 岁" % [race,int(profile["age"])],14,MUTED,false))
	_add_vitals(current.get("needs",{}))
	if current.get("kind") == "profile":
		_add_burden()
	var tabs := HBoxContainer.new()
	_body.add_child(tabs)
	tabs.add_child(button("属性",_select_profile_page.bind("overview"),_profile_page == "overview"))
	tabs.add_child(button("技能",_select_profile_page.bind("skills"),_profile_page == "skills"))
	tabs.add_child(button("伤势与状态",_select_profile_page.bind("health"),_profile_page == "health"))
	if _profile_page == "overview":
		var columns := _tabular("身体属性","精神属性")
		_profile_attributes(columns[0],profile.get("physical",{}),PHYSICAL)
		_profile_attributes(columns[1],profile.get("mental",{}),MENTAL)
	elif _profile_page == "skills":
		_profile_skills(profile.get("skills",[]))
	else:
		_profile_health(profile.get("health",{}))

func _profile_health(data: Dictionary) -> void:
	if data.is_empty():
		_body.add_child(label("当前桥接未提供详细人物状态",15,MUTED))
		return
	var columns := _tabular("伤势明细","行动与擒抱")
	var wounds: Variant = data.get("wounds",[])
	if wounds is not Array or wounds.is_empty():
		columns[0].add_child(label("暂无伤势记录",15,MUTED))
	else:
		for wound: Dictionary in wounds:
			_health_wound(columns[0],wound)
	var status := columns[1]
	status.add_child(label("姿态 · %s" % ("伏地" if data.get("grounded",false) else "直立"),15))
	for entry in [["stance","支撑部位"],["grasp","抓握部位"]]:
		var counts: Dictionary = data.get(entry[0],{})
		var available := int(counts.get("count",0))
		var total := int(counts.get("max",0))
		if total > 0:
			status.add_child(label("%s · %d / %d 可用" % [entry[1],available,total],15,
				DANGER if available < total else INK))
	var conditions: Variant = data.get("conditions",[])
	if conditions is Array and not conditions.is_empty():
		status.add_child(label(" · ".join(PackedStringArray(conditions)),15,DANGER))
	status.add_child(HSeparator.new())
	status.add_child(label("擒抱状态",16,ACCENT))
	var holds: Variant = data.get("holds",[])
	if holds is not Array or holds.is_empty():
		status.add_child(label("当前没有擒抱",15,MUTED))
	else:
		for hold: Dictionary in holds:
			var direction := str(hold.get("direction","mutual"))
			var role: String = {"incoming":"被控制","outgoing":"正在控制"}.get(direction,"牵制中")
			var text := "%s · %s\n%s" % [role,hold.get("state","擒抱"),hold.get("partner","未知对象")]
			status.add_child(label(text,15,DANGER if direction == "incoming" else ACCENT))
			var detail: Array[String] = []
			if hold.has("self_part"):
				detail.append("自身 · "+str(hold["self_part"]))
			if hold.has("other_part"):
				detail.append("对方 · "+str(hold["other_part"]))
			if not detail.is_empty():
				status.add_child(label("   ".join(detail),13,MUTED))

func _health_wound(parent: VBoxContainer, wound: Dictionary) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",box_style(SURFACE,Color("#77564a"),6,9))
	parent.add_child(card)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation",4)
	card.add_child(details)
	var parts: Variant = wound.get("parts",[])
	if parts is Array:
		for part: Dictionary in parts:
			var part_label := str(part.get("name","未知部位"))
			var missing := bool(part.get("missing",false))
			details.add_child(label(part_label+(" · 已缺失" if missing else ""),16,DANGER if missing else ACCENT))
			var layers: Variant = part.get("layers",[])
			if layers is Array:
				for layer: Dictionary in layers:
					var location := str(layer.get("tissue","组织"))
					var effects: Variant = layer.get("effects",[])
					var description := "受损"
					if effects is Array and not effects.is_empty():
						description = " / ".join(PackedStringArray(effects))
					details.add_child(label("%s · %s" % [location,description],14))
	if details.get_child_count()==0:
		details.add_child(label("全身状况",16,ACCENT))
	var signs: Variant = wound.get("effects",[])
	if signs is Array and not signs.is_empty():
		details.add_child(label(" · ".join(PackedStringArray(signs)),14,DANGER))

func _select_profile_page(page: String) -> void:
	_profile_page = page
	_render()

func _profile_attributes(column: VBoxContainer, stats: Dictionary, names: Dictionary) -> void:
	if stats.is_empty():
		column.add_child(label("无可显示的属性",14,MUTED))
		return
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",12)
	grid.add_theme_constant_override("v_separation",4)
	column.add_child(grid)
	for key in names:
		if stats.has(key):
			var caption := label(names[key],14,MUTED)
			caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(caption)
			grid.add_child(label(str(int(stats[key])),15,INK,false))

func _profile_skills(data: Variant) -> void:
	if data is not Array or data.is_empty():
		_body.add_child(label("暂无已获得经验的技能",15,MUTED))
		return
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation",16)
	grid.add_theme_constant_override("v_separation",8)
	_body.add_child(grid)
	for pair in [["技能",0],["等级",135],["本级经验",135],["当前有效等级",135]]:
		var heading := label(pair[0],13,MUTED,false)
		heading.custom_minimum_size.x = pair[1]
		grid.add_child(heading)
	for skill: Dictionary in data:
		var caption: String = SKILLS.get(skill.get("key",""),str(skill.get("label","")))
		var level := int(skill.get("rating",0))
		var rank: String = RANKS[level] if level >= 0 and level < RANKS.size() else str(skill.get("rank",""))
		var row := label(caption,15)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(row)
		grid.add_child(label("%s  %d" % [rank,level],15,ACCENT,false))
		grid.add_child(label(str(int(skill.get("experience",0))),15,INK,false))
		var effective := int(skill.get("effective",level))
		grid.add_child(label(str(effective),15,DANGER if effective < level else INK,false))

func _render_survival() -> void:
	var needs: Dictionary = current.get("needs",{})
	_add_vitals(needs)
	var rows: Variant = current.get("rows",[])
	var counts := {"eat":0,"drink":0}
	if rows is Array:
		for row: Dictionary in rows:
			var action := str(row.get("action",""))
			if counts.has(action) and not row.get("instruction",false):
				counts[action] += 1
	if _supplies_tab.is_empty():
		var prefer_drink: bool = int(needs.get("thirst",0)) > int(needs.get("hunger",0))
		_supplies_tab = "drink" if counts["drink"] > 0 and (prefer_drink or counts["eat"] == 0) else "eat"
	var tabs := HBoxContainer.new()
	_body.add_child(tabs)
	tabs.add_child(button("食物 · %d" % int(counts["eat"]),_select_supplies.bind("eat"),_supplies_tab == "eat"))
	tabs.add_child(button("饮品 · %d" % int(counts["drink"]),_select_supplies.bind("drink"),_supplies_tab == "drink"))
	var shown := 0
	if rows is Array:
		for i in rows.size():
			var row: Dictionary = rows[i]
			if row.get("action") != _supplies_tab:
				continue
			var item: Dictionary = row.get("item",{})
			var text := str(row.get("label",""))
			var blocked := bool(row.get("instruction",false))
			var action := "饮用" if _supplies_tab == "drink" else "进食"
			var detail := str(row.get("detail",action))
			if item.has("container"):
				detail += " · " + str(item["container"])
			var card := button("%s\n%s" % [text,detail],_choose.bind(i+1),blocked)
			card.alignment = HORIZONTAL_ALIGNMENT_LEFT
			if blocked:
				card.add_theme_stylebox_override("disabled",box_style(Color("#382428"),Color("#75464a"),7,8))
				card.add_theme_color_override("font_disabled_color",DANGER)
			_body.add_child(card)
			shown += 1
	if shown == 0:
		_body.add_child(label("没有原版可饮用的饮品" if _supplies_tab == "drink" else "没有原版可食用的食物",15,MUTED))

func _select_supplies(tab: String) -> void:
	_supplies_tab = tab
	_render()

func _render_actions() -> void:
	var groups := [
		["探索","map", [["movement","移动方式"],["stance","调整姿态"],["sneak","切换潜行"],["search","搜索周围"],["hold","抓握与攀爬"],["jump","跳跃"]]],
		["物品与能力","tool", [["craft","制作与加工"],["item","使用物品"],["ability","角色能力"],["draw","收起或拔出武器"],["toss","投掷物品"]]],
		["营地与社交","book", [["rest","原地休息"],["wait","短暂等待"],["companions","查看同伴"],["perform","表演与创作"],["reports","冒险消息"]]],
	]
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation",12)
	_body.add_child(layout)
	for group in groups:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.add_theme_stylebox_override("panel",box_style(SURFACE,LINE,6,12))
		layout.add_child(panel)
		var options := VBoxContainer.new()
		options.add_theme_constant_override("separation",7)
		panel.add_child(options)
		var heading := HBoxContainer.new()
		heading.add_theme_constant_override("separation",7)
		options.add_child(heading)
		var icon := TextureRect.new()
		icon.texture = _icons.get_icon(group[1])
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(21,21)
		heading.add_child(icon)
		heading.add_child(label(group[0],17,ACCENT,false))
		for entry in group[2]:
			var action := button(entry[1],_send.bind("/action/"+entry[0]))
			action.alignment = HORIZONTAL_ALIGNMENT_LEFT
			options.add_child(action)

func _render_rest() -> void:
	_body.add_child(label("选择休息方式与时长",16,MUTED))
	for mode in [["sleep","睡觉"],["wait","等待"]]:
		var row := HBoxContainer.new()
		_body.add_child(row)
		var heading := label(mode[1])
		heading.custom_minimum_size.x = 90
		row.add_child(heading)
		for entry in [["1","1 小时"],["3","3 小时"],["6","6 小时"],["dawn","直到天亮"]]:
			var path := "/rest/%d/%s/%s" % [int(current["revision"]),mode[0],entry[0]]
			row.add_child(button(entry[1],_send.bind(path)))

func _tabular(title_a: String,title_b: String,parent: VBoxContainer = null) -> Array[VBoxContainer]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	(parent if parent else _body).add_child(row)
	var columns: Array[VBoxContainer] = []
	for name in [title_a,title_b]:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.add_theme_stylebox_override("panel",box_style(SURFACE,LINE,6,12))
		row.add_child(panel)
		var column := ItemColumn.new()
		column.add_theme_constant_override("separation",6)
		panel.add_child(column)
		column.add_child(label(name,19,ACCENT))
		columns.append(column)
	return columns

func _render_items(kind: String) -> void:
	_add_burden()
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation",7)
	_body.add_child(controls)
	var search := LineEdit.new()
	search.placeholder_text = "搜索名称、类别或材质"
	search.text = _item_filter
	search.clear_button_enabled = true
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(_set_item_filter.bind(kind))
	controls.add_child(search)
	controls.add_child(button("名称排序" + (" ✓" if _sort else ""),func(): _sort = not _sort; _render()))
	controls.add_child(button("按类别整理" + (" ✓" if _group else ""),func(): _group = not _group; _render()))
	_item_view = VBoxContainer.new()
	_item_view.add_theme_constant_override("separation",8)
	_body.add_child(_item_view)
	_render_item_columns(kind)

func _set_item_filter(text: String, kind: String) -> void:
	_item_filter = text
	_render_item_columns(kind)

func _render_item_columns(kind: String) -> void:
	for child in _item_view.get_children():
		_item_view.remove_child(child)
		child.queue_free()
	var storage := kind == "storage"
	var summary: Dictionary = current.get("storage",{}) if storage else current.get("backpack",{})
	var columns := _tabular("你的背包" if storage else "装备","容器内" if storage else "背包",_item_view)
	var lists := {"pack":columns[0 if storage else 1], "container" if storage else "equip":columns[1 if storage else 0]}
	for side in lists:
		var column: ItemColumn = lists[side]
		column.side = side
		column.dropped.connect(_drop_item)
	if storage:
		_capacity(columns[0],int(summary.get("pack_used",0)),int(summary.get("pack_capacity",0)))
		_capacity(columns[1],int(summary.get("used",0)),int(summary.get("capacity",0)))
	elif summary.has("label"):
		columns[1].add_child(label(str(summary["label"]),13,MUTED))
	var rows: Variant = current.get("rows",[])
	if rows is not Array:
		return
	var grids := {}
	var count_by_side := {}
	var pickup := 0
	var ordered: Array = []
	for i in rows.size():
		ordered.append([i+1,rows[i]])
	ordered.sort_custom(_item_order)
	var query := _item_filter.strip_edges().to_lower()
	var hand_columns := {}
	for entry in ordered:
		var i: int = entry[0]
		var row: Dictionary = entry[1]
		var side := str(row.get("side",""))
		if not lists.has(side):
			if row.get("action") == "pickup" and not row.get("instruction",false):
				pickup = i
			continue
		var item: Dictionary = row.get("item",{})
		var category := str(item.get("kind",""))
		var kind_label: String = ITEM_NAMES.get(category,category)
		var material: Dictionary = item.get("material",{}) if item.get("material") is Dictionary else {}
		var needle := "%s %s %s %s" % [row.get("label",""),kind_label,category,material.get("name","")]
		if not query.is_empty() and query not in needle.to_lower():
			continue
		var group := ""
		if side == "equip":
			group = {"left":"左手","right":"右手","other":"其他手持"}.get(row.get("hand"),"已穿戴")
		elif _group:
			group = kind_label
		var group_key := side+"/"+group
		if not grids.has(group_key):
			var slot := str(row.get("hand",""))
			var hand_group := side == "equip" and slot in ["left","right"]
			if hand_group and hand_columns.is_empty():
				var hands := HBoxContainer.new()
				hands.add_theme_constant_override("separation",6)
				lists[side].add_child(hands)
				for hand in ["left","right"]:
					var column := VBoxContainer.new()
					column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					column.add_theme_constant_override("separation",6)
					hands.add_child(column)
					column.add_child(label("左手" if hand=="left" else "右手",13,SUCCESS))
					hand_columns[hand] = column
			var grid := GridContainer.new()
			grid.columns = 2 if not hand_group and get_viewport().get_visible_rect().size.x >= 1120 else 1
			grid.add_theme_constant_override("h_separation",6)
			grid.add_theme_constant_override("v_separation",6)
			var parent: VBoxContainer = hand_columns[slot] if hand_group else lists[side]
			if not hand_group and not group.is_empty():
				parent.add_child(label(group,13,SUCCESS))
			parent.add_child(grid)
			grids[group_key] = grid
		count_by_side[side] = int(count_by_side.get(side,0))+1
		var payload := {"revision":int(current["revision"]),"side":side,"id":int(item.get("id",-1)),"kind":kind}
		var node := _item_card(row,item,category,kind_label,material,payload)
		if storage:
			node.pressed.connect(_drop_item.bind(payload,"container" if side == "pack" else "pack"))
		else:
			node.pressed.connect(_choose.bind(i))
			node.gui_input.connect(_right_click.bind(i))
		grids[group_key].add_child(node)
	for side in lists:
		if not count_by_side.has(side):
			lists[side].add_child(label("没有匹配物品" if not query.is_empty() else "暂无物品",14,MUTED))
	if pickup > 0:
		_item_view.add_child(button("拾取整个容器",_choose.bind(pickup)))
	_fit.call_deferred()

func _capacity(column: VBoxContainer, used: int, total: int) -> void:
	column.add_child(label("容量  %d / %d" % [used,total] if total>0 else "没有可用容量",13,MUTED))
	if total <= 0:
		return
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = total
	bar.value = used
	bar.custom_minimum_size.y = 5
	bar.add_theme_stylebox_override("background",box_style(Color("#363b34"),Color.TRANSPARENT,2,0))
	bar.add_theme_stylebox_override("fill",box_style(ACCENT if used>=total else SUCCESS,Color.TRANSPARENT,2,0))
	column.add_child(bar)

func _item_card(row: Dictionary,item: Dictionary,category: String,kind_label: String,
		material: Dictionary,payload: Dictionary) -> ItemRow:
	var node := ItemRow.new()
	node.caption = str(row.get("label",""))
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.custom_minimum_size = Vector2(122,57)
	node.disabled = row.get("instruction",false)
	skin(node)
	if node.disabled:
		node.add_theme_stylebox_override("disabled",box_style(Color("#3a2826"),Color("#875d53"),5,8))
	else:
		node.payload = payload
	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation",8)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 8
	content.offset_right = -8
	var image := TextureRect.new()
	image.texture = _icons.get_icon(category)
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2(32,32)
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(image)
	var labels := VBoxContainer.new()
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	labels.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	labels.add_theme_constant_override("separation",2)
	content.add_child(labels)
	var title := label(node.caption,14,DANGER if node.disabled else INK,false)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	labels.add_child(title)
	var quantity := int(item.get("quantity",1))
	var reason := str(row.get("detail",""))
	var line := reason if node.disabled else (kind_label + ("  ×%d" % quantity if quantity>1 else ""))
	var details := label(line,11,DANGER if node.disabled else MUTED,false)
	details.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	labels.add_child(details)
	var tip: Array[String] = [node.caption,kind_label]
	if material.has("name"):
		tip.append("材质  "+str(material["name"]))
	if item.has("quantity"):
		tip.append("数量  %d" % quantity)
	if item.has("quality"):
		tip.append("品质  "+["普通","精制","上等","优质","卓越","杰作"][clampi(int(item["quality"]),0,5)])
	if item.has("wear"):
		tip.append("状态  "+["完好","轻微磨损","磨损","严重磨损"][clampi(int(item["wear"]),0,3)])
	if item.has("container"):
		tip.append("容器  "+str(item["container"]))
	if not reason.is_empty():
		tip.append(reason)
	node.tooltip_text = "\n".join(tip)
	return node

func _item_order(a: Array,b: Array) -> bool:
	var row_a: Dictionary = a[1]
	var row_b: Dictionary = b[1]
	if row_a.get("side") != row_b.get("side"):
		return str(row_a.get("side","")) < str(row_b.get("side",""))
	if row_a.get("side") == "equip" and row_a.get("hand") != row_b.get("hand"):
		return str(row_a.get("hand","worn")) < str(row_b.get("hand","worn"))
	if _group:
		var cat_a := str(row_a.get("item",{}).get("kind",""))
		var cat_b := str(row_b.get("item",{}).get("kind",""))
		if cat_a != cat_b:
			return cat_a < cat_b
	if _sort:
		return str(row_a.get("label","")).naturalnocasecmp_to(str(row_b.get("label",""))) < 0
	return a[0] < b[0]

func _right_click(event: InputEvent,index: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_choose(index)

func _drop_item(payload: Dictionary, destination: String) -> void:
	if payload["id"] < 0 or payload["kind"] != current.get("kind") or payload["revision"] != int(current.get("revision",-1)):
		return
	if payload["kind"] == "storage":
		_send(_path("storage",payload["id"],"take" if destination == "pack" else "store"))
	else:
		_send(_path("inventory",payload["id"],destination))

func _render_trade() -> void:
	var columns := _tabular("对方物品","你的物品")
	if current.has("reply"):
		_body.add_child(label(str(current["reply"]),15,ACCENT))
	var rows: Variant = current.get("rows",[])
	if rows is not Array:
		return
	for i in rows.size():
		var row: Dictionary = rows[i]
		if row.get("action") == "submit":
			_body.add_child(button("核对并提交报价",_review_trade.bind(i+1),row.get("instruction",false)))
		elif row.has("side"):
			var column := columns[int(row["side"])]
			var line := HBoxContainer.new()
			column.add_child(line)
			var title := label(str(row.get("label",""))+"  ×"+str(int(row.get("max",0))),15)
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(title)
			var amount := SpinBox.new()
			amount.max_value = float(row.get("max",0))
			amount.value = float(row.get("amount",0))
			line.add_child(amount)
			line.add_child(button("应用",_trade_amount.bind(i+1,amount)))

func _trade_amount(i: int, amount: SpinBox) -> void:
	_send(_path("barter",i,str(int(amount.value))))

func _review_trade(index: int) -> void:
	_confirm_index = index
	_clear_body()
	var rows: Array = current.get("rows",[])
	for row: Dictionary in rows:
		if int(row.get("amount",0)) > 0:
			_body.add_child(label("%s · %s ×%d" % ["收取" if int(row["side"]) == 0 else "交出",row.get("label",""),int(row["amount"])]))
	_body.add_child(button("确认提交",_choose.bind(index)))
	_body.add_child(button("返回",func(): close_menu()))

func _render_journal() -> void:
	var bar := HBoxContainer.new()
	_body.add_child(bar)
	for page in PAGES:
		bar.add_child(button(page[1],_send.bind("/journal/page/"+page[0]),current.get("page") == page[0]))
	var search := LineEdit.new()
	search.placeholder_text = "搜索日志"
	search.text = _journal_filter
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(search)
	var columns := _tabular("条目","详情")
	var list := columns[0]
	var detail := columns[1]
	search.text_changed.connect(_journal_entries.bind(list,detail))
	_journal_entries(_journal_filter,list,detail,false)

func _journal_entries(filter: String,list: VBoxContainer,detail: VBoxContainer,reset_batch := true) -> void:
	if reset_batch:
		_journal_batch = 0
	_journal_filter = filter
	for child in list.get_children().slice(1):
		list.remove_child(child)
		child.queue_free()
	var entries: Variant = current.get("rows",[])
	if entries is not Array:
		entries = []
	var matches: Array[Dictionary] = []
	var needle := filter.strip_edges().to_lower()
	for row: Dictionary in entries:
		if not needle.is_empty() and not str(row.get("label","")).to_lower().contains(needle):
			continue
		matches.append(row)
	if matches.size() > JOURNAL_BATCH:
		var last := ceili(float(matches.size())/JOURNAL_BATCH)-1
		_journal_batch = clampi(_journal_batch,0,last)
		var pages := HBoxContainer.new()
		pages.add_child(button("上页",_change_journal_batch.bind(-1,list,detail),_journal_batch == 0))
		pages.add_child(label("%d / %d" % [_journal_batch+1,last+1],14,MUTED,false))
		pages.add_child(button("下页",_change_journal_batch.bind(1,list,detail),_journal_batch == last))
		list.add_child(pages)
	var batch := matches.slice(_journal_batch*JOURNAL_BATCH,(_journal_batch+1)*JOURNAL_BATCH)
	for row: Dictionary in batch:
		var entry := button(str(row.get("label","")),_journal_detail.bind(row,detail))
		entry.alignment = HORIZONTAL_ALIGNMENT_LEFT
		entry.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		list.add_child(entry)
	_journal_detail(batch[0] if not batch.is_empty() else {},detail)

func _change_journal_batch(direction: int,list: VBoxContainer,detail: VBoxContainer) -> void:
	_journal_batch += direction
	_journal_entries(_journal_filter,list,detail,false)

func _journal_detail(row: Dictionary, detail: VBoxContainer) -> void:
	for child in detail.get_children().slice(1):
		detail.remove_child(child)
		child.queue_free()
	if row.is_empty():
		detail.add_child(label("暂无符合条件的条目",15,MUTED))
		return
	detail.add_child(label(str(row.get("label","")),20))
	if row.has("category"):
		detail.add_child(label(str(row["category"]),14,ACCENT))
	for line in row.get("body",[]):
		detail.add_child(label(str(line),15,MUTED))
	if row.has("target") and row.has("track_id"):
		detail.add_child(button("取消追踪" if tracked.get("track_id") == row["track_id"] else "追踪地点",
			_track.bind(row,detail,false)))
		detail.add_child(button("在世界地图查看",_track.bind(row,detail,true)))

func _track(row: Dictionary, detail: VBoxContainer, open_map: bool) -> void:
	tracked = {} if not open_map and tracked.get("track_id") == row["track_id"] else row
	selected_target = open_map
	if not _session_key.is_empty():
		var saved := ConfigFile.new()
		saved.load("user://waypoints.cfg")
		saved.set_value("waypoints",_session_key,tracked)
		saved.save("user://waypoints.cfg")
	if open_map:
		_send("/travel/map")
	else:
		_journal_detail(row,detail)

func _render_travel(active: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	_body.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	_atlas = Atlas.new()
	_atlas.clip_contents = true
	_atlas.target_selected.connect(_select_destination)
	left.add_child(_atlas)
	var controls := HBoxContainer.new()
	left.add_child(controls)
	controls.add_child(button("回到当前位置",_atlas.center_player))
	controls.add_child(button("−",_atlas.zoom.bind(1.3)))
	controls.add_child(button("+",_atlas.zoom.bind(1.0/1.3)))
	var legend := label("蓝点 · 当前位置　金色 · 追踪地点",13,MUTED)
	legend.autowrap_mode = TextServer.AUTOWRAP_OFF
	legend.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_child(legend)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 220
	row.add_child(right)
	right.add_child(label("当前位置",17))
	_travel_status = label("",14,MUTED)
	right.add_child(_travel_status)
	right.add_child(label("日志追踪地点",17))
	_travel_target = button(str(tracked.get("label","暂无追踪地点")),_select_destination,tracked.is_empty())
	right.add_child(_travel_target)
	_travel_arrival = label("",14,ACCENT)
	right.add_child(_travel_arrival)
	if tracked.is_empty() and not active:
		right.add_child(button("打开日志 · J",_send.bind("/journal")))
	if active:
		var pad := GridContainer.new()
		pad.columns = 3
		right.add_child(pad)
		for item in [["↖","NW"],["↑","N"],["↗","NE"],["←","W"],["·",""],["→","E"],["↙","SW"],["↓","S"],["↘","SE"]]:
			var node := button(item[0],_send.bind("/travel/move/"+item[1]),item[1].is_empty())
			node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pad.add_child(node)
		right.add_child(label("WASD 或方向键移动",13,MUTED))
	_travel_start = button("结束旅行 · Enter" if active else "开始快速旅行",_send.bind("/travel/end" if active else "/travel/start"))
	right.add_child(_travel_start)
	if selected_target:
		_atlas.center_target()
	_refresh_travel()

func _select_destination() -> void:
	if not tracked.is_empty() and is_instance_valid(_atlas):
		selected_target = true
		_atlas.center_target()
		_refresh_travel()

func _refresh_travel() -> void:
	if not is_instance_valid(_atlas):
		return
	var x := float(nav.get("x",0))
	var y := float(nav.get("y",0))
	_travel_status.text = "世界格 %d, %d" % [floori(x),floori(y)]
	var target: Array = tracked.get("target",[])
	var tip := ""
	if target.size() == 2:
		if floori(x) == int(target[0]) and floori(y) == int(target[1]):
			tip = "已进入目标所在世界格"
		else:
			tip = "相距约 %.1f 世界格" % Vector2(x,y).distance_to(Vector2(target[0]+.5,target[1]+.5))
	if current.has("travel_note"):
		tip += "\n"+str(current["travel_note"])
	_travel_arrival.text = tip.strip_edges()
	_travel_start.disabled = _waiting or (current.get("kind") == "travel_plan" and (not selected_target or target.is_empty()))
	_atlas.update_atlas(current.get("atlas",{}),nav,target,selected_target)
