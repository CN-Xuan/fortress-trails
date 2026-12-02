extends Node

const Bridge = preload("res://bridge.gd")
const World = preload("res://world.gd")
const Menus = preload("res://menus.gd")
const Held = preload("res://held.gd")
const Preview = preload("res://preview.gd")
const Senses = preload("res://senses.gd")
const DIRECTION := ["N","NE","E","SE","S","SW","W","NW"]
const NO_TILE := Vector3i(-1,-1,-1)
const SHOT_COLOR := {"easy":Color("#81d1a8"),"normal":Color("#a7d2eb"),
	"hard":Color("#eabb77"),"impossible":Color("#ed9591")}
const FEEDBACK := {
	"stationary":"本次移动未改变位置","unavailable":"当前无法执行该操作","target_gone":"交互目标已经离开",
	"approach_item":"靠近一点即可拾取","approach_unit":"靠近一点即可交谈","approach_object":"靠近一点即可互动",
	"pickup_blocked":"物品与角色之间有障碍","picked_up":"已拾取物品","ranged_fired":"已射击",
	"ranged_part_fired":"已向所选部位射击","ranged_no_ammo":"没有匹配的弹药","ranged_loaded":"已装填",
	"ranged_not_loaded":"按 R 装填","ranged_reload_unavailable":"原版当前无法装填",
	"ranged_reload_shared_hand":"需要腾出手才能装填","ranged_unavailable":"原版当前无法射击此处",
	"ranged_part_unavailable":"原版未提供该部位的射击选项","combat_too_far":"靠近目标后再攻击",
	"target_unavailable":"原版当前无法使用这个选点",
	"travel_ended":"已结束快速旅行","travel_interrupted":"旅行已中断",
	"survival_ate":"已进食","survival_drank":"已饮用"
}

var bridge := Bridge.new()
var scene := World.new()
var senses := Senses.new()
var menus := Menus.new()
var camera := Camera3D.new()
var player := Node3D.new()
var avatar := Node3D.new()
var hands := Held.new()
var external_hands := Held.new()
var lamp := OmniLight3D.new()
var _view := CanvasLayer.new()
var _viewport_ui := Control.new()
var _status: Label
var _options: HBoxContainer
var _aim_text: Label
var _reticle: Label
var _notice: Label
var _ranged_text: Label
var _needs_text: Label
var _environment_text: Label
var _sense_text: Label
var _sense_button: Button
var _tracking := false
var _log: Label
var _waypoint: Label
var _nameplates: Control
var _camera_switch: Button
var _combat_switch: Button
var _state := {}
var _ranged := {}
var _ready_to_move := false
var _has_position := false
var _third_person := false
var _combat := false
var _combat_disabled_until_clear := false
var _ranged_aim := false
var _yaw := 0.0
var _facing := 0.0
var _pitch := -.08
var _look := 0
var _left_pending := false
var _left_distance := 0.0
var _wanted_position := Vector3.ZERO
var _actor_pitch := 0.0
var _moving := false
var _world_tile := NO_TILE
var _last_key := 0
var _gear_key := ""
var _receipt := ""
var _notice_until := 0
var _last_aim_probe := 0
var _probe_cell := ""
var _probe_since := 0
var _confirmed_tile := ""
var _confirmed_until := 0
var _hit := {}
var _row := []
var _part := {}
var _arms := {}
var _demo: bool
var _snapshot_fixture: String

