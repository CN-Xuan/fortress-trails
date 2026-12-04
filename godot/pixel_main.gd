extends Node

const Bridge = preload("res://bridge.gd")
const Menus = preload("res://menus.gd")
const SystemMenu = preload("res://pixel_system_menu.gd")
const ContextMenu = preload("res://pixel_context_menu.gd")
const Icons = preload("res://item_icons.gd")
const Map = preload("res://pixel_map.gd")
const Preview = preload("res://pixel_preview.gd")
const Aim = preload("res://pixel_aim.gd")
const INK := Color("#eee3ce")
const MUTED := Color("#b3a691")
const GOLD := Color("#e3bd7a")
const INVALID := Vector2i(-1,-1)
const NO_STEP := Vector3i(-1,-1,-1)
const STEPS := {"0,-1":"N","1,0":"E","0,1":"S","-1,0":"W","1,-1":"NE","1,1":"SE","-1,1":"SW","-1,-1":"NW"}
const AIM_KEYS := {KEY_UP:Vector2i.UP,KEY_DOWN:Vector2i.DOWN,KEY_LEFT:Vector2i.LEFT,KEY_RIGHT:Vector2i.RIGHT}
const SHORTCUTS := {KEY_I:"/inventory",KEY_X:"actions",KEY_P:"profile",KEY_C:"/survival",KEY_J:"/journal",KEY_M:"/travel/map"}
const NATIVE_SYSTEMS := ["/survival","/journal","/travel/map","/action/craft","/action/rest","/action/ability",
	"/action/companions","/action/reports","/action/game_menu"]
const DISPLAY_FILE := "user://display-25d.cfg"
const NAME_WIDTH := 156.0
const NAME_LIMIT := 14
const CONNECTION_TEXT := {
	"waiting_bridge": ["等待本地联动", "使用「启动冒险2.5D.cmd」启动客户端。联动可用后会自动连接。"],
	"waiting_script": ["等待游戏联动", "在原版进入冒险存档。如果仍停留在这里，在 DFHack 控制台运行 adventure-3d。"],
	"stale": ["联动暂时中断", "请检查原版窗口。存档恢复联动后，这里会自动继续。"],
	"awaiting_save": ["等待冒险存档", "在原版窗口选择或载入冒险存档。进入地图后会自动继续联动。"],
	"native_screen": ["等待原版冒险画面", "请在原版窗口载入冒险存档，或完成当前原版菜单操作。"],
}
const FEEDBACK := {
	"picked_up":"已拾取物品","approach_item":"靠近一点即可拾取","approach_unit":"靠近一点即可交谈",
	"approach_object":"靠近一点即可互动","pickup_blocked":"有障碍挡住了物品",
	"target_gone":"目标已经离开","action_unavailable":"原版当前没有打开这个操作",
	"combat_too_far":"靠近目标后再攻击","target_unavailable":"原版当前无法使用这个选点",
	"tile_context_unavailable":"原版当前无法打开这个位置的操作",
	"ranged_no_weapon":"请先手持弓或弩","ranged_no_ammo":"没有匹配的弹药",
	"ranged_reload_shared_hand":"需要腾出手装填","ranged_reload_unavailable":"原版当前无法装填",
	"ranged_not_loaded":"请先按 R 装填","ranged_target_gone":"目标已移动或不可见",
	"ranged_target_unavailable":"原版当前无法射击这个目标","ranged_unavailable":"原版当前无法射向此处",
	"ranged_part_unavailable":"原版当前无法瞄准这个部位","ranged_normal_fired":"原版执行了普通射击"
}

var bridge := Bridge.new()
var menus := Menus.new()
var _system := SystemMenu.new()
var _context := ContextMenu.new()
var _context_icons := Icons.new()
var _context_target := {}
var map := Map.new()
var _frame := SubViewport.new()
var _picture := TextureRect.new()
var _state := {}
var _preview := false
var _preview_revision := 0
var _fixture := ""
var _view := Control.new()
var _zone: Label
var _hero: Label
var _connection_card: VBoxContainer
var _connection_title: Label
var _connection_detail: Label
var _original_window: Button
var _return_to_live: Button
var _portrait: TextureRect
var _portrait_key := -1
var _condition: HBoxContainer
var _need_labels := {}
var _burden_chip: PanelContainer
var _burden_text: Label
var _weather: Label
var _weather_detail: Label
var _tracking_detail: Label
var _ranged_panel: VBoxContainer
var _ranged_title: Label
var _ranged_status: Label
var _ranged_progress: ProgressBar
var _ranged := {}
var _aim := false
var _aim_cell := INVALID
var _aim_with_keys := false
var _tracking := false
var _probe_key := ""
var _probe_since := 0
var _probe_sent := ""
var _cancel_reload := false
var _reload_request_ack := -1
var _reload_queued := false
var _world_info: VBoxContainer
var _waypoint: Label
var _blood: ProgressBar
var _blood_caption: Label
var _wounds: Label
var _report: Label
var _route_notice: Label
var _target: Label
var _target_width := 0.0
var _speech: PanelContainer
var _speech_key := ""
var _speech_session := ""
var _speech_until := 0
var _notice: Label
var _names := Control.new()
var _name_pool: Array[Label] = []
var _toast_until := 0
var _last_result := ""
var _next_move := 0
var _step_pending := NO_STEP
var _step_origin := NO_STEP
var _step_until := 0
var _step_retries := 0
var _opening_door := false
var _approach := []
var _approach_route := ""
var _approach_waiting := false
var _hover := []
var _zoom := 2
var _show_names := false
var _system_context := ""

func _ready() -> void:
	get_window().title = "矮人要塞 · 冒险 2.5D"
	for arg in OS.get_cmdline_user_args():
		if arg == "--preview":
			_preview = true
		elif arg.begins_with("--bridge-port=") and arg.get_slice("=",1).is_valid_int():
			bridge.origin = "http://127.0.0.1:" + arg.get_slice("=",1)
		elif arg.begins_with("--snapshot="):
			_fixture = arg.trim_prefix("--snapshot=")
	_frame.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_frame.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(_frame)
	_frame.add_child(map)
	_picture.texture = _frame.get_texture()
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var tone := Shader.new()
	tone.code = """
shader_type canvas_item;
void fragment() {
	vec2 edge = (UV - vec2(0.5)) * vec2(1.0, 0.83);
	float shade = 1.0 - smoothstep(0.16, 0.66, length(edge)) * 0.10;
	COLOR = texture(TEXTURE, UV) * vec4(vec3(shade), 1.0);
}
"""
	var presentation := ShaderMaterial.new()
	presentation.shader = tone
	_picture.material = presentation
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	var settings := ConfigFile.new()
	if settings.load(DISPLAY_FILE) == OK:
		_zoom = clampi(int(settings.get_value("display","zoom",2)),1,3)
		_show_names = bool(settings.get_value("display","names",false))
	get_viewport().size_changed.connect(_fit_map)
	_fit_map()
	_build_hud()
	add_child(menus)
	menus.layer = 3
	add_child(bridge)
	bridge.snapshot_received.connect(_update)
	bridge.disconnected.connect(_offline)
	bridge.connection_changed.connect(_show_connection)
	bridge.rejected.connect(_rejected_input)
	bridge.deferred_input.connect(_retry_route)
	menus.action_requested.connect(_send)
	menus.pile_selected.connect(_select_pile_entry)
	bridge.set_process(not _preview and _fixture.is_empty())
	_sync_system()
	if _preview:
		_update(Preview.snapshot())
	elif not _fixture.is_empty():
		var snapshot: Variant = JSON.parse_string(FileAccess.get_file_as_string(_fixture))
		if snapshot is Dictionary:
			_update(snapshot)
	else:
		_picture.hide()
		_show_connection(bridge.connection_status)

func _fit_map() -> void:
	var size := get_viewport().get_visible_rect().size
	_frame.size = Vector2i(size / float(_zoom)).max(Vector2i(2,2))
	_picture.size = Vector2(_frame.size) * _zoom
	_picture.position = ((size-_picture.size)*.5).floor()

