extends RefCounted

const STEP_TIME := .18
const FACINGS := [Vector2i.DOWN,Vector2i(1,1),Vector2i.RIGHT,Vector2i(1,-1),
	Vector2i.UP,Vector2i(-1,-1),Vector2i.LEFT,Vector2i(-1,1)]

var position := Vector2.ZERO
var facing := 0
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _elapsed := STEP_TIME
var _left_leads := false
var _motion_key := ""
var motion := ""
var motion_time := 1.0
var motion_direction := Vector2.ZERO
var motion_armed := false

func place(at: Vector2) -> void:
	position = at
	_from = at
	_to = at
	_elapsed = STEP_TIME
	_left_leads = false
	_motion_key = ""
	motion = ""
	motion_time = 1.0

func step(at: Vector2, direction: Vector2i) -> void:
	_from = position
	_to = at
	_elapsed = 0.0
	_left_leads = not _left_leads
	facing = posmod(roundi(atan2(float(direction.x),float(direction.y))/(PI*.25)),FACINGS.size())

func advance(delta: float) -> void:
	motion_time = minf(1.0,motion_time+delta)
	if _elapsed >= STEP_TIME:
		return
	_elapsed = minf(_elapsed+delta,STEP_TIME)
	var phase := _elapsed/STEP_TIME
	position = _from.lerp(_to, lerpf(phase,smoothstep(0.0,1.0,phase),.35))

func frame() -> int:
	if _elapsed >= STEP_TIME:
		return 0
	return 1 + (0 if _left_leads else 4) + mini(int(_elapsed*4.0/STEP_TIME),3)

func observe_action(data: Dictionary) -> void:
	if data.is_empty():
		return
	var kind := str(data.get("kind",""))
	var key := "%s:%s" % [data.get("id",-1),kind]
	if key==_motion_key:
		return
	_motion_key = key
	motion = kind
	motion_time = 0.0
	motion_armed = bool(data.get("armed",false))
	var direction: Array = data.get("direction",[])
	motion_direction = Vector2(direction[0],direction[1]).normalized() if direction.size()==2 else Vector2(FACINGS[facing]).normalized()

func action_offset() -> Vector2:
	match motion:
		"jump":
			return Vector2(0,-sin(clampf(motion_time/.35,0.0,1.0)*PI)*9.0)
		"attack":
			return motion_direction*sin(clampf(motion_time/.27,0.0,1.0)*PI)*4.0
		"dodge":
			return Vector2(-motion_direction.y,motion_direction.x)*sin(clampf(motion_time/.26,0.0,1.0)*PI)*4.0
		"block","parry":
			return Vector2(0,2.0*sin(clampf(motion_time/.25,0.0,1.0)*PI))
	return Vector2.ZERO