func _ready() -> void:
	get_window().min_size = Vector2i(940,620)
	for arg in OS.get_cmdline_user_args():
		if arg == "--preview":
			_demo = true
		elif arg.begins_with("--snapshot="):
			_snapshot_fixture = arg.trim_prefix("--snapshot=")
		elif arg.begins_with("--bridge-port=") and arg.trim_prefix("--bridge-port=").is_valid_int():
			bridge.origin = "http://127.0.0.1:" + arg.trim_prefix("--bridge-port=")
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#273741")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#cbd5de")
	environment.environment.ambient_light_energy = .43
	environment.environment.fog_enabled = true
	environment.environment.fog_light_color = Color("#394b55")
	environment.environment.fog_density = .009
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-51, -32, 0)
	sun.light_color = Color("#f3d0a5")
	sun.light_energy = .91
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 23
	add_child(sun)
	add_child(scene)
	add_child(senses)
	add_child(player)
	player.add_child(avatar)
	player.add_child(external_hands)
	add_child(camera)
	camera.current = true
	camera.near = .035
	camera.fov = 68
	camera.add_child(hands)
	camera.add_child(lamp)
	lamp.position = Vector3(.21,.12,-.27)
	lamp.light_energy = .46
	lamp.omni_range = 5.8
	lamp.light_color = Color("#ebc48d")
	hands.first_person = true
	hands.world = scene
	external_hands.world = scene
	_build_hud()
	_update_buttons()
	add_child(menus)
	menus.action_requested.connect(_action)
	bridge.snapshot_received.connect(_update)
	bridge.disconnected.connect(_offline)
	bridge.rejected.connect(_show_notice.bind("当前指令未送达"))
	add_child(bridge)
	bridge.set_process(not _demo and _snapshot_fixture.is_empty())
	if _demo:
		_update(Preview.snapshot())
	elif not _snapshot_fixture.is_empty():
		var fixture: Variant = JSON.parse_string(FileAccess.get_file_as_string(_snapshot_fixture))
		if fixture is Dictionary:
			_update(fixture)

func _build_hud() -> void:
	add_child(_view)
	_view.add_child(_viewport_ui)
	_viewport_ui.theme = Menus.chinese_theme()
	_viewport_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.offset_left = 20
	panel.offset_top = 20
	panel.add_theme_stylebox_override("panel",Menus.box_style(Color("#15232cef"),Color("#788078"),12,12))
	_viewport_ui.add_child(panel)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation",6)
	panel.add_child(info)
	info.add_child(Menus.label("冒险 3D",22))
	_status = Menus.label("等待 DFHack 桥接与冒险存档",15,Menus.ACCENT)
	info.add_child(_status)
	info.add_child(Menus.label("WASD 移动 · 右键转向 · 左键交互 · Alt 名称 · F11 全屏",13,Menus.MUTED))
	_options = HBoxContainer.new()
	info.add_child(_options)
	_camera_switch = Menus.button("第一人称 · F5",_switch_view)
	_options.add_child(_camera_switch)
	for link in [["背包 · I","/inventory"],["生存 · C","/survival"],["日志 · J","/journal"],["地图 · M","/travel/map"]]:
		_options.add_child(Menus.button(link[0],_action.bind(link[1])))
	_options.add_child(Menus.button("人物 · P",_open_panel.bind("profile")))
	_options.add_child(Menus.button("行动 · X",_open_panel.bind("actions")))
	_sense_button = Menus.button("感知 · T",_toggle_tracking)
	_options.add_child(_sense_button)
	_combat_switch = Menus.button("普通模式 · G",_combat_mode)
	_options.add_child(_combat_switch)
	_needs_text = Menus.label("",13,Menus.MUTED)
	_needs_text.hide()
	info.add_child(_needs_text)
	_environment_text = Menus.label("",13,Menus.MUTED)
	_environment_text.hide()
	info.add_child(_environment_text)
	_sense_text = Menus.label("",13,Menus.ACCENT)
	_sense_text.hide()
	info.add_child(_sense_text)
	_reticle = Menus.label("+",24)
	_reticle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reticle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_reticle.offset_left = -20
	_reticle.offset_top = -20
	_reticle.offset_right = 20
	_reticle.offset_bottom = 20
	_reticle.hide()
	_viewport_ui.add_child(_reticle)
	_aim_text = _floating(Control.PRESET_CENTER,Rect2(-240,20,480,60),16)
	_aim_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice = _floating(Control.PRESET_CENTER_BOTTOM,Rect2(-300,-105,600,70),17,Menus.ACCENT)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ranged_text = _floating(Control.PRESET_BOTTOM_RIGHT,Rect2(-360,-92,340,75),16)
	_ranged_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_log = _floating(Control.PRESET_BOTTOM_LEFT,Rect2(20,-180,420,160),14,Menus.MUTED)
	_waypoint = _floating(Control.PRESET_TOP_RIGHT,Rect2(-315,20,285,90),15,Menus.ACCENT)
	_waypoint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_nameplates = Control.new()
	_viewport_ui.add_child(_nameplates)
	_nameplates.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nameplates.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _floating(preset: int,rect: Rect2,size: int,color := Menus.INK) -> Label:
	var node := Menus.label("",size,color)
	_viewport_ui.add_child(node)
	node.set_anchors_and_offsets_preset(preset,Control.PRESET_MODE_MINSIZE)
	node.offset_left = rect.position.x
	node.offset_top = rect.position.y
	node.offset_right = rect.end.x
	node.offset_bottom = rect.end.y
	node.add_theme_color_override("font_shadow_color",Color("#101719"))
	node.add_theme_constant_override("shadow_offset_x",2)
	node.add_theme_constant_override("shadow_offset_y",2)
	return node