func _panel(parent: Control, preset: int, offset: Vector2) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := Menus.box_style(Color("#222823f2"),Color("#827154"),6,10)
	style.shadow_size = 7
	style.shadow_color = Color("#10120b75")
	panel.add_theme_stylebox_override("panel",style)
	parent.add_child(panel)
	panel.set_anchors_and_offsets_preset(preset,Control.PRESET_MODE_MINSIZE)
	if preset in [Control.PRESET_TOP_RIGHT,Control.PRESET_BOTTOM_RIGHT]:
		panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	if preset in [Control.PRESET_BOTTOM_LEFT,Control.PRESET_BOTTOM_RIGHT]:
		panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.position += offset
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation",5)
	panel.add_child(content)
	return content

func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	canvas.layer = 2
	add_child(canvas)
	canvas.add_child(_view)
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.theme = Menus.chinese_theme()
	var left := _panel(_view,Control.PRESET_TOP_LEFT,Vector2(16,16))
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",10)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(header)
	var portrait_frame := PanelContainer.new()
	portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_frame.add_theme_stylebox_override("panel",Menus.box_style(Color("#161e1a"),Color("#716047"),5,4))
	header.add_child(portrait_frame)
	_portrait = TextureRect.new()
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.custom_minimum_size = Vector2(47,47)
	portrait_frame.add_child(_portrait)
	var hero_data := VBoxContainer.new()
	hero_data.add_theme_constant_override("separation",3)
	hero_data.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hero_data.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(hero_data)
	_hero = Menus.label("矮人要塞 · 冒险",18,INK,false)
	_hero.custom_minimum_size.x = 193
	_hero.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hero_data.add_child(_hero)
	_zone = Menus.label("",13,GOLD,false)
	hero_data.add_child(_zone)
	_return_to_live = Menus.button("返回联动 · F2",_leave_preview)
	hero_data.add_child(_return_to_live)
	_return_to_live.hide()
	var blood_row := HBoxContainer.new()
	blood_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blood_row.add_theme_constant_override("separation",7)
	hero_data.add_child(blood_row)
	_blood_caption = Menus.label("",11,MUTED,false)
	blood_row.add_child(_blood_caption)
	_blood = ProgressBar.new()
	_blood.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blood.max_value = 100
	_blood.show_percentage = false
	_blood.custom_minimum_size = Vector2(44,6)
	_blood.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_blood.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_blood.add_theme_stylebox_override("background",Menus.box_style(Color("#332d2b"),Color.TRANSPARENT,2,0))
	_blood.add_theme_stylebox_override("fill",Menus.box_style(Color("#bc776d"),Color.TRANSPARENT,2,0))
	blood_row.add_child(_blood)
	blood_row.hide()
	_condition = HBoxContainer.new()
	_condition.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_condition.add_theme_constant_override("separation",5)
	left.add_child(_condition)
	_condition.hide()
	for entry in [["hunger","饥饿"],["thirst","口渴"],["fatigue","疲劳"]]:
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_theme_stylebox_override("panel",Menus.box_style(Color("#293229"),Color("#4e5a4a"),4,4))
		_condition.add_child(chip)
		var value := Menus.label(entry[1],12,Menus.SUCCESS,false)
		chip.add_child(value)
		_need_labels[entry[0]] = [chip,value,entry[1]]
	_burden_chip = PanelContainer.new()
	_burden_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_burden_chip.add_theme_stylebox_override("panel",Menus.box_style(Color("#362721"),Color("#765344"),4,4))
	_condition.add_child(_burden_chip)
	_burden_text = Menus.label("",12,Menus.DANGER,false)
	_burden_chip.add_child(_burden_text)
	_burden_chip.hide()
	_wounds = Menus.label("",12,Menus.DANGER,false)
	_condition.add_child(_wounds)
	_wounds.hide()
	_world_info = _panel(_view,Control.PRESET_TOP_RIGHT,Vector2(-18,16))
	_weather = Menus.label("",15,INK,false)
	_world_info.add_child(_weather)
	_weather_detail = Menus.label("",12,MUTED,false)
	_world_info.add_child(_weather_detail)
	_tracking_detail = Menus.label("",12,Menus.SUCCESS,false)
	_world_info.add_child(_tracking_detail)
	_tracking_detail.hide()
	_waypoint = Menus.label("",13,GOLD,false)
	_waypoint.custom_minimum_size.x = 174
	_waypoint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_world_info.add_child(_waypoint)
	_world_info.get_parent().hide()
	var chronicle := _panel(_view,Control.PRESET_BOTTOM_LEFT,Vector2(16,-18))
	_report = Menus.label("",13,INK)
	_report.custom_minimum_size.x = 300
	_report.max_lines_visible = 3
	chronicle.add_child(_report)
	chronicle.get_parent().hide()
	_route_notice = Menus.label("",13,GOLD,false)
	_route_notice.add_theme_stylebox_override("normal",Menus.box_style(Color("#242a23ee"),Color("#6c604e"),5,5))
	_view.add_child(_route_notice)
	_route_notice.hide()
	_target = Menus.label("",15,INK,false)
	var target_style := Menus.box_style(Color("#20241ef5"),Color("#847158"),5,8)
	target_style.content_margin_left = 14
	target_style.content_margin_right = 14
	target_style.content_margin_top = 5
	target_style.content_margin_bottom = 5
	_target.add_theme_stylebox_override("normal",target_style)
	_target.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_view.add_child(_target)
	_target.hide()
	_notice = Menus.label("",15,GOLD,false)
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.add_theme_stylebox_override("normal",Menus.box_style(Color("#272522f0"),Color("#74634a"),4,6))
	_view.add_child(_notice)
	_notice.hide()
	_view.add_child(_names)
	_names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ranged_panel = _panel(_view,Control.PRESET_BOTTOM_RIGHT,Vector2(-18,-77))
	_ranged_title = Menus.label("",15,INK,false)
	_ranged_status = Menus.label("",13,Menus.SUCCESS,false)
	_ranged_panel.add_child(_ranged_title)
	_ranged_panel.add_child(_ranged_status)
	_ranged_progress = ProgressBar.new()
	_ranged_progress.max_value = 1.0
	_ranged_progress.step = .01
	_ranged_progress.show_percentage = false
	_ranged_progress.custom_minimum_size.y = 5
	_ranged_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ranged_progress.add_theme_stylebox_override("fill",Menus.box_style(Menus.SUCCESS,Color.TRANSPARENT,3,0))
	_ranged_panel.add_child(_ranged_progress)
	_ranged_panel.get_parent().hide()
	_connection_card = _panel(_view,Control.PRESET_CENTER,Vector2.ZERO)
	var connection_panel := _connection_card.get_parent() as PanelContainer
	connection_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	connection_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_connection_card.custom_minimum_size.x = 336
	_connection_card.add_theme_constant_override("separation",11)
	_connection_title = Menus.label("",21,INK,false)
	_connection_card.add_child(_connection_title)
	_connection_detail = Menus.label("",15,MUTED)
	_connection_card.add_child(_connection_detail)
	var connection_actions := HBoxContainer.new()
	connection_actions.add_theme_constant_override("separation",8)
	_connection_card.add_child(connection_actions)
	_original_window = Menus.button("打开原版",_open_original_game)
	connection_actions.add_child(_original_window)
	connection_actions.add_child(Menus.button("离线试玩 · F2",_enter_preview))
	connection_panel.hide()
	_view.add_child(_system)
	_system.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_system.opened.connect(func(): _cancel_route(); _clear_hover())
	_system.requested.connect(_choose_system)
	_system.fullscreen_requested.connect(_toggle_fullscreen)
	_system.names_requested.connect(_toggle_names)
	_system.zoom_requested.connect(_set_zoom.bind(true))
	_view.add_child(_context)
	_context.requested.connect(_choose_context)
	_context.visibility_changed.connect(_context_visibility)
	_sync_display()
	_update_portrait([])

