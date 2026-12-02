extends Node3D

var world: Node3D
var _parts := {}
var _palms := {}
var _sleeves := {}
var _active: Node3D
var _grip: Node3D
var _draw_hand: Node3D
var _string_segments: Array[MeshInstance3D] = []
var _arrow: Node3D
var _kind := ""
var _side := 1.0
var _aim := 0.0
var first_person := false

func rebuild(row: Array, ranged: Dictionary) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_parts.clear()
	_palms.clear()
	_sleeves.clear()
	_active = null
	_grip = null
	_draw_hand = null
	_arrow = null
	_string_segments.clear()
	_kind = ""
	var details: Dictionary = row[7] if row.size() > 7 else {}
	var held: Variant = details.get("held", [])
	if held is not Array:
		return
	for entry: Dictionary in held:
		var hand := str(entry.get("hand",""))
		if hand not in ["left","right"] or _parts.has(hand):
			continue
		var pivot := Node3D.new()
		add_child(pivot)
		_parts[hand] = pivot
		var side := -1.0 if hand == "left" else 1.0
		var holding_ranged := int(entry.get("id",-2)) == int(ranged.get("id",-1))
		var subtype := str(entry.get("subtype",""))
		var material: Color = world.tone(entry.get("material"),Color("#886545"))
		if holding_ranged:
			_active = pivot
			_side = side
			_kind = "crossbow" if "CROSSBOW" in subtype or "crossbow" in str(ranged.get("name","")).to_lower() else "bow"
			_bow(pivot,material)
		else:
			_make_other(pivot,entry,material)
		var palm := _glove(pivot,side)
		_palms[hand] = palm
		if holding_ranged:
			_grip = palm
	if _active != null and _kind == "bow":
		_draw_hand = _glove(_active,-_side)
	if first_person:
		for hand in ["left","right"]:
			if _palms.has(hand) or _draw_hand != null:
				_sleeves[hand] = world.box(self,Vector3.ZERO,Vector3(.104,1,.106),Color("#3e5458"))

func _glove(parent: Node3D, side: float) -> Node3D:
	var hand := Node3D.new()
	parent.add_child(hand)
	var dark := Color("#392d2b")
	var leather := Color("#714f3c")
	var cuffs := Color("#3e5458")
	world.box(hand,Vector3(0,-.025,.02),Vector3(.086,.122,.075),leather)
	world.box(hand,Vector3(0,-.093,.043),Vector3(.095,.052,.095),dark)
	world.box(hand,Vector3(0,-.147,.065),Vector3(.106,.08,.103),cuffs)
	for i in 4:
		var shift := (i-1.5)*.019
		world.box(hand,Vector3(shift,.019,-.029),Vector3(.018,.046,.065),dark.lightened(.04*float(i%2)))
		world.box(hand,Vector3(shift,.026,-.061),Vector3(.016,.022,.02),leather.lightened(.15))
	world.box(hand,Vector3(side*.041,.006,.015),Vector3(.034,.069,.038),leather.lightened(.11)).rotation.z = -side*.32
	return hand

func _make_other(parent: Node3D, entry: Dictionary, color: Color) -> Node3D:
	var prop := Node3D.new()
	parent.add_child(prop)
	var subtype := str(entry.get("subtype",""))
	var kind := str(entry.get("kind",""))
	if kind == "SHIELD":
		var round_mesh := CylinderMesh.new()
		round_mesh.radial_segments = 10
		round_mesh.height = .045
		round_mesh.top_radius = .23
		round_mesh.bottom_radius = .23
		var shield: MeshInstance3D = world.model_part(prop,Vector3(0,0,-.09),round_mesh,color.darkened(.13))
		shield.rotation_degrees.x = 90
		world.box(prop,Vector3(0,0,-.129),Vector3(.114,.114,.053),Color("#b19168"))
	elif kind in ["WEAPON","TOOL"]:
		world.box(prop,Vector3(0,.10,-.02),Vector3(.053,.25,.054),Color("#674835"))
		world.box(prop,Vector3(0,.23,-.02),Vector3(.157,.026,.072),Color("#b49768"))
		if "AXE" in subtype:
			world.box(prop,Vector3(.064,.294,-.02),Vector3(.147,.133,.056),color.lightened(.26))
		else:
			world.box(prop,Vector3(0,.377,-.022),Vector3(.052,.28,.036),color.lightened(.32))
	else:
		world.box(prop,Vector3(0,.04,-.05),Vector3(.144,.13,.112),color)
	return prop