func _offline() -> void:
	_ready_to_move = false
	_ranged_aim = false
	_release_pointer()
	_status.text = "等待 DFHack 桥接与冒险存档"
	_environment_text.hide()
	_sense_text.hide()
	senses.set_display(false,false)
	_update_buttons()

func _update(snapshot: Dictionary) -> void:
	if _demo and snapshot.get("session") != "preview":
		return
	var was_targeting: bool = menus.current.get("kind") == "world_target"
	_state = snapshot
	menus.update(snapshot)
	var targeting: bool = menus.current.get("kind") == "world_target"
	if targeting != was_targeting:
		_release_pointer()
		_world_tile = NO_TILE
		_aim_text.offset_bottom = 104 if targeting else 80
	_ready_to_move = bool(snapshot.get("ready",false)) and menus.current.is_empty()
	_update_buttons()
	var receipt := "%s:%s:%s" % [snapshot.get("session",""),snapshot.get("ack",0),snapshot.get("result","")]
	if receipt != _receipt:
		_receipt = receipt
		var feedback: String = FEEDBACK.get(snapshot.get("result",""),"")
		if not feedback.is_empty():
			_show_notice(feedback)
	var reports: Variant = snapshot.get("combat_log",[])
	if reports is Array:
		var lines: Array[String] = []
		for report: Dictionary in reports.slice(maxi(0,reports.size()-3)):
			lines.append(str(report.get("text","")))
		_log.text = "\n".join(lines)
	var needs: Variant = snapshot.get("needs",{})
	_needs_text.visible = needs is Dictionary and not needs.is_empty()
	if _needs_text.visible:
		var signs: Array[String] = []
		for item in [["hunger","饥饿"],["thirst","口渴"],["fatigue","疲劳"]]:
			if needs.has(item[0]):
				signs.append("%s %s" % [item[1],Menus.need_description(int(needs[item[0]]))])
		_needs_text.text = " · ".join(signs)
	if not _ready_to_move and not targeting:
		_release_pointer()
		_status.text = {"profile":"人物资料","actions":"冒险行动"}.get(menus.current.get("kind"),
			"原版交互" if not menus.current.is_empty() else "等待返回冒险地图")
		return
	var pos: Array = snapshot.get("pos",[])
	if pos.size() < 3:
		_ready_to_move = false
		return
	var label := "离线预览" if _demo else "已连接"
	if targeting:
		label = str(menus.current.get("title","选点"))
	_status.text = "%s  ·  %d, %d / %d 层" % [label,int(pos[0]),int(pos[1]),int(pos[2])]
	var location: Vector3 = scene.at(pos)
	if not _has_position or absf(location.y-_wanted_position.y)>.5 or location.distance_to(_wanted_position)>4:
		player.position = location
	_has_position = true
	_wanted_position = location
	scene.set_snapshot(snapshot)
	senses.apply(snapshot)
	_refresh_senses()
	_ranged = snapshot.get("ranged",{})
	if _ranged.is_empty():
		_ranged_aim = false
	var row: Array = snapshot.get("player",[])
	if row.size() >= 8:
		var next_key := "%s:%s:%s" % [snapshot.get("session",""),hash(row[7]),_ranged.get("id",-1)]
		if _gear_key != next_key:
			_gear_key = next_key
			for child in avatar.get_children():
				avatar.remove_child(child)
				child.queue_free()
			_arms = scene.humanoid(avatar,row,false)
			hands.rebuild(row,_ranged)
			external_hands.rebuild(row,_ranged)
	if _ranged_aim:
		lamp.light_energy = .36
	else:
		lamp.light_energy = .46