func _update_portrait(player: Array) -> void:
	if player.size() > 5:
		var name := str(player[5])
		var profession := name.rfind(", ")
		_hero.text = name.substr(0,profession) if profession>0 else name
		_hero.tooltip_text = name
	var data: Dictionary = player[7] if player.size()>7 else {}
	var key := hash([player[1] if player.size()>1 else 0,data,map._palette])
	if key == _portrait_key:
		return
	_portrait_key = key
	var portrait := AtlasTexture.new()
	portrait.atlas = map.character_texture(player,true,0,0,true)
	portrait.region = Rect2(4,1,22,24)
	_portrait.texture = portrait

func _update(snapshot: Dictionary) -> void:
	if _preview and snapshot.get("session") != "pixel-preview":
		return
	_return_to_live.visible = _preview
	if snapshot.get("session")!=_state.get("session"):
		_context.close()
		_system.close()
		_cancel_route()
		_clear_hover()
		_picture.hide()
		_hero.text = "矮人要塞 · 冒险"
		_portrait.texture = null
		_portrait_key = -1
		_condition.hide()
		_blood.get_parent().hide()
		_weather.text = ""
		_weather_detail.text = ""
		_ranged = {}
		_aim = false
		_aim_cell = INVALID
		_aim_with_keys = false
		_cancel_reload = false
		_probe_key = ""
		_probe_sent = ""
		_reload_request_ack = -1
		_reload_queued = false
	if _reload_request_ack>=0 and int(snapshot.get("ack",-1))>_reload_request_ack:
		_reload_request_ack = -1
	_state = snapshot
	_read_speech(snapshot)
	menus.update(snapshot)
	map.update_state(snapshot)
	if _context.visible and (not _scene_ready() or not _context_valid()):
		_context.close()
	map.targeting = menus.current.get("kind") == "world_target"
	if map.targeting:
		map.set_view_level(map.player_level)
	if not menus.current.is_empty():
		_cancel_route()
		if menus.current.get("kind")!="combat_report":
			_reload_queued = false
	if snapshot.has("ranged") or snapshot.has("pos"):
		var ranged: Dictionary = snapshot.get("ranged",{})
		if _ranged.get("id")!=ranged.get("id"):
			_reload_queued = false
		_ranged = ranged
		_aim = _aim and not _ranged.is_empty()
	if snapshot.has("pos"):
		_picture.show()
		_update_layer_status()
		_update_portrait(snapshot.get("player",[]))
	elif not menus.current.is_empty():
		_zone.text = "已联动  ·  原版交互"
	elif not snapshot.get("world_action_busy",false) and not snapshot.get("inventory_busy",false):
		_picture.hide()
		_show_connection(str(snapshot.get("adventure_status","native_screen")))
	var record := str([snapshot.get("session"),snapshot.get("ack"),snapshot.get("result")])
	if record != _last_result:
		_last_result = record
		var feedback := str(FEEDBACK.get(snapshot.get("result"),""))
		if not feedback.is_empty():
			_flash(feedback)
	var env: Dictionary = snapshot.get("environment",{})
	if env.has("year") and env.has("month") and env.has("day"):
		_weather.text = "%d 年 %d 月 %d 日" % [int(env.year),int(env.month),int(env.day)]
		var weather: String = {"None":"无降水","Rain":"下雨","Snow":"下雪"}.get(env.get("weather",""),"")
		var shelter := "露天" if env.get("outside",false) else "遮蔽处"
		var details: Array[String] = [shelter]
		if not weather.is_empty():
			details.append(weather)
		var temperature: Variant = env.get("celsius")
		if temperature is float or temperature is int:
			details.append("%.1f °C" % float(temperature))
		_weather_detail.text = "  ·  ".join(details)
	var needs: Dictionary = snapshot.get("needs",{})
	var burden: Dictionary = snapshot.get("burden",{})
	var burden_level := int(burden.get("level",0))
	_burden_chip.visible = burden_level > 0
	if burden_level > 0:
		_burden_text.text = Menus.burden_name(burden_level) + " · 减速"
		_burden_text.add_theme_color_override("font_color",Menus.burden_color(burden_level))
	if snapshot.has("pos") or snapshot.has("needs"):
		_condition.visible = not needs.is_empty() or burden_level > 0
		for need in _need_labels:
			var nodes: Array = _need_labels[need]
			nodes[0].visible = needs.has(need)
			if needs.has(need):
				var severity := int(needs[need])
				nodes[1].text = "%s %s" % [nodes[2],Menus.need_description(severity)]
				nodes[1].add_theme_color_override("font_color",Menus.DANGER if severity>=2 else (GOLD if severity==1 else Menus.SUCCESS))
		_blood.get_parent().visible = needs.has("blood")
		if needs.has("blood"):
			_blood.value = int(needs.blood)
			_blood_caption.text = "血量 %d%%" % int(needs.blood)
		_wounds.visible = int(needs.get("wounds",0))>0
		_wounds.text = "有伤势"
	_update_report(snapshot.get("combat_log",[]))
	_update_modes()
	_sync_system()

func _offline() -> void:
	_context.close()
	_cancel_route()
	_picture.hide()
	_hero.text = "矮人要塞 · 冒险"
	_portrait.texture = null
	_portrait_key = -1
	_state = {}
	_ranged = {}
	_aim = false
	_cancel_reload = false
	_reload_request_ack = -1
	_reload_queued = false
	map.update_state({})
	_update_modes()
	menus.update({})
	_weather.text = ""
	_weather_detail.text = ""
	_condition.hide()
	_blood.get_parent().hide()
	_read_speech({})
	_update_report([])
	_sync_system()

func _show_connection(status: String) -> void:
	if not CONNECTION_TEXT.has(status) or _preview:
		return
	var copy: Array = CONNECTION_TEXT[status]
	_connection_title.text = copy[0]
	_connection_detail.text = copy[1]
	_original_window.text = "最小化 2.5D 窗口" if bridge.online else "打开原版"
	_zone.text = copy[0]
	_zone.tooltip_text = ""

func _open_original_game() -> void:
	if bridge.online:
		get_window().mode = Window.MODE_MINIMIZED
		return
	if OS.shell_open("steam://rungameid/975370") != OK:
		_flash("请从 Steam 打开矮人要塞")

func _flash(message: String) -> void:
	_notice.text = message
	_notice.show()
	_toast_until = Time.get_ticks_msec()+1650
	_notice.reset_size()
	_notice.position = Vector2((get_viewport().get_visible_rect().size.x-_notice.size.x)*.5,25).floor()

func _ready_to_act() -> bool:
	return _scene_ready() and not _system.is_open()

func _scene_ready() -> bool:
	return _state.get("ready",false) and not _state.get("world_action_busy",false) and menus.current.is_empty()

func _sync_system() -> void:
	var showing := menus.current.is_empty()
	var ready := _scene_ready() and not bridge.waiting
	var profile := _state.has("profile")
	var view_state := "preview" if _preview else ("live" if ready else ("busy" if bridge.online else "waiting"))
	var context := "%s/%s/%s/%s/%s" % [showing,ready,view_state,profile,_ranged.has("id")]
	if _system_context == context:
		return
	_system_context = context
	var available := {}
	if ready:
		available["/inventory"] = true
		available["actions"] = true
		available["tracking"] = true
		if _ranged.has("id"):
			available["aim"] = true
		if profile:
			available["profile"] = true
		if not _preview:
			for route in NATIVE_SYSTEMS:
				available[route] = true
	_system.configure(showing,view_state,available)

func _choose_system(route: String) -> void:
	if route == "preview":
		_enter_preview()
	elif route=="tracking" or route=="aim":
		_system.close()
		if route=="tracking":
			_toggle_tracking()
		else:
			_toggle_aim()
	else:
		_shortcut(route)

func _enter_preview() -> void:
	if _preview or (bridge.online and (_state.has("pos") or not menus.current.is_empty())) or not _fixture.is_empty():
		return
	_system.close()
	_preview = true
	bridge.set_process(false)
	_update(Preview.snapshot())

func _leave_preview() -> void:
	_preview = false
	_system.close()
	_return_to_live.hide()
	_offline()
	_show_connection(str(bridge.state.get("adventure_status","native_screen")) if bridge.online else bridge.connection_status)
	bridge.set_process(true)