func _bow(parent: Node3D,color: Color) -> void:
	var leather := Color("#4e342a")
	var brass := Color("#c5a46b")
	if _kind == "bow":
		world.box(parent,Vector3.ZERO,Vector3(.061,.147,.067),leather)
		for side in [-1.0,1.0]:
			var limb := [Vector3(0,side*.06,0),Vector3(0,side*.19,.039),Vector3(0,side*.30,.10),Vector3(0,side*.39,.102)]
			for i in 3:
				world.beam(parent,limb[i],limb[i+1],.041-i*.007,color.lightened(.07*float(i)))
			world.box(parent,limb[-1],Vector3(.03,.039,.034),brass)
	else:
		world.box(parent,Vector3(0,.03,-.081),Vector3(.089,.085,.40),color)
		world.box(parent,Vector3(0,-.023,.096),Vector3(.067,.078,.144),leather)
		for side in [-1.0,1.0]:
			world.beam(parent,Vector3(0,.048,-.224),Vector3(side*.228,.048,-.181),.041,color.lightened(.12))
			world.beam(parent,Vector3(side*.228,.048,-.181),Vector3(side*.279,.048,-.123),.029,color.lightened(.2))
		world.box(parent,Vector3(0,.073,-.08),Vector3(.047,.027,.315),Color("#77838a"))
	for i in 2:
		_string_segments.append(world.box(parent,Vector3.ZERO,Vector3(.009,1,.009),Color("#c7b99b")))
	_arrow = Node3D.new()
	parent.add_child(_arrow)
	world.box(_arrow,Vector3(0,0,-.189),Vector3(.011,.011,.388),Color("#b49163"))
	world.box(_arrow,Vector3(0,0,-.393),Vector3(.029,.019,.048),Color("#b5bfc0")).rotation.z = PI/4
	world.box(_arrow,Vector3(0,0,-.022),Vector3(.045,.019,.044),Color("#657c79"))

func _string(segment: MeshInstance3D,a: Vector3,b: Vector3) -> void:
	var offset := b-a
	segment.position = (a+b)*.5
	segment.quaternion = Quaternion(Vector3.UP, offset.normalized())
	segment.scale.y = offset.length()

func palm(hand: String) -> Node3D:
	var support := "right" if _side < 0.0 else "left"
	if _draw_hand != null and _draw_hand.visible and hand == support:
		return _draw_hand
	return _palms.get(hand)

func animate(delta: float, aiming: bool, loaded: bool, moving: bool) -> void:
	_aim = move_toward(_aim,1.0 if aiming else 0.0,delta * 5.0)
	var bob := sin(Time.get_ticks_msec() * .009) * (.018 if moving else .004)
	for hand in _parts:
		var side := -1.0 if hand == "left" else 1.0
		var pivot: Node3D = _parts[hand]
		var idle := Vector3(side*.32,-.37+bob,-.48) if first_person else Vector3(side*.29,.54+bob,-.068)
		var target := idle
		if pivot == _active:
			var raised := Vector3(side*.13,-.192,-.67) if first_person else Vector3(side*.132,.84,-.46)
			target = idle.lerp(raised,_aim)
			pivot.rotation = Vector3(-.25*(1.0-_aim),0,-side*.23*(1.0-_aim))
		else:
			pivot.rotation = Vector3(-.24,0,side*.17)
		pivot.position = target
	if _active != null:
		_animate_weapon(loaded)
	for hand in _sleeves:
		var segment: MeshInstance3D = _sleeves[hand]
		var wrist := palm(hand)
		segment.visible = wrist != null
		if wrist != null:
			var side := -1.0 if hand == "left" else 1.0
			var bottom := Vector3(side*.38,-.69,-.27)
			var target := to_local(wrist.to_global(Vector3(0,-.124,.065)))
			_string(segment,bottom,target)

func _animate_weapon(loaded: bool) -> void:
	var nock: Vector3
	if _kind == "bow":
		nock = Vector3(.019,.042,lerpf(.105,.36,_aim))
		_string(_string_segments[0],Vector3(0,.39,.102),nock)
		_string(_string_segments[1],nock,Vector3(0,-.39,.102))
		_draw_hand.visible = _aim > .12
		_draw_hand.position = nock+Vector3(-_side*.032,-.013,.027)
		_draw_hand.rotation.z = -_side * .72
		var support := "right" if _side < 0.0 else "left"
		if _parts.has(support):
			_parts[support].visible = not _draw_hand.visible
	else:
		nock = Vector3(0,.088,lerpf(-.124,.05,1.0 if loaded else 0.0))
		_string(_string_segments[0],Vector3(-.279,.048,-.123),nock)
		_string(_string_segments[1],nock,Vector3(.279,.048,-.123))
	_arrow.position = nock
	_arrow.visible = loaded
	if _grip != null:
		_grip.position = Vector3(-_side*.019,-.044,.021)