func _update_buttons() -> void:
	for i in range(1,_options.get_child_count()):
		_options.get_child(i).disabled = not _ready_to_move or _demo

func _toggle_tracking() -> void:
	if _ready_to_move and menus.current.is_empty():
		_tracking = not _tracking
		_sense_button.text = "感知开启 · T" if _tracking else "感知 · T"
		_refresh_senses()

func _refresh_senses() -> void:
	var env: Dictionary = senses.environment
	_environment_text.visible = not env.is_empty()
	_sense_text.visible = _tracking and not env.is_empty()
	if env.is_empty():
		return
	var weather: String = {"None":"无降水","Rain":"下雨","Snow":"下雪"}.get(env.get("weather",""),"")
	var segments: Array[String] = ["%d 年 %d 月 %d 日" % [int(env["year"]),int(env["month"]),int(env["day"])]]
	if not weather.is_empty():
		segments.append(weather)
	segments.append("露天" if env.get("outside",false) else "遮蔽处")
	if env.has("celsius"):
		segments.append("%.1f °C" % float(env["celsius"]))
	_environment_text.text = " · ".join(segments)
	var odor := str(env.get("odor",""))
	var scent_label := "主要气味 · " + odor if not odor.is_empty() else "当前没有明显气味"
	_sense_text.text = "%d 处痕迹  ·  %s" % [senses.marks.size(),scent_label]

func _show_notice(text: String) -> void:
	_notice.text = text
	_notice_until = Time.get_ticks_msec()+1900

func _open_panel(panel: String) -> void:
	if _ready_to_move:
		if menus.open_local_panel(panel):
			_ready_to_move = false
			_release_pointer()
			_update_buttons()
		elif panel == "profile":
			_show_notice("原版人物资料暂不可用")

func _process(delta: float) -> void:
	if not _has_position:
		var demo_hint := "F2 查看离线场景"
		if _notice.text != demo_hint:
			_notice.text = demo_hint
		return
	if Time.get_ticks_msec()>_notice_until:
		_notice.text = ""
	player.position = player.position.lerp(_wanted_position, minf(1.0,delta*16))
	player.rotation.y = _facing
	var interactive := _ready_to_move and menus.current.is_empty()
	var targeting := _world_target_active()
	var visible_hud := menus.current.is_empty() or targeting
	senses.set_display(interactive or targeting,_tracking and interactive)
	senses.follow(player.position)
	_reticle.visible = interactive or targeting
	_aim_text.visible = interactive or targeting
	_ranged_text.visible = interactive and _ranged_aim
	_log.visible = visible_hud
	_waypoint.visible = visible_hud and not menus.tracked.is_empty()
	if _waypoint.visible:
		_draw_waypoint()
	avatar.visible = _third_person
	external_hands.visible = _third_person
	hands.visible = not _third_person and visible_hud
	var aiming := _ranged_aim and interactive
	if not interactive:
		_moving = false
	var loaded := bool(_ranged.get("loaded",false))
	hands.animate(delta,aiming,loaded,_moving)
	external_hands.animate(delta,aiming,loaded,_moving)
	_actor_pitch = move_toward(_actor_pitch,_pitch if aiming else 0.0,delta*5.0)
	external_hands.rotation.x = _actor_pitch * .55
	for side in _arms:
		var arm: Node3D = _arms[side]
		var wrist: Node3D = arm.get_meta("wrist")
		var grip := external_hands.palm(side)
		wrist.visible = grip == null
		if grip != null:
			var target := grip.to_global(Vector3(0,-.095,.04))
			var shoulder: Node3D = arm.get_parent()
			var offset := shoulder.to_local(target)-arm.position
			arm.quaternion = Quaternion(Vector3.DOWN,offset.normalized())
			arm.scale.y = clampf(offset.length()/.395,.72,1.5)
		else:
			var swing := sin(Time.get_ticks_msec()*.012 + (PI if side=="left" else 0.0))*.25 if _moving else 0.0
			arm.rotation = Vector3(swing,0,-.16 if side == "left" else .16)
			arm.scale.y = 1.0
	if _ranged_aim:
		var state := "已装填" if loaded else ("装填中" if _ranged.get("loading",false) else "R 装填")
		_ranged_text.text = "%s\n%s · 备用 %d · Q 切换" % [_ranged.get("name",""),state,int(_ranged.get("reserve",0))]
	if interactive and get_window().has_focus():
		_drive()
	_draw_names(interactive and Input.is_physical_key_pressed(KEY_ALT))