func _sync_display() -> void:
	_system.display_state(_zoom,_show_names,get_window().mode==Window.MODE_FULLSCREEN)

func _toggle_fullscreen() -> void:
	get_window().mode = Window.MODE_WINDOWED if get_window().mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	_sync_display()

func _set_zoom(value: int, persist := false) -> void:
	_zoom = clampi(value,1,3)
	_fit_map()
	_sync_display()
	if persist:
		_save_display()

func _toggle_names() -> void:
	_show_names = not _show_names
	_sync_display()
	_save_display()

func _toggle_tracking() -> void:
	_tracking = not _tracking
	_update_modes()
	_flash("追踪感知已开启" if _tracking else "追踪感知已关闭")

func _update_modes() -> void:
	map.aiming = _aim and not map.targeting and map.level==map.player_level
	map.tracking = _tracking
	var env: Dictionary = _state.get("environment",{})
	_tracking_detail.visible = _tracking and _state.has("pos")
	var odor := str(env.get("odor",""))
	_tracking_detail.text = "%d 处痕迹  ·  %s" % [map.track_count(),"气味 "+odor if not odor.is_empty() else "无明显气味"]
	_ranged_title.text = str(_ranged.get("name",""))
	_ranged_status.text = "%s  ·  备用 %d  ·  方向键选格  ·  回车确认" % [_reload_label(),int(_ranged.get("reserve",0))]
	_ranged_progress.visible = _ranged.has("reload_progress")
	_ranged_progress.value = float(_ranged.get("reload_progress",0.0))

func _reload_label() -> String:
	if _reload_queued:
		return "装填已排队"
	if _reload_request_ack>=0:
		return "正在请求装填"
	if _ranged.get("auto_reload",false):
		return "装填中" if _ranged.get("loading",false) else "准备装填"
	if _ranged.get("shooting",false):
		return "射击结算中"
	if _ranged.get("loaded",false) and not _ranged.get("shooting",false):
		return "已装填"
	if _ranged.get("loading",false):
		return "R 继续装填"
	return "R 装填"

func _toggle_aim() -> void:
	if not _aim and _ranged.is_empty():
		_flash("请先手持弓或弩")
		return
	_aim = not _aim
	if _aim and map.set_view_level(map.player_level):
		_update_layer_status()
	_cancel_route()
	_aim_cell = INVALID
	_aim_with_keys = false
	map.reset_aim_camera()
	_probe_key = ""
	_probe_sent = ""
	_cancel_reload = not _aim
	if not _aim:
		_reload_queued = false
	_update_modes()
	if map.aiming:
		_update_hover(get_viewport().get_mouse_position())
	else:
		_clear_hover()

func _update_layer_status() -> void:
	var connected := "离线试玩" if _preview else "已联动"
	var layer := "第 %d 层" if map.level==map.player_level else "观察第 %d 层"
	_zone.text = "%s  ·  %s" % [connected,layer % map.level]
	_zone.tooltip_text = "角色在第 %d 层 · Ctrl + 滚轮切换显示层" % map.player_level

func _scroll_layer(delta: int) -> void:
	if map.set_view_level(map.level+delta):
		_cancel_route()
		_clear_hover()
		_aim_cell = INVALID
		_update_modes()
		_update_layer_status()

func _move_aim(delta: Vector2i) -> void:
	if not map.aiming:
		return
	_aim_with_keys = true
	var origin := map.cell if _aim_cell==INVALID else _aim_cell
	var reach := Vector2i(15,15)
	_aim_cell = (origin+delta).clamp((map.cell-reach).max(Vector2i.ZERO),map.cell+reach)
	_update_hover(get_viewport().get_mouse_position())

func _confirm_aim() -> void:
	if not map.aiming or bridge.waiting or _aim_cell==INVALID:
		return
	if not map.targetable(_aim_cell) or _aim_cell==map.cell:
		_flash("请选择可见的目标格")
		return
	var target := map.unit_at(_aim_cell)
	if not target.is_empty():
		var anchor := map.screen_point(_aim_cell)*_zoom+_picture.position
		_show_aim_choices(anchor,_aim_cell,target)
	else:
		_shoot_at(_aim_cell,[])

func _default_aim_cell() -> Vector2i:
	var facing: Vector2i = map.cell+Map.Stride.FACINGS[map._adventurer.facing]
	if map.targetable(facing):
		return facing
	for offset: Vector2i in Map.STEPS:
		if map.targetable(map.cell+offset):
			return map.cell+offset
	return map.cell

func _reload_aim() -> void:
	if _ranged.is_empty():
		_flash("请先手持弓或弩")
		return
	if not _aim:
		_toggle_aim()
	if _reload_request_ack>=0 or _ranged.get("auto_reload",false):
		return
	if bridge.waiting or not _scene_ready():
		_reload_queued = true
		_update_modes()
		return
	if _ranged.get("loaded",false) and not _ranged.get("shooting",false):
		_flash("已装填")
	elif not _ranged.get("loading",false) and not _ranged.get("shooting",false) and int(_ranged.get("reserve",0))==0:
		_flash("没有匹配的弹药")
	else:
		_cancel_route()
		var current_ack := int(_state.get("ack",0))
		if _send("/ranged/reload"):
			_reload_request_ack = current_ack
			_update_modes()

func _aim_caption(row: Array, tile: Vector2i) -> String:
	if tile==map.cell:
		return "角色所在格  ·  方向键选择目标"
	if not map.targetable(tile):
		return "未显露的地格"
	if not _ranged.get("loaded",false) or _ranged.get("shooting",false):
		return _reload_label()
	if row.is_empty() or row[0]!="unit":
		return "地格瞄准  ·  回车 / 左键射击"
	var info := Aim.preview(_state,row)
	var options := Aim.choices(info,row)
	if info.is_empty():
		return "%s  ·  读取原版射击选项" % row[5]
	if options.is_empty():
		return "%s  ·  暂无可用射击选项" % row[5]
	var action := "回车 / 右键选择射击方式"
	return "%s  ·  %s" % [row[5],action]

func _probe_aim(row: Array, immediate := false) -> void:
	if not _aim or not _ranged.get("loaded",false) or _ranged.get("shooting",false) \
		or _ranged.get("auto_reload",false) or _reload_queued or row.is_empty() or row[0]!="unit" or bridge.waiting:
		_probe_key = ""
		return
	var route := Aim.target(_point(row),map.level,row)
	var signature := "%s:%s:%s" % [_state.get("turn",-1),_ranged.get("id",-1),route]
	var now := Time.get_ticks_msec()
	if _probe_key!=signature:
		_probe_since = now
		_probe_key = signature
	if Aim.preview(_state,row).is_empty() and (immediate or (_probe_sent!=signature and now-_probe_since>=320)):
		if _send("/ranged/inspect/"+route):
			_probe_sent = signature

func _show_aim_choices(position: Vector2, tile: Vector2i, row: Array) -> void:
	if not _ranged.get("loaded",false):
		_flash("请先按 R 装填")
		return
	var info := Aim.preview(_state,row)
	if info.is_empty():
		_probe_aim(row,true)
		_flash("正在读取射击选项，稍后再次确认")
		return
	var options := Aim.choices(info,row)
	if options.is_empty():
		_flash("原版当前无法射击这个目标")
		return
	_cancel_route()
	_clear_hover()
	map.cursor = tile
	map.hovering = row
	_context_target = {"cell":tile,"origin":map.cell,"row":row,"level":map.level,"session":_state.get("session"),"pile":false}
	_context.present(position,str(row[5]),"↑↓ 选择射击方式或部位  ·  回车确认",null,options)

