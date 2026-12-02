extends Node3D

const WORLD = preload("res://world.gd")
const TURNS := {"north":0.0,"northeast":-.25,"east":-.5,"southeast":-.75,"south":1.0,
	"southwest":.75,"west":.5,"northwest":.25}
const DIRECTIONS := {"north":"北","northeast":"东北","east":"东","southeast":"东南","south":"南",
	"southwest":"西南","west":"西","northwest":"西北"}

var environment := {}
var marks := {}
var _track_layer := Node3D.new()
var _track_mesh := PlaneMesh.new()
var _track_shader := Shader.new()
var _track_materials := {}
var _track_key := ""
var _weather_key := ""
var _precipitation := CPUParticles3D.new()
var _rain_mesh := QuadMesh.new()
var _snow_mesh := QuadMesh.new()

func _ready() -> void:
	add_child(_track_layer)
	_track_layer.hide()
	_track_mesh.size = Vector2(.57,.57)
	_track_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 ink : source_color;
uniform bool has_direction = false;
uniform bool footprint = true;
void fragment() {
	vec2 p = UV - vec2(0.5);
	float left = 1.0 - smoothstep(0.85, 1.0, length((p - vec2(-0.14, -0.06)) / vec2(0.10, 0.18)));
	float right = 1.0 - smoothstep(0.85, 1.0, length((p - vec2(0.14, 0.10)) / vec2(0.10, 0.18)));
	float head = 0.0;
	if (has_direction && p.y < -0.29 && p.y > -0.48 && abs(p.x) < (p.y + 0.48) * 0.75) {
		head = 1.0;
	}
	ALBEDO = ink.rgb;
	float trace = max(1.0 - smoothstep(0.10, 0.12, length(p)),
		1.0 - smoothstep(0.06, 0.08, length(p - vec2(0.18, -0.17))));
	ALPHA = max(footprint ? max(left, right) : trace, head) * ink.a;
}
"""
	_rain_mesh.size = Vector2(.011,.22)
	_snow_mesh.size = Vector2(.044,.044)
	_rain_mesh.material = _weather_material(Color(.72,.87,1.0,.44))
	_snow_mesh.material = _weather_material(Color(.92,.96,1.0,.80))
	_precipitation.emitting = false
	_precipitation.local_coords = false
	_precipitation.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_precipitation.emission_box_extents = Vector3(4.3,1.4,4.3)
	_precipitation.spread = 7.0
	_precipitation.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_precipitation)

func _weather_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return material

func _marker_material(own: bool, latest: bool, has_direction: bool, footprint: bool) -> ShaderMaterial:
	var key := "%s:%s:%s:%s" % [own,latest,has_direction,footprint]
	if not _track_materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = _track_shader
		var color := Color("#92dbcf") if own else Color("#e8bd79")
		color.a = .97 if latest else .69
		material.set_shader_parameter("ink",color)
		material.set_shader_parameter("has_direction",has_direction)
		material.set_shader_parameter("footprint",footprint)
		_track_materials[key] = material
	return _track_materials[key]

func apply(snapshot: Dictionary) -> void:
	environment = snapshot.get("environment",{})
	var tracks: Variant = snapshot.get("tracks",[])
	if tracks is not Array:
		tracks = []
	var key := str(snapshot.get("session","")) + ":" + str(hash(tracks))
	if key != _track_key:
		_track_key = key
		_replace_tracks(tracks)
	var weather := str(environment.get("weather","")) if environment.get("outside",false) else ""
	_apply_weather(weather)

func _replace_tracks(tracks: Array) -> void:
	for node in _track_layer.get_children():
		_track_layer.remove_child(node)
		node.queue_free()
	marks.clear()
	for row: Dictionary in tracks:
		var pos: Array = row.get("pos",[])
		if pos.size() != 3:
			continue
		var cell := Vector3i(int(pos[0]),int(pos[1]),int(pos[2]))
		marks[cell] = row
		var direction := str(row.get("direction",""))
		var marker := MeshInstance3D.new()
		marker.mesh = _track_mesh
		var footprint: bool = row.get("kind") == "ITEMT_ITEMST_ORIENT"
		marker.material_override = _marker_material(row.get("own",false),row.get("latest",false),TURNS.has(direction),footprint)
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.position = Vector3(cell.x+.5,cell.z*WORLD.LEVEL_HEIGHT+.028,cell.y+.5)
		marker.rotation.y = float(TURNS.get(direction,0.0))*PI
		_track_layer.add_child(marker)

func _apply_weather(weather: String) -> void:
	if weather == _weather_key:
		return
	_weather_key = weather
	var rain := weather == "Rain"
	var snow := weather == "Snow"
	_precipitation.visible = rain or snow
	_precipitation.emitting = rain or snow
	if rain or snow:
		_precipitation.mesh = _rain_mesh if rain else _snow_mesh
		_precipitation.amount = 112 if rain else 75
		_precipitation.lifetime = .92 if rain else 2.8
		_precipitation.direction = Vector3(.18,-1,.06) if rain else Vector3(.33,-1,.11)
		_precipitation.gravity = Vector3(0,-4.3,0) if rain else Vector3(0,-.35,0)
		_precipitation.initial_velocity_min = 4.5 if rain else .65
		_precipitation.initial_velocity_max = 5.8 if rain else 1.15
		_precipitation.restart()

func set_display(active: bool, tracking: bool) -> void:
	_track_layer.visible = active and tracking
	var weather_visible := active and _weather_key in ["Rain","Snow"]
	_precipitation.visible = weather_visible
	if _precipitation.emitting != weather_visible:
		_precipitation.emitting = weather_visible

func follow(pos: Vector3) -> void:
	_precipitation.position = pos+Vector3(0,3.6,0)

func at(cell: Vector3i) -> String:
	var row: Dictionary = marks.get(cell,{})
	if row.is_empty():
		return ""
	var parts: Array[String] = [str(row.get("label","痕迹"))]
	var direction: String = DIRECTIONS.get(row.get("direction",""),"")
	if not direction.is_empty():
		parts.append("朝"+direction)
	if row.get("own",false):
		parts.append("己方")
	return " · ".join(parts)