func _physics_process(_delta: float) -> void:
	if not _has_position:
		return
	var basis := Basis(Vector3.UP,_yaw) * Basis(Vector3.RIGHT,_pitch)
	var eye := player.position+Vector3(0,1.035,0)
	if _third_person:
		var goal := eye + basis * Vector3(.56,.18,2.55)
		var query := PhysicsRayQueryParameters3D.create(eye,goal,1)
		var blocked := camera.get_world_3d().direct_space_state.intersect_ray(query)
		if not blocked.is_empty():
			var point: Vector3 = blocked["position"]
			goal = point.move_toward(eye,.10)
		camera.position = goal
	else:
		camera.position = eye
	camera.rotation = Vector3(_pitch,_yaw,0)
	_pick()

func _pick() -> void:
	var targeting := _world_target_active()
	if not targeting and (not _ready_to_move or not menus.current.is_empty()):
		scene.highlight(null,Color.TRANSPARENT)
		scene.mark_target(null)
		_hit = {}
		_row = []
		_part = {}
		return
	var screen := get_viewport().get_visible_rect().size*.5
	var origin := camera.project_ray_origin(screen)
	var ray := camera.project_ray_normal(screen)
	var distance := 19.0 if _ranged_aim or targeting else 8.0
	var query := PhysicsRayQueryParameters3D.create(origin,origin+ray*distance,3)
	_hit = camera.get_world_3d().direct_space_state.intersect_ray(query)
	var collider: Object = _hit.get("collider")
	_row = collider.get_meta("row",[]) if is_instance_valid(collider) else []
	_part = collider.get_meta("part",{}) if is_instance_valid(collider) else {}
	if targeting:
		_display_world_target()
		return
	scene.mark_target(null)
	if not _row.is_empty() and _row[0]=="unit" and _row[7].get("hostile",false):
		if not _combat and not _combat_disabled_until_clear:
			_set_combat(true)
	else:
		_combat_disabled_until_clear = false
	var color := Color("#d4e6df")
	var message := ""
	if not _row.is_empty():
		message = str(_row[5])
		if _combat and not _part.is_empty():
			message += "  ·  "+str(_part.get("label",""))
			var preview := _preview()
			var grades: Dictionary = preview.get("parts",{})
			if _ranged_aim:
				color = SHOT_COLOR.get(str(grades.get(str(int(_part["id"])),"")),color)
			else:
				color = Color("#f0cb86")
		elif _row[0] != "unit":
			message += "  ·  左键"
	elif _ranged_aim and not _hit.is_empty():
		message = "地形落点"
	elif _tracking and not _hit.is_empty():
		message = senses.at(_pointed_cell())
	_reticle.add_theme_color_override("font_color",color)
	_aim_text.text = message
	scene.highlight(collider if _combat and not _part.is_empty() else null,Color(color,.28))
	_aim_probe()