func _shoot_at(tile: Vector2i, row: Array, part := -1, ground := false) -> void:
	if not map.aiming or bridge.waiting or not map.targetable(tile) or tile==map.cell:
		return
	if _ranged.get("shooting",false):
		_flash("射击结算中")
		return
	if not _ranged.get("loaded",false):
		_flash("请先按 R 装填")
		return
	var route := Aim.target(tile,map.level)
	if not row.is_empty() and row[0]=="unit":
		var info := Aim.preview(_state,row)
		if info.is_empty():
			_probe_aim(row,true)
			_flash("正在读取原版射击选项")
			return
		if part>=0 and info.get("parts",{}).has(str(part)):
			route = Aim.target(tile,map.level,row)+"/%d" % part
		elif not ground and part<0 and info.get("fallback")=="normal":
			route = Aim.target(tile,map.level,row)
		elif not ground or info.get("fallback")!="tile":
			_flash("回车或右键选择原版可用的射击方式")
			return
	_send("/ranged/fire/"+route)

func _save_display() -> void:
	var settings := ConfigFile.new()
	settings.load(DISPLAY_FILE)
	settings.set_value("display","zoom",_zoom)
	settings.set_value("display","names",_show_names)
	settings.save(DISPLAY_FILE)

func _shortcut(route: String) -> void:
	if route.begins_with("/") and bridge.waiting:
		_flash("正在等原版完成上一步")
		return
	_system.close()
	if not _ready_to_act():
		return
	_cancel_route()
	if route.begins_with("/"):
		_send(route)
	else:
		if menus.open_local_panel(route):
			_sync_system()

func _send(route: String) -> bool:
	if _preview:
		if route.begins_with("/move/"):
			var direction := str(route.get_slice("/",2))
			for offset in Map.STEPS:
				if direction == _move_key(offset) and map.walkable(map.cell+offset):
					var destination: Vector2i = map.cell+offset
					var state := _state.duplicate()
					state["pos"] = [destination.x,destination.y,map.level]
					_update(state)
					return true
			return false
		if route == "/inventory" or route == "/interact/fixture/603":
			_preview_revision += 1
			var state := _state.duplicate()
			state["menu"] = Preview.item_panel(route != "/inventory",_preview_revision)
			state["ready"] = false
			_update(state)
			return true
		if route.begins_with("/menu/") and route.get_slice("/",3) == "0":
			var state := _state.duplicate()
			state.erase("menu")
			state["ready"] = true
			_update(state)
			return true
		_flash("连接原版存档后可执行这项操作")
		return false
	if _fixture.is_empty():
		return bridge.send(route)
	return false

func _move_key(motion: Vector2i) -> String:
	return STEPS.get("%d,%d" % [motion.x,motion.y],"")

func _pointer_local(screen: Vector2) -> Vector2:
	return (screen-_picture.position)/float(_zoom)

func _process(_delta: float) -> void:
	_sync_system()
	_connection_card.get_parent().visible = not _preview and _fixture.is_empty() and not _system.is_open() and (
		not bridge.online or (not _state.has("pos") and menus.current.is_empty()
			and not _state.get("world_action_busy",false) and not _state.get("inventory_busy",false)))
	if _notice.visible and Time.get_ticks_msec() >= _toast_until:
		_notice.hide()
	_layout_speech()
	var active := _ready_to_act() or map.targeting
	_ranged_panel.get_parent().visible = map.aiming and menus.current.is_empty() and not _system.is_open()
	if _cancel_reload and not bridge.waiting and _scene_ready():
		_cancel_reload = false
		if _ranged.get("auto_reload",false):
			_send("/ranged/cancel")
	if _reload_queued and _ready_to_act() and not bridge.waiting:
		_reload_queued = false
		_reload_aim()
		_update_modes()
	if _context.visible:
		_names.hide()
	elif active and get_window().has_focus():
		var pointer := get_viewport().get_mouse_position()
		_update_hover(pointer)
		if _ready_to_act():
			if map.aiming:
				_probe_aim(_hover)
			else:
				_drive()
	else:
		_clear_hover()
	if not _context.visible:
		_draw_names(active and get_window().has_focus() and (_show_names or Input.is_physical_key_pressed(KEY_ALT)))
	_update_waypoint()
	_update_route_notice()

func _update_waypoint() -> void:
	var target: Array = menus.tracked.get("target",[])
	_waypoint.visible = target.size()==2 and menus.nav.has("x") and not _state.is_empty()
	if _waypoint.visible:
		var here := Vector2(float(menus.nav.x),float(menus.nav.y))
		var goal := Vector2(float(target[0]),float(target[1]))
		var message := "已到目标区域" if here.floor()==goal else "%.1f 世界格" % here.distance_to(goal+Vector2(.5,.5))
		_waypoint.text = "%s · %s" % [menus.tracked.get("label","追踪地点"),message]
	_world_info.get_parent().visible = not _weather.text.is_empty() or _waypoint.visible

func _update_report(reports: Array) -> void:
	var lines: Array[String] = []
	for report: Dictionary in reports.slice(maxi(0,reports.size()-2)):
		lines.append(str(report.get("text","")))
	_report.text = "\n".join(lines)
	_report.get_parent().get_parent().visible = not lines.is_empty()

func _update_route_notice() -> void:
	_route_notice.visible = _ready_to_act() and not map.path.is_empty()
	if not _route_notice.visible:
		return
	var text := ("前往目的地  ·  %d 格  ·  Esc 停止" % map.path.size()) if _approach.is_empty() else ("靠近 %s  ·  Esc 停止" % _approach[5])
	if _route_notice.text != text:
		_route_notice.text = text
		_route_notice.reset_size()
	var viewport_size := get_viewport().get_visible_rect().size
	_route_notice.position = Vector2((viewport_size.x-_route_notice.size.x)*.5,viewport_size.y-56).floor()

func _hud_panels() -> Array[Control]:
	var panels: Array[Control] = [_condition.get_parent().get_parent(),_world_info.get_parent(),
		_report.get_parent().get_parent(),_route_notice,_notice,_ranged_panel.get_parent()]
	if is_instance_valid(_speech):
		panels.append(_speech)
	return panels

func _read_speech(snapshot: Dictionary) -> void:
	var session := str(snapshot.get("session",""))
	if session!=_speech_session:
		_speech_session = session
		_speech_key = ""
		_speech_until = 0
	var line: Dictionary = snapshot.get("speech",{})
	if line.is_empty():
		return
	var key := str([line.get("id"),line.get("text")])
	if key==_speech_key:
		return
	_speech_key = key
	_speech_until = Time.get_ticks_msec()+clampi(4000+str(line.get("text","")).length()*32,5000,12000)
	if is_instance_valid(_speech):
		_view.remove_child(_speech)
		_speech.queue_free()
	_speech = Menus.speech_card(line)
	_view.add_child(_speech)
	_view.move_child(_speech,_system.get_index())
	_speech.hide()

func _layout_speech() -> void:
	if not is_instance_valid(_speech):
		return
	_speech.visible = Time.get_ticks_msec()<_speech_until and menus.current.is_empty() and not _system.is_open()
	if not _speech.visible:
		return
	var screen := get_viewport().get_visible_rect().size
	var width := minf(576.0,screen.x-32.0)
	_speech.size = Vector2(width,_speech.get_combined_minimum_size().y)
	var left := _condition.get_parent().get_parent() as Control
	var right := _world_info.get_parent() as Control
	var x := (screen.x-_speech.size.x)*.5
	var y := 60.0
	if x<left.get_global_rect().end.x+9.0:
		y = maxf(y,left.get_global_rect().end.y+9.0)
	if right.visible and screen.x-x>right.get_global_rect().position.x-9.0:
		y = maxf(y,right.get_global_rect().end.y+9.0)
	_speech.position = Vector2(x,y).floor()

func _update_hover(pointer: Vector2) -> void:
	var local := _pointer_local(pointer)
	var over_map := Rect2(Vector2.ZERO,Vector2(_frame.size)).has_point(local)
	for overlay in _hud_panels()+[_system.trigger]:
		if overlay.is_visible_in_tree() and overlay.get_global_rect().has_point(pointer):
			over_map = false
			break
	if map.aiming:
		var target: Array = []
		if over_map and not _aim_with_keys:
			var picked := map.pick(local)
			_aim_cell = picked.get("tile",map.map_point(local))
			target = picked.get("row",[])
		if _aim_cell==INVALID:
			_aim_cell = _default_aim_cell()
		if target.is_empty() or target[0]!="unit":
			target = map.unit_at(_aim_cell)
		if _aim_with_keys:
			map.follow_aim(_aim_cell)
		_render_hover(_aim_cell,target,local)
		return
	if not over_map:
		_clear_hover()
		return
	var picked := map.pick(local,false,not map.targeting)
	_render_hover(picked.get("tile",map.map_point(local)),picked.get("row",[]),local)