func _preview() -> Dictionary:
	var preview: Dictionary = _state.get("ranged_preview",{})
	if _row.is_empty() or int(preview.get("target",-1)) != int(_row[1]) or int(preview.get("turn",-1)) != int(_state.get("turn",-2)):
		return {}
	return preview

func _aim_probe() -> void:
	if not _ranged_aim or not _ranged.get("loaded",false) or _row.is_empty() or _row[0] != "unit" or _demo:
		_probe_cell = ""
		return
	var key := _entity_route(_row)
	var now := Time.get_ticks_msec()
	if key != _probe_cell:
		_probe_cell = key
		_probe_since = now
	if _preview().is_empty() and now-_probe_since > 350 and now-_last_aim_probe > 820 and not _moving:
		if bridge.send("/ranged/inspect/"+key):
			_last_aim_probe = now

func _entity_route(row: Array, tile := false) -> String:
	var base := "%d/%d/%d" % [int(row[2]),int(row[3]),int(row[4])]
	return base if tile else base+"/%d" % int(row[1])

func _interact() -> void:
	if _world_target_active():
		_submit_world_target()
		return
	if not _ready_to_move or not menus.current.is_empty():
		return
	if _ranged_aim:
		_shoot()
		return
	if _row.is_empty():
		return
	var kind := str(_row[0])
	if kind == "unit" and _combat:
		_open_attack()
	else:
		_action("/interact/%s/%d" % [kind,int(_row[1])])

func _world_target_active() -> bool:
	return bridge.online and menus.current.get("kind") == "world_target"

func _pointed_cell() -> Vector3i:
	if not _row.is_empty():
		return Vector3i(int(_row[2]),int(_row[3]),int(_row[4]))
	if _hit.is_empty():
		return NO_TILE
	var point: Vector3 = _hit["position"]-_hit["normal"]*.02
	return Vector3i(floori(point.x),floori(point.z),floori((point.y+.045)/World.LEVEL_HEIGHT))

func _display_world_target() -> void:
	var cell := _pointed_cell()
	_world_tile = NO_TILE
	var pos: Array = _state.get("pos",[])
	if cell != NO_TILE and pos.size() == 3:
		var origin := Vector3i(int(pos[0]),int(pos[1]),int(pos[2]))
		if (cell != origin or menus.current.get("target_mode") == "ability") and scene.tile_index.has(Vector3i(cell.x,cell.z,cell.y)):
			_world_tile = cell
	var has_tile := _world_tile != NO_TILE
	var title := str(menus.current.get("title","选点"))
	if menus.current.has("target_item"):
		title += " · " + str(menus.current["target_item"])
	var point_label := "指向可见地格"
	if has_tile:
		point_label = "%d, %d / %d 层" % [cell.x,cell.y,cell.z]
		if not _row.is_empty():
			point_label = str(_row[5]) + " · " + point_label
	var controls := "左键选点 · 右键转向 · Esc 取消"
	if bridge.waiting or _state.get("world_action_busy",false):
		controls = "正在提交给原版…"
	_aim_text.text = "%s\n%s\n%s" % [title,point_label,controls]
	_reticle.add_theme_color_override("font_color",Color("#f3cb87") if has_tile else Color("#a5b3b6"))
	scene.highlight(null,Color.TRANSPARENT)
	scene.mark_target(_hit if has_tile else null,cell,_row.is_empty())

func _submit_world_target() -> void:
	if _world_tile == NO_TILE:
		_show_notice("请先把准星对准可见地格")
		return
	var mode := str(menus.current.get("target_mode",""))
	var path := "/target/%d/%s/%d/%d/%d" % [int(menus.current["revision"]),mode,
		_world_tile.x,_world_tile.y,_world_tile.z]
	if mode != "jump" and not _row.is_empty() and _row[0]=="unit":
		path += "/%d" % int(_row[1])
	_action(path)

func _open_attack() -> void:
	if _row.is_empty() or _row[0] != "unit":
		return
	_set_combat(true)
	var path := "/combat/%d" % int(_row[1])
	if not _part.is_empty():
		path += "/%d" % int(_part["id"])
	_action(path)

func _shoot() -> void:
	if not _ranged.get("loaded",false):
		_show_notice("按 R 装填")
		return
	if not _row.is_empty() and _row[0] == "unit":
		var preview := _preview()
		if preview.is_empty():
			_show_notice("正在读取原版射击选项")
			_aim_probe()
			return
		var grades: Dictionary = preview.get("parts",{})
		if _part.has("id") and grades.has(str(int(_part["id"]))):
			_action("/ranged/fire/"+_entity_route(_row)+"/%d" % int(_part["id"]))
		elif preview.get("fallback") == "normal":
			_action("/ranged/fire/"+_entity_route(_row))
		elif preview.get("fallback") == "tile":
			var target := _entity_route(_row,true)
			if _confirmed_tile == target and _confirmed_until > Time.get_ticks_msec():
				_action("/ranged/fire/"+target)
				_confirmed_tile = ""
			else:
				_confirmed_tile = target
				_confirmed_until = Time.get_ticks_msec()+2000
				_show_notice("原版可射向该格。再次左键确认")
		else:
			_show_notice("原版当前无法射击该目标")
	elif not _row.is_empty():
		_action("/ranged/fire/"+_entity_route(_row,true))
	elif not _hit.is_empty():
		var at: Vector3 = _hit["position"]-_hit["normal"]*.02
		var z := floori((at.y+.045)/World.LEVEL_HEIGHT)
		_action("/ranged/fire/%d/%d/%d" % [floori(at.x),floori(at.z),z])

func _drive() -> void:
	var front := int(Input.is_physical_key_pressed(KEY_W))-int(Input.is_physical_key_pressed(KEY_S))
	var side := int(Input.is_physical_key_pressed(KEY_D))-int(Input.is_physical_key_pressed(KEY_A))
	var now := Time.get_ticks_msec()
	_moving = front != 0 or side != 0
	if now-_last_key < 155 or bridge.waiting:
		return
	var key := ""
	if Input.is_physical_key_pressed(KEY_SPACE):
		key = "UP"
	elif Input.is_physical_key_pressed(KEY_SHIFT):
		key = "DOWN"
	elif _moving:
		var rotate := _facing if _look == 2 else _yaw
		var heading := atan2(float(side),float(front))-rotate
		key = DIRECTION[posmod(roundi(heading/(PI*.25)),8)]
		_facing = rotate
	if not key.is_empty():
		_last_key = now
		_action("/move/"+key)

func _action(route: String) -> void:
	if _demo:
		if route.begins_with("/move/"):
			var direction := DIRECTION.find(route.get_slice("/",2))
			if direction >= 0:
				_update(Preview.move(_state,direction))
		elif route == "/ranged/reload":
			_ranged["loaded"] = true
		return
	if _snapshot_fixture.is_empty() and (not menus.current.is_empty() or _ready_to_move):
		bridge.send(route)

func _draw_waypoint() -> void:
	var target: Array = menus.tracked.get("target",[])
	if target.size()!=2 or not menus.nav.has("x"):
		_waypoint.text = ""
		return
	var here := Vector2(float(menus.nav["x"]),float(menus.nav["y"]))
	var there := Vector2(float(target[0])+.5,float(target[1])+.5)
	var coord := "已进入目标所在世界格" if floori(here.x)==int(target[0]) and floori(here.y)==int(target[1]) else "%.1f 世界格" % here.distance_to(there)
	_waypoint.text = "%s ◆\n%s" % [menus.tracked.get("label",""), coord]