func _render_hover(tile: Vector2i, hit: Array, local: Vector2) -> void:
	_hover = hit
	map.hovering = _hover
	map.cursor = tile
	var words := ""
	if map.targeting:
		words = "%s · %s" % [menus.current.get("title","选点"),"点击选点" if map.targetable(map.cursor) else "指向可见地格"]
	elif map.aiming:
		words = _aim_caption(_hover,map.cursor)
	elif map.level!=map.player_level:
		words = map.terrain_name(map.cursor) if _hover.is_empty() else str(_hover[5])
		if _hover.is_empty() and map.can_walk_to(map.cursor):
			words = "点击寻路" if words.is_empty() else words+"  ·  点击寻路"
	elif not _hover.is_empty() and int(_hover[4])<map.level:
		words = "%s  ·  低一层" % _hover[5]
	elif _hovering_pile(map.cursor,_hover):
		var groups := Menus.pile_groups(map.items_at(map.cursor))
		var samples: PackedStringArray = []
		for group in groups.slice(0,2):
			var title := str(group.title)
			if title.length()>24:
				title = title.left(23)+"…"
			samples.append(title+(" ×%d" % int(group.quantity) if int(group.quantity)>1 else ""))
		words = "%d 件物品 · 点击查看 · %s" % [map.stack_quantity(map.cursor)," / ".join(samples)]
		if groups.size()>samples.size():
			words += " 等"
	elif not _hover.is_empty():
		var verb := "攻击" if _hover[7].get("hostile",false) else ("交谈" if _hover[0]=="unit" else ("拾取" if _hover[0]=="item" else "使用"))
		if _hover[0]=="fixture" and _hover[6]=="DOOR":
			verb = "通过"
		words = "%s  ·  %s" % [_hover[5],verb if map.distance(map.cursor)<=1 else "靠近后"+verb]
	else:
		words = map.sound_name(local)
		if words.is_empty():
			words = map.terrain_name(map.cursor)
		if map.walk_destination(map.cursor).z<map.level:
			words = "低一层 · 点击寻路" if words.is_empty() else words+"  ·  通往低一层"
	if _tracking and not map.aiming and not map.targeting:
		var track := map.track_name(map.cursor)
		if not track.is_empty():
			words = track if words.is_empty() else words+"  ·  "+track
	_target.visible = not words.is_empty() and not _notice.visible
	if not _target.visible:
		return
	if _target.text!=words:
		_target.text = words
		var font := _target.get_theme_font("font")
		var padding := _target.get_theme_stylebox("normal").get_minimum_size().x
		var text_width := font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,_target.get_theme_font_size("font_size")).x
		_target_width = ceilf(text_width+padding)
	var screen := get_viewport().get_visible_rect().size
	var center := screen.x*.5
	var hero := _condition.get_parent().get_parent() as Control
	var world := _world_info.get_parent() as Control
	var width := (center-hero.get_global_rect().end.x-10.0)*2.0
	if world.is_visible_in_tree():
		width = minf(width,(world.get_global_rect().position.x-center-10.0)*2.0)
	var y := 16.0
	if width<160.0:
		y = maxf(hero.get_global_rect().end.y,world.get_global_rect().end.y if world.visible else 0.0)+8.0
		width = screen.x-24.0
	_target.size = Vector2(minf(_target_width,minf(width,560.0)),_target.get_minimum_size().y)
	_target.position = Vector2((screen.x-_target.size.x)*.5,y).floor()

func _clear_hover() -> void:
	map.cursor = INVALID
	map.hovering = []
	_hover = []
	_target.hide()

func _hovering_pile(cell: Vector2i, hit: Array) -> bool:
	return map.has_item_pile(cell) and (hit.is_empty() or (hit[0]!="unit" and hit[6]!="DOOR"))

func _point(row: Array) -> Vector2i:
	return Vector2i(int(row[2]),int(row[3]))

func _draw_names(show_names: bool) -> void:
	_names.visible = show_names
	if not show_names:
		return
	var occupied: Array[Rect2] = []
	var panels := _hud_panels()
	panels.append(_target)
	for overlay in panels:
		if overlay.is_visible_in_tree():
			occupied.append(overlay.get_global_rect().grow(3.0))
	for body in map.name_obstacles():
		occupied.append(Rect2(_picture.position+body.position*_zoom,body.size*_zoom))
	var index := 0
	var screen := get_viewport().get_visible_rect().grow(-6.0)
	for entry in map.name_candidates():
		if index>=NAME_LIMIT:
			break
		var pin: Vector2 = _picture.position+entry.name_at*_zoom
		if not screen.has_point(pin):
			continue
		if _name_pool.size() <= index:
			var label := Menus.label("",12,INK,false)
			var style := Menus.box_style(Color("#1c211deb"),Color("#77664d"),4,5)
			style.content_margin_top = 1.0
			style.content_margin_bottom = 1.0
			label.add_theme_stylebox_override("normal",style)
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_names.add_child(label)
			_name_pool.append(label)
		var tag := _name_pool[index]
		var caption := str(entry.get("caption",entry.row[5]))
		if caption.is_empty():
			continue
		if tag.text!=caption:
			tag.text = caption
			var font := tag.get_theme_font("font")
			var padding := tag.get_theme_stylebox("normal").get_minimum_size().x
			var width := font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,tag.get_theme_font_size("font_size")).x
			tag.size = Vector2(minf(NAME_WIDTH,ceilf(width+padding)),tag.get_minimum_size().y)
		var rect := Rect2(Vector2(pin.x-tag.size.x*.5,pin.y+4.0).floor(),tag.size)
		if not screen.encloses(rect):
			continue
		var overlaps := false
		for other: Rect2 in occupied:
			if other.intersects(rect.grow(2)):
				overlaps = true
				break
		if overlaps:
			continue
		tag.position = rect.position
		tag.show()
		occupied.append(rect)
		index += 1
	for i in range(index,_name_pool.size()):
		_name_pool[i].hide()

func _cancel_route() -> void:
	map.path.clear()
	_approach = []
	_approach_route = ""
	_approach_waiting = false
	_step_pending = NO_STEP
	_opening_door = false
	_step_retries = 0

func _retry_route() -> void:
	_clear_reload_request()
	if _step_pending == NO_STEP and not _approach_waiting:
		_flash("原版正忙，请再试一次")
		return
	_step_pending = NO_STEP
	_opening_door = false
	_approach_waiting = false
	_step_retries += 1
	if _step_retries > 5:
		_cancel_route()
		_flash("原版正忙，请重新点击目标")
	else:
		_next_move = Time.get_ticks_msec() + 160*_step_retries

func _rejected_input() -> void:
	_clear_reload_request()
	_cancel_route()
	_flash("原版暂时没有接受操作")

func _clear_reload_request() -> void:
	if _reload_request_ack>=0:
		_reload_request_ack = -1
		_update_modes()

func _arrow_step() -> Vector2i:
	var x := int(Input.is_physical_key_pressed(KEY_RIGHT))-int(Input.is_physical_key_pressed(KEY_LEFT))
	var y := int(Input.is_physical_key_pressed(KEY_DOWN))-int(Input.is_physical_key_pressed(KEY_UP))
	var vector := Vector2i(x,y)
	if Input.is_physical_key_pressed(KEY_SHIFT) and abs(x)+abs(y) == 1:
		vector += Vector2i(-y,x)
	return vector

func _drive() -> void:
	var manual := _arrow_step()
	if manual != Vector2i.ZERO:
		if not map.path.is_empty() or not _approach.is_empty():
			_cancel_route()
		if map.set_view_level(map.player_level):
			_update_layer_status()
	_advance(Time.get_ticks_msec(),manual)