func _draw_names(show_names: bool) -> void:
	_nameplates.visible = show_names
	for child in _nameplates.get_children():
		_nameplates.remove_child(child)
		child.queue_free()
	if not show_names:
		return
	var count := 0
	for row: Array in _state.get("entities",[]):
		var pos: Vector3 = scene.at(row,2)
		if pos.distance_to(player.position)>6.7:
			continue
		pos.y += 1.43 if row[0] == "unit" else .54
		if camera.is_position_behind(pos):
			continue
		var screen := camera.unproject_position(pos)
		if not get_viewport().get_visible_rect().has_point(screen):
			continue
		var query := PhysicsRayQueryParameters3D.create(camera.position,pos,1)
		if not camera.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			continue
		var node := Menus.label(str(row[5]),13,Menus.ACCENT)
		node.autowrap_mode = TextServer.AUTOWRAP_OFF
		node.position = screen-Vector2(50,15)
		_nameplates.add_child(node)
		count += 1
		if count>=24:
			break

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.pressed and not event.echo and event.physical_keycode == KEY_F11:
			get_window().mode = Window.MODE_WINDOWED if get_window().mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			get_viewport().set_input_as_handled()
			return
		if menus.handle_key(event):
			get_viewport().set_input_as_handled()
			return
		if not event.pressed or event.echo or event.ctrl_pressed or event.meta_pressed or not menus.current.is_empty():
			return
		if event.physical_keycode == KEY_F2 and not _ready_to_move:
			_demo = true
			bridge.set_process(false)
			_update(Preview.snapshot())
			return
		if not _ready_to_move:
			return
		match event.physical_keycode:
			KEY_F5: _switch_view()
			KEY_G: _combat_mode()
			KEY_Q: _toggle_ranged()
			KEY_R: _action("/ranged/reload")
			KEY_F: _open_attack()
			KEY_I: _action("/inventory")
			KEY_C: _action("/survival")
			KEY_P: _open_panel("profile")
			KEY_X: _open_panel("actions")
			KEY_T: _toggle_tracking()
			KEY_J: _action("/journal")
			KEY_M: _action("/travel/map")
			KEY_E:
				if not _row.is_empty() and _row[0] != "unit":
					var path := "/context/item/%d" % int(_row[1]) if _row[0]=="item" else "/interact/%s/%d" % [_row[0],int(_row[1])]
					_action(path)
			KEY_ESCAPE:
				_release_pointer()
				if _ranged_aim:
					_toggle_ranged()
			_: return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and (_ready_to_move and menus.current.is_empty() or _world_target_active()):
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				_start_look(1)
			elif _look == 1:
				_release_pointer()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_left_pending = true
				_left_distance = 0
			elif _left_pending or _look == 2:
				var click := _left_pending and _left_distance < 5
				_left_pending = false
				if _look == 2:
					_release_pointer()
				if click:
					_interact()
	elif event is InputEventMouseMotion and (_ready_to_move and menus.current.is_empty() or _world_target_active()):
		var relative: Vector2 = event.relative
		if _third_person and _left_pending and _look == 0:
			_left_distance += relative.length()
			if _left_distance >= 5:
				_start_look(2)
		if _look != 0:
			_yaw -= relative.x*.0036
			_pitch = clampf(_pitch-relative.y*.0036,-1.18,1.12)
			if _look == 1:
				_facing = _yaw

func _start_look(mode: int) -> void:
	_look = mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _release_pointer() -> void:
	_look = 0
	_left_pending = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_pointer()

func _switch_view() -> void:
	_third_person = not _third_person
	_camera_switch.text = "第三人称 · F5" if _third_person else "第一人称 · F5"
	if not _third_person:
		_yaw = _facing

func _combat_mode() -> void:
	_combat_disabled_until_clear = _combat
	_set_combat(not _combat)

func _set_combat(value: bool) -> void:
	_combat = value
	_combat_switch.text = "战斗模式 · G" if _combat else "普通模式 · G"
	if not _combat and _ranged_aim:
		_toggle_ranged()

func _toggle_ranged() -> void:
	if _ranged_aim:
		if _ranged.get("auto_reload",false):
			_action("/ranged/cancel")
		_ranged_aim = false
	elif not _ranged.is_empty():
		_ranged_aim = true
		_set_combat(true)
	else:
		_show_notice("请先手持弓或弩")