func _advance(now: int, manual := Vector2i.ZERO) -> void:
	if bridge.waiting or now < _next_move:
		return
	var position := map.player_position()
	if _step_pending != NO_STEP:
		if position != _step_pending:
			# DFHack can acknowledge input before the original game advances the turn.
			if _step_until == 0:
				_step_until = now+1600
			if position == _step_origin and now < _step_until:
				return
			if position != _step_origin or not _opening_door or map.closed_door(Vector2i(_step_pending.x,_step_pending.y)):
				_cancel_route()
				_flash("原版没有走到下一格")
				return
		elif not map.path.is_empty() and map.path[0] == position:
			map.path.pop_front()
		_step_pending = NO_STEP
		_opening_door = false
		_step_retries = 0
		_next_move = now+110
		return
	if manual != Vector2i.ZERO:
		if _send("/move/"+_move_key(manual)):
			_next_move = now+150
		return
	if not map.path.is_empty():
		var next: Vector3i = map.path[0]
		var delta := next-position
		var key := ("UP" if delta.z>0 else "DOWN") if delta.x==0 and delta.y==0 else _move_key(Vector2i(delta.x,delta.y))
		if key.is_empty() or not map.can_route_step(position,next):
			_cancel_route()
			_flash("路径被挡住了")
		elif _send("/move/"+key):
			_step_origin = position
			_step_pending = next
			_step_until = 0
			_opening_door = delta.z==0 and map.closed_door(Vector2i(next.x,next.y))
			_next_move = now+145
		return
	if _approach_waiting:
		_cancel_route()
		return
	if not _approach.is_empty():
		for row: Array in map.visible_choices():
			if row[0] == _approach[0] and int(row[1]) == int(_approach[1]) and int(row[4])==map.player_level and map.distance(_point(row)) <= 1:
				_approach_waiting = _send(_approach_route)
				if not _approach_waiting:
					_cancel_route()
				return
		_cancel_route()
		_flash("目标已经移出可互动范围")

func _click(position: Vector2) -> void:
	if not _ready_to_act() and not map.targeting:
		return
	if bridge.waiting:
		return
	if map.aiming:
		for panel in _hud_panels():
			if panel.is_visible_in_tree() and panel.get_global_rect().has_point(position):
				return
	var local := _pointer_local(position)
	if not Rect2(Vector2.ZERO,Vector2(_frame.size)).has_point(local):
		return
	var picked := map.pick(local,false,not map.aiming and not map.targeting)
	var hit: Array = picked.get("row",[])
	var cell: Vector2i = picked.get("tile",map.map_point(local))
	_cancel_route()
	if map.targeting:
		_choose_native_target(cell,hit)
	elif map.aiming:
		_aim_with_keys = false
		_aim_cell = cell
		_shoot_at(cell,hit)
	elif not hit.is_empty() and int(hit[4])!=map.player_level and hit[0]=="unit":
		_plan_approach(hit,"")
	elif map.level!=map.player_level:
		if map.can_walk_to(cell):
			_plan_walk(cell)
	elif _hovering_pile(cell,hit):
		menus.open_pile(Vector3i(cell.x,cell.y,map.level),false)
		_clear_hover()
	elif not hit.is_empty() and hit[0]=="fixture" and hit[6]=="DOOR" and map.walkable(cell):
		_plan_walk(cell)
	elif not hit.is_empty():
		_interact(hit)
	elif map.can_walk_to(cell):
		_plan_walk(cell)

func _plan_walk(destination: Vector2i) -> void:
	var goal := map.walk_destination(destination)
	if goal != map.player_position():
		map.path = map.route_to([goal])
		if map.path.is_empty():
			_flash("找不到可走的路线")

func _select_pile_entry(row: Array, context: bool) -> void:
	if _ready_to_act() and not bridge.waiting:
		if context:
			_show_context(get_viewport().get_mouse_position(),_point(row),row)
		else:
			_interact(row)

func _interact(hit: Array) -> void:
	var id := int(hit[1])
	var point := _point(hit)
	if hit[0]=="unit" and hit[7].get("hostile",false):
		if map.distance(point) <= 1:
			_send("/combat/%d" % id)
		else:
			_flash("靠近后可选择攻击部位")
		return
	_approach_and_send(hit,"/interact/%s/%d" % [hit[0],id])

func _approach_and_send(hit: Array, route: String) -> void:
	var point := _point(hit)
	if map.distance(point) <= 1:
		_approach = hit
		_approach_route = route
		_advance(Time.get_ticks_msec())
		return
	_plan_approach(hit,route)

func _plan_approach(hit: Array, route: String) -> void:
	var point := _point(hit)
	var altitude := int(hit[4])
	var adjacent: Array[Vector3i] = []
	for step in Map.STEPS:
		var target: Vector2i = point+step
		adjacent.append(Vector3i(target.x,target.y,altitude))
	map.path = map.route_to(adjacent)
	if map.path.is_empty():
		_flash("找不到靠近目标的路线")
	elif not route.is_empty():
		_approach = hit
		_approach_route = route

func _context_click(position: Vector2) -> void:
	if not _ready_to_act() or bridge.waiting:
		return
	if map.level!=map.player_level:
		_flash("Ctrl + 滚轮回到第 %d 层后可操作" % map.player_level)
		return
	var local := _pointer_local(position)
	if not Rect2(Vector2.ZERO,Vector2(_frame.size)).has_point(local):
		return
	for panel in _hud_panels()+[_system.trigger]:
		if panel.is_visible_in_tree() and panel.get_global_rect().has_point(position):
			return
	var picked := map.pick(local,true)
	var cell: Vector2i = picked.get("tile",map.map_point(local))
	if map.targetable(cell):
		if map.aiming and picked.get("row",[]).size()>0 and picked.row[0]=="unit":
			_aim_with_keys = false
			_aim_cell = cell
			_show_aim_choices(position,cell,picked.row)
		else:
			_show_context(position,cell,picked.get("row",[]),true)

func _show_context(position: Vector2, cell: Vector2i, row: Array, pick_pile := false) -> void:
	var pile: bool = pick_pile and _hovering_pile(cell,row) and (row.is_empty() or row[0]!="player")
	var kind := "pile" if pile else ("terrain" if row.is_empty() else str(row[0]))
	var category := str(row[6]) if not row.is_empty() else ""
	var info: Dictionary = row[7] if not row.is_empty() else {}
	var distance := map.distance(cell)
	var on_tile := cell==map.cell
	var can_walk := not on_tile and map.walkable(cell)
	var title := str(row[5]) if not row.is_empty() else map.terrain_name(cell)
	var meta := "当前格" if on_tile else ("%d 格外" % distance)
	var entries: Array[Dictionary] = []
	var icon: Texture2D
	match kind:
		"player":
			meta = "当前角色"
			if _portrait.texture != null:
				icon = _portrait.texture
			entries.append({"action":"inventory","label":"背包与装备","glyph":"I"})
			if _state.has("profile"):
				entries.append({"action":"profile","label":"角色资料","glyph":"P"})
			entries.append({"action":"movement","label":"移动方式"})
			entries.append({"action":"rest","label":"原地休息"})
		"pile":
			title = "物品堆"
			meta = "%d 件  ·  %s" % [map.stack_quantity(cell),meta]
			icon = _context_icons.get_icon(category if not category.is_empty() else "BOX")
			entries.append({"action":"pile","label":"查看物品堆","hint":"逐件查看、拾取或使用"})
		"unit":
			var hostile := bool(info.get("hostile",false))
			icon = map.character_texture(row,false,0,0,true) if category!="animal" else null
			if hostile:
				meta = "敌对  ·  "+meta
			elif category!="animal":
				entries.append({"action":"interact","label":"交谈","hint":"走到交谈距离" if distance>1 else ""})
			entries.append({"action":"combat","label":"选择近身战斗动作","color":Menus.DANGER,
				"hint":"靠近后打开动作选择" if distance>1 else ""})
		"fixture","item","display":
			icon = _context_icons.get_icon(category)
			if category=="DOOR" and kind=="fixture":
				meta = ("门已关闭" if info.get("closed",false) else "门已打开")+"  ·  "+meta
				if can_walk:
					entries.append({"action":"walk","label":"通过这扇门","glyph":"↗"})
			elif info.get("storage",false):
				entries.append({"action":"use","label":"打开容器","hint":"走到容器旁" if distance>1 else ""})
			elif category=="BED" and kind=="fixture":
				entries.append({"action":"use","label":"在床边休息","hint":"选择睡眠或等待"})
			elif kind!="item":
				entries.append({"action":"use","label":"查看可用操作","hint":"走到物体旁" if distance>1 else ""})
			if kind=="item":
				entries.append({"action":"interact","label":"拾取","hint":"靠近后打开拾取选项" if distance>1 else ""})
			entries.append({"action":"detail","label":"阅读碑文" if category=="SLAB" else "查看详情"})
			if kind=="item" and not info.get("storage",false):
				entries.append({"action":"use","label":"查看物品操作"})
		"terrain":
			if title.is_empty():
				title = "当前位置" if on_tile else "地形"
			if not map.walkable(cell) and not on_tile:
				meta += "  ·  不可步行"
	if can_walk and (kind in ["terrain","pile","item","display"]):
		entries.append({"action":"walk","label":"走到这里","glyph":"↗"})
	if kind=="terrain" and on_tile:
		var shape: String = map._tiles[cell][3]
		if shape in ["STAIR_UP","STAIR_UPDOWN"]:
			entries.append({"action":"up","label":"上一层","glyph":"↑"})
		if shape in ["STAIR_DOWN","STAIR_UPDOWN"]:
			entries.append({"action":"down","label":"下一层","glyph":"↓"})
	entries.append({"action":"native","label":"更多原版操作"})
	_cancel_route()
	_clear_hover()
	map.cursor = cell
	map.hovering = [] if pile else row
	_context_target = {"cell":cell,"origin":map.cell,"row":row,"level":map.level,"session":_state.get("session"),
		"pile":pile}
	_context.present(position,title,meta,icon,entries)

func _context_valid() -> bool:
	var cell: Vector2i = _context_target.cell
	var row: Array = _context_target.row
	if _context_target.session!=_state.get("session") or _context_target.level!=map.level \
		or _context_target.origin!=map.cell or not map.targetable(cell):
		return false
	if _context_target.pile:
		return map.has_item_pile(cell)
	if row.is_empty() or row[0]=="player":
		return true
	for current: Array in map.visible_choices():
		if current[0]==row[0] and int(current[1])==int(row[1]) and _point(current)==cell:
			return current[7].get("hostile") == row[7].get("hostile") \
				and current[7].get("closed") == row[7].get("closed") \
				and current[7].get("storage") == row[7].get("storage")
	return false

func _context_visibility() -> void:
	if not _context.visible:
		_context_target.clear()
		_clear_hover()

func _choose_context(action: String) -> void:
	if not _context.visible:
		return
	var valid := _ready_to_act() and not bridge.waiting and _context_valid()
	var cell: Vector2i = _context_target.cell
	var row: Array = _context_target.row
	_context.close()
	if not valid:
		_flash("目标已经变化，请重新选择")
		return
	match action:
		"walk":
			_plan_walk(cell)
		"pile":
			menus.open_pile(Vector3i(cell.x,cell.y,map.level),true)
		"profile":
			_shortcut("profile")
		"inventory":
			_shortcut("/inventory")
		"rest","movement":
			_shortcut("/action/"+action)
		"up","down":
			_send("/move/"+action.to_upper())
		"native":
			_send("/context/tile/%d/%d/%d" % [cell.x,cell.y,map.level])
		"detail":
			_send("/detail/%s/%d" % [row[0],int(row[1])])
		"aim":
			_toggle_aim()
		"shot","shot_tile":
			_shoot_at(cell,row,-1,action=="shot_tile")
		"interact","combat","use":
			var route := "/interact/%s/%d" % [row[0],int(row[1])]
			if action=="combat":
				route = "/combat/%d" % int(row[1])
			elif action=="use" and row[0]=="item":
				route = "/context/item/%d" % int(row[1])
			_approach_and_send(row,route)
		_:
			if action.begins_with("shot_part_"):
				_shoot_at(cell,row,int(action.trim_prefix("shot_part_")))

func _choose_native_target(pos: Vector2i, hit: Array) -> void:
	if not map.targetable(pos):
		return
	var mode := str(menus.current.get("target_mode",""))
	if mode != "ability" and pos == map.cell:
		return
	var route := "/target/%d/%s/%d/%d/%d" % [int(menus.current["revision"]),mode,pos.x,pos.y,map.level]
	if mode != "jump" and not hit.is_empty() and hit[0]=="unit":
		route += "/%d" % int(hit[1])
	_send(route)

func _input(event: InputEvent) -> void:
	if _context.visible:
		if event is InputEventMouseButton and event.pressed:
			if not _context.get_global_rect().has_point(event.position):
				_context.close()
				if event.button_index == MOUSE_BUTTON_RIGHT:
					_context_click(event.position)
				get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.pressed and event.physical_keycode in [KEY_ESCAPE,KEY_TAB]:
			_context.close()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		if map.aiming and event.relative.length_squared()>.25:
			_aim_with_keys = false
		return
	if event is InputEventKey and event.pressed and not event.alt_pressed and not event.ctrl_pressed and not event.meta_pressed:
		if map.aiming and _ready_to_act():
			if AIM_KEYS.has(event.physical_keycode):
				_move_aim(AIM_KEYS[event.physical_keycode])
				get_viewport().set_input_as_handled()
				return
			if event.physical_keycode in [KEY_ENTER,KEY_KP_ENTER] and not event.echo:
				_confirm_aim()
				get_viewport().set_input_as_handled()
				return
	if event is not InputEventKey or not event.pressed or event.echo or event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
		return
	if not menus.current.is_empty():
		return
	match event.physical_keycode:
		KEY_TAB:
			_system.toggle()
		KEY_ESCAPE:
			if _aim:
				_toggle_aim()
			elif not map.path.is_empty() or not _approach.is_empty():
				_cancel_route()
			elif _system.is_open():
				_system.close()
			elif _scene_ready() and bridge.online:
				_shortcut("/action/game_menu")
			else:
				_system.toggle()
		_: return
	get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if _context.visible:
		return
	if event is InputEventKey and event.pressed:
		if menus.handle_key(event):
			get_viewport().set_input_as_handled()
			return
		if event.echo or event.ctrl_pressed or event.meta_pressed or not menus.current.is_empty():
			return
		if event.physical_keycode == KEY_F2:
			if _preview:
				_leave_preview()
			else:
				_enter_preview()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_F11:
			_toggle_fullscreen()
		elif event.physical_keycode == KEY_Q and _ready_to_act():
			_toggle_aim()
		elif event.physical_keycode == KEY_R and (_ready_to_act() or (_aim and bridge.online and not _system.is_open())):
			_reload_aim()
		elif event.physical_keycode == KEY_T and _ready_to_act():
			_toggle_tracking()
		elif event.physical_keycode in [KEY_PAGEUP,KEY_PAGEDOWN] and _ready_to_act():
			_cancel_route()
			_send("/move/UP" if event.physical_keycode==KEY_PAGEUP else "/move/DOWN")
		elif event.physical_keycode == KEY_F and _ready_to_act() and map.level==map.player_level and not _hover.is_empty() and _hover[0]=="unit":
			if map.distance(_point(_hover)) <= 1:
				_send("/combat/%d" % int(_hover[1]))
		elif SHORTCUTS.has(event.physical_keycode):
			_shortcut(SHORTCUTS[event.physical_keycode])
	elif event is InputEventMouseButton and event.pressed and (_ready_to_act() or map.targeting):
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var delta := 1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1
			if event.ctrl_pressed:
				if _ready_to_act():
					_scroll_layer(delta)
			else:
				_set_zoom(_zoom+delta)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_click(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT and not map.targeting:
			_context_click(event.position)
