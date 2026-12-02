extends Node3D

const BLOCKED := ["WALL", "FORTIFICATION", "TREE_TRUNK", "TRUNK_BRANCH"]
const OPEN := ["EMPTY", "ENDLESS_PIT"]
const GROUND := Color("#817869")
const SKIN := Color("#bd8763")
const LEATHER := Color("#654633")
const BRASS := Color("#c39b5a")
const STEEL := Color("#81929a")
const LEVEL_HEIGHT := 1.6
const Chamfer = preload("res://meshes/chamfer.glb")

var terrain := MeshInstance3D.new()
var occupants := Node3D.new()
var tile_index := {}
var display_rows := {}
var palette := {}
var level := 0
var _terrain_key := 0
var _entity_key := ""
var _box_mesh: Mesh
var _entity_shader: Shader
var _material_cache := {}
var _unit_pose := {}
var _terrain_material: ShaderMaterial
var _highlight := MeshInstance3D.new()
var _target_marker := MeshInstance3D.new()
var _terrain_vertices := 0

func _ready() -> void:
	add_child(terrain)
	add_child(occupants)
	add_child(_highlight)
	_highlight.hide()
	add_child(_target_marker)
	var target_plane := PlaneMesh.new()
	target_plane.size = Vector2(.66,.66)
	var target_shader := Shader.new()
	target_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
void fragment() {
	float frame = max(abs(UV.x - 0.5), abs(UV.y - 0.5));
	ALBEDO = vec3(0.94, 0.69, 0.30);
	ALPHA = frame > 0.44 ? 0.85 : 0.19;
}
"""
	var target_material := ShaderMaterial.new()
	target_material.shader = target_shader
	_target_marker.mesh = target_plane
	_target_marker.material_override = target_material
	_target_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_target_marker.hide()
	var sample := Chamfer.instantiate()
	var mesh_node: MeshInstance3D = sample.find_children("*","MeshInstance3D",true,false)[0]
	_box_mesh = mesh_node.mesh
	sample.free()
	_entity_shader = Shader.new()
	_entity_shader.code = """
shader_type spatial;
uniform vec4 tint : source_color;
varying vec3 model_point;
void vertex() { model_point = VERTEX; }
void fragment() {
	vec3 grain = floor((model_point + vec3(0.503)) * vec3(22.0, 12.0, 22.0));
	float fleck = fract(sin(dot(grain, vec3(128.7, 47.29, 76.4))) * 43642.1);
	float fiber = fract(sin(dot(floor(grain * vec3(0.25, 0.5, 0.25)), vec3(72.5, 14.1, 8.7))) * 1462.0);
	ALBEDO = tint.rgb * (0.90 + fleck * 0.12 + fiber * 0.08);
	ROUGHNESS = 0.83;
}
"""
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.98, 0.78, 0.42, 0.31)
	_highlight.material_override = material
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
varying vec3 world_pos;
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float noise_cell(vec3 grid) {
	return fract(sin(dot(grid, vec3(12.9898, 78.233, 17.839))) * 43758.5453);
}
void fragment() {
	vec3 p = world_pos * 16.0;
	float grit = noise_cell(floor(p + 0.01));
	float broad = noise_cell(floor(world_pos * 2.0 + 0.01));
	float variation = 0.80 + grit * 0.20 + broad * 0.14;
	ALBEDO = COLOR.rgb * variation;
	ROUGHNESS = 0.94;
}
"""
	_terrain_material = ShaderMaterial.new()
	_terrain_material.shader = shader
	terrain.material_override = _terrain_material

func set_snapshot(state: Dictionary) -> void:
	var pos: Array = state.get("pos", [])
	if pos.size() < 3:
		return
	level = int(pos[2])
	palette = state.get("materials", {})
	var tiles: Array = state.get("tiles", [])
	var next_key := hash([level, tiles, palette])
	if next_key != _terrain_key:
		_terrain_key = next_key
		_build_terrain(tiles)
	var entities: Array = state.get("entities", [])
	var next_entities := str(state.get("session", "")) + ":" + str(hash(entities))
	if next_entities != _entity_key:
		_entity_key = next_entities
		_build_entities(entities,at(pos))

func at(row: Array, start := 0) -> Vector3:
	return Vector3(float(row[start]) + 0.5, float(row[start + 2]) * LEVEL_HEIGHT, float(row[start + 1]) + 0.5)

func mark_target(hit: Variant, cell := Vector3i.ZERO, snap_to_floor := false) -> void:
	if hit == null or hit.is_empty():
		_target_marker.hide()
		return
	var normal: Vector3 = hit["normal"]
	var point: Vector3 = hit["position"]
	if snap_to_floor and normal.y > .95:
		point.x = cell.x+.5
		point.z = cell.y+.5
	_target_marker.position = point+normal*.016
	_target_marker.quaternion = Quaternion(Vector3.UP,normal)
	_target_marker.show()

func tone(key: Variant, fallback: Color) -> Color:
	var info: Dictionary = palette.get(str(key), {})
	var rgb: Array = info.get("color", [])
	if rgb.size() != 3:
		return fallback
	var limit := 255.0 if maxf(rgb[0], maxf(rgb[1], rgb[2])) > 1.0 else 1.0
	return fallback.lerp(Color(rgb[0] / limit, rgb[1] / limit, rgb[2] / limit), 0.45)

func tile_tone(row: Array) -> Color:
	var root := GROUND
	match str(row[4]):
		"SOIL", "MUD", "SAND": root = Color("#9b7953")
		"GRASS_LIGHT", "GRASS_DARK", "GRASS_DRY", "GRASS_DEAD", "PLANT": root = Color("#6d7a4d")
		"CONSTRUCTION": root = Color("#8b8376")
		"WOOD", "TREE": root = Color("#6b4c35")
		"FROZEN_LIQUID": root = Color("#70969d")
	return tone(row[7] if row.size() > 7 else "", root)

func _build_terrain(rows: Array) -> void:
	tile_index.clear()
	for row: Array in rows:
		if row.size() < 7:
			continue
		tile_index[Vector3i(int(row[0]),int(row[2]),int(row[1]))] = row
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_terrain_vertices = 0
	for cell: Vector3i in tile_index:
		if cell.y < level - 3 or cell.y > level + 2:
			continue
		var row: Array = tile_index[cell]
		var shape := str(row[3])
		var base := Vector3(cell.x + 0.5, cell.y * LEVEL_HEIGHT, cell.z + 0.5)
		var color := tile_tone(row)
		if shape in BLOCKED:
			_wall(surface, cell, base, color.darkened(0.10))
		elif shape.begins_with("STAIR"):
			for step in 5:
				var height := (0.17 + float(step) * 0.17) * LEVEL_HEIGHT
				_box(surface, base + Vector3(0, (height - 0.1) * 0.5, -0.4 + step * 0.2), Vector3(1, height + 0.1, 0.2), color)
		elif shape == "RAMP":
			_ramp(surface, cell, base, color)
		elif shape not in OPEN:
			_floor(surface, base, color)
		if int(row[5]) > 0:
			var depth := float(row[5]) * 0.085
			var fluid := Color("#ae5939") if int(row[6]) > 0 else Color("#376575")
			_quad(surface, base + Vector3(-0.5, depth, -0.5), base + Vector3(-0.5, depth, 0.5),
				base + Vector3(0.5, depth, 0.5), base + Vector3(0.5, depth, -0.5), Vector3.UP, fluid)
	terrain.mesh = surface.commit() if _terrain_vertices > 0 else null
	# The aim ray stops at the terrain mesh. Movement still goes through the game.
	for child in terrain.get_children():
		terrain.remove_child(child)
		child.queue_free()
	if terrain.mesh:
		terrain.create_trimesh_collision()

func _floor(surface: SurfaceTool, base: Vector3, color: Color) -> void:
	_box(surface, base + Vector3(0, -0.051, 0), Vector3(1, 0.1, 1), color.darkened(0.12))
	_quad(surface, base + Vector3(-0.49,0,-0.49), base + Vector3(-0.49,0,0.49),
		base + Vector3(0.49,0,0.49), base + Vector3(0.49,0,-0.49), Vector3.UP, color)

func _wall(surface: SurfaceTool, cell: Vector3i, base: Vector3, color: Color) -> void:
	var a := base + Vector3(-0.5,0,-0.5)
	var b := base + Vector3(-0.5,0,0.5)
	var c := base + Vector3(0.5,0,0.5)
	var d := base + Vector3(0.5,0,-0.5)
	var up := Vector3.UP * LEVEL_HEIGHT
	if not _solid(cell + Vector3i.UP):
		_quad(surface,a+up,b+up,c+up,d+up,Vector3.UP,color)
	if not _solid(cell + Vector3i.DOWN):
		_quad(surface,d,c,b,a,Vector3.DOWN,color.darkened(0.20))
	for edge in [[a,b,Vector3.LEFT],[b,c,Vector3.BACK],[c,d,Vector3.RIGHT],[d,a,Vector3.FORWARD]]:
		var normal: Vector3 = edge[2]
		if _solid(cell + Vector3i(normal)):
			continue
		_quad(surface,edge[0],edge[1],edge[1]+up,edge[0]+up,normal,color.darkened(0.20))
		for course in 4:
			var lo := course * 0.25 + 0.012
			var hi := lo + 0.225
			var offsets := [0.012, 0.49, 0.988] if course % 2 == 0 else [0.012, 0.24, 0.74, 0.988]
			for i in offsets.size() - 1:
				var start: Vector3 = edge[0].lerp(edge[1], offsets[i]) + normal * 0.003
				var end: Vector3 = edge[0].lerp(edge[1], float(offsets[i+1])-0.012) + normal * 0.003
				var shade := color.lightened(0.035 * posmod(cell.x * 3 + cell.z + i + course, 4))
				_quad(surface,start+up*lo,end+up*lo,end+up*hi,start+up*hi,normal,shade)

func _solid(cell: Vector3i) -> bool:
	return tile_index.has(cell) and tile_index[cell][3] in BLOCKED

func _ramp(surface: SurfaceTool, cell: Vector3i, base: Vector3, color: Color) -> void:
	var direction := Vector3i.BACK
	for check in [Vector3i.BACK,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.LEFT]:
		if _solid(cell + check):
			direction = check
			break
	var uphill := Vector3(direction)
	var side := Vector3(-uphill.z, 0, uphill.x) * 0.5
	var a := base-uphill*0.5-side
	var b := base-uphill*0.5+side
	var up := Vector3.UP * LEVEL_HEIGHT
	var c := base+uphill*0.5+side+up
	var d := base+uphill*0.5-side+up
	_quad(surface,a,b,c,d,(Vector3.UP-uphill*LEVEL_HEIGHT).normalized(),color)
	_quad(surface,a,d,d-up,a,-side.normalized(),color.darkened(0.2))
	_quad(surface,b,b,c-up,c,side.normalized(),color.darkened(0.2))

func _box(surface: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var a := center + Vector3(-h.x,-h.y,-h.z)
	var b := center + Vector3(-h.x,-h.y,h.z)
	var c := center + Vector3(h.x,-h.y,h.z)
	var d := center + Vector3(h.x,-h.y,-h.z)
	var up := Vector3.UP * size.y
	for edge in [[a,b,Vector3.LEFT],[b,c,Vector3.BACK],[c,d,Vector3.RIGHT],[d,a,Vector3.FORWARD]]:
		_quad(surface,edge[0],edge[1],edge[1]+up,edge[0]+up,edge[2],color)
	_quad(surface,a+up,b+up,c+up,d+up,Vector3.UP,color)
	_quad(surface,d,c,b,a,Vector3.DOWN,color.darkened(0.18))

func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color) -> void:
	# Godot triangles face clockwise. Physics uses the triangle winding as well.
	var vertices: Array[Vector3] = [a,b,c,a,c,d]
	if (b-a).cross(c-a).dot(normal) > 0:
		vertices = [a,c,b,a,d,c]
	for vertex in vertices:
		surface.set_color(color)
		surface.set_normal(normal)
		surface.add_vertex(vertex)
	_terrain_vertices += vertices.size()

func box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var instance := model_part(parent,pos,_box_mesh,color)
	instance.scale = size
	return instance

func model_part(parent: Node3D, pos: Vector3, mesh: Mesh, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = finish(color)
	parent.add_child(instance)
	return instance

func finish(color: Color) -> ShaderMaterial:
	var key := color.to_html()
	var material: ShaderMaterial = _material_cache.get(key)
	if material == null:
		material = ShaderMaterial.new()
		material.shader = _entity_shader
		material.set_shader_parameter("tint",color)
		_material_cache[key] = material
	return material

func beam(parent: Node3D, a: Vector3, b: Vector3, width: float, color: Color) -> MeshInstance3D:
	var segment := box(parent,(a+b)*0.5,Vector3(width,a.distance_to(b),width),color)
	segment.quaternion = Quaternion(Vector3.UP, (b-a).normalized())
	return segment

func _build_entities(rows: Array,player_pos: Vector3) -> void:
	_highlight.hide()
	for child in occupants.get_children():
		occupants.remove_child(child)
		child.queue_free()
	display_rows.clear()
	var on_table := {}
	var next_pose := {}
	for row: Array in rows:
		if row.size() < 8:
			continue
		var root := Node3D.new()
		occupants.add_child(root)
		root.position = at(row,2)
		var details: Dictionary = row[7]
		var kind := str(row[0])
		var model := str(row[6])
		display_rows[str(row[1]) + ":" + kind] = root
		match kind:
			"unit":
				var id := int(row[1])
				var previous: Dictionary = _unit_pose.get(id,{})
				var facing: Vector3 = root.position - previous.get("pos",root.position)
				if previous.is_empty():
					facing = player_pos-root.position
				facing.y = 0
				root.rotation.y = atan2(-facing.x,-facing.z) if facing.length_squared() > .01 else float(previous.get("yaw",0))
				next_pose[id] = {"pos":root.position,"yaw":root.rotation.y}
				humanoid(root,row,true)
			"fixture":
				_fixture(root,row,tone(details.get("material"),Color("#866446")),model)
			_:
				if kind == "display":
					var slot := int(on_table.get(root.position,0))
					on_table[root.position] = slot+1
					root.position += Vector3(0.24*float(slot%3-1),0.68+0.035*float(slot/6),0.23*float((slot/3)%2)-0.12)
				else:
					root.position.x += float(posmod(int(row[1]),5)-2)*0.055
				_item(root,row,tone(details.get("material"),BRASS),model)
	_unit_pose = next_pose

func humanoid(root: Node3D, row: Array, hittable: bool) -> Dictionary:
	var details: Dictionary = row[7] if row.size() > 7 else {}
	var fabric := Color("#526664").lerp(Color("#915b49"),float(posmod(int(row[1]),9))/9.0)
	var skin := SKIN.lerp(Color("#885f4a"),float(posmod(int(row[1]),4))/5.0)
	var dark := Color("#48342e")
	var model := str(row[6]).to_lower()
	if model not in ["person","humanoid","dwarf","human","elf","goblin","kobold"]:
		_animal(root,row,hittable, LEATHER.lerp(fabric,0.4))
		return {}
	var size := 0.87 if str(details.get("species","")) == "DWARF" else 1.0
	var scaled := Node3D.new()
	root.add_child(scaled)
	scaled.scale = Vector3(size,size,size)
	var parts: Dictionary = details.get("parts", {})
	var head := Vector3(0,1.18,0)
	_body_part(scaled,row,parts,"HD",head,Vector3(.31,.29,.30),skin,hittable)
	box(scaled,head+Vector3(0,.133,0.015),Vector3(.325,.095,.315),dark)
	box(scaled,head+Vector3(0,-.007,-.159),Vector3(.08,.088,.061),skin.lightened(.09))
	for x in [-.079,.079]:
		box(scaled,head+Vector3(x,.028,-.153),Vector3(.042,.025,.011),dark.darkened(.22))
		if size < 1.0:
			box(scaled,head+Vector3(x,-.114,-.128),Vector3(.105,.154,.09),dark)
	_body_part(scaled,row,parts,"NK",Vector3(0,1.002,0),Vector3(.137,.104,.137),skin,hittable)
	_body_part(scaled,row,parts,"UB",Vector3(0,.834,0),Vector3(.37,.306,.238),fabric,hittable)
	box(scaled,Vector3(0,.838,-.124),Vector3(.28,.245,.028),fabric.lightened(.16))
	_body_part(scaled,row,parts,"LB",Vector3(0,.617,.006),Vector3(.315,.141,.213),LEATHER,hittable)
	box(scaled,Vector3(0,.646,-.112),Vector3(.33,.048,.035),dark)
	box(scaled,Vector3(0,.646,-.138),Vector3(.072,.052,.025),BRASS)
	var arms := {}
	for side in [-1,1]:
		var prefix := "left" if side == -1 else "right"
		var shoulder := Node3D.new()
		shoulder.position = Vector3(side*.232,.953,.005)
		scaled.add_child(shoulder)
		shoulder.rotation.z = side*.16
		arms[prefix] = shoulder
		var symbol := "L" if prefix == "left" else "R"
		_body_part(shoulder,row,parts,symbol+"UA",Vector3(0,-.112,0),Vector3(.133,.225,.165),fabric,hittable)
		_body_part(shoulder,row,parts,symbol+"LA",Vector3(0,-.304,0),Vector3(.108,.17,.126),LEATHER,hittable)
		var wrist := _body_part(shoulder,row,parts,symbol+"H",Vector3(0,-.421,-.007),Vector3(.098,.087,.11),skin,hittable)
		shoulder.set_meta("wrist",wrist)
		_body_part(scaled,row,parts,symbol+"UL",Vector3(side*.085,.467,0),Vector3(.149,.23,.19),dark,hittable)
		_body_part(scaled,row,parts,symbol+"LL",Vector3(side*.085,.258,.019),Vector3(.126,.183,.158),fabric.darkened(.34),hittable)
		_body_part(scaled,row,parts,symbol+"F",Vector3(side*.085,.1,-.028),Vector3(.147,.16,.24),LEATHER,hittable)
		box(scaled,Vector3(side*.085,.034,-.029),Vector3(.157,.036,.25),dark)
	return arms

func _body_part(parent: Node3D,row: Array,parts: Dictionary,zone: String,pos: Vector3,size: Vector3,color: Color,hittable: bool) -> MeshInstance3D:
	var geometry := box(parent,pos,size,color)
	if row[7].get("missing",{}).get(zone,false):
		geometry.hide()
		return geometry
	if hittable:
		_hitbox(parent,row,parts.get(zone, {}),geometry,pos,size + Vector3.ONE * .008)
	return geometry

func _animal(root: Node3D,row: Array,hittable: bool, color: Color) -> void:
	var parts: Dictionary = row[7].get("parts", {})
	_body_part(root,row,parts,"UB",Vector3(0,.37,.05),Vector3(.33,.29,.54),color,hittable)
	_body_part(root,row,parts,"HD",Vector3(0,.489,-.279),Vector3(.21,.23,.246),color.lightened(.12),hittable)
	box(root,Vector3(0,.422,-.404),Vector3(.133,.09,.105),color.darkened(.17))
	for side in [-1,1]:
		for depth in [-1,1]:
			box(root,Vector3(side*.118,.153,depth*.172),Vector3(.078,.26,.092),color.darkened(.10))
		box(root,Vector3(side*.086,.622,-.218),Vector3(.058,.106,.056),color.darkened(.17))

func _hitbox(parent: Node3D,row: Array,part: Dictionary,geometry: MeshInstance3D,pos: Vector3,size: Vector3) -> void:
	var hit := StaticBody3D.new()
	hit.collision_layer = 2
	hit.collision_mask = 0
	hit.position = pos
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	hit.add_child(collision)
	hit.set_meta("row",row)
	hit.set_meta("part",part)
	hit.set_meta("geometry",geometry)
	parent.add_child(hit)

func highlight(hit: Object, color: Color) -> void:
	if is_instance_valid(hit) and hit.has_meta("geometry"):
		var geometry: MeshInstance3D = hit.get_meta("geometry")
		_highlight.mesh = geometry.mesh
		_highlight.global_transform = geometry.global_transform.scaled_local(Vector3.ONE * 1.045)
		_highlight.material_override.albedo_color = color
		_highlight.show()
	else:
		_highlight.hide()

func _fixture(root: Node3D,row: Array,color: Color,model: String) -> void:
	var details: Dictionary = row[7]
	var dark := color.darkened(.29)
	match model:
		"BED":
			var frame := box(root,Vector3(0,.22,0),Vector3(.77,.22,.95),color)
			box(root,Vector3(0,.365,0),Vector3(.70,.107,.86),Color("#c1b39a"))
			box(root,Vector3(0,.426,.135),Vector3(.673,.062,.58),Color("#526c70"))
			box(root,Vector3(0,.437,-.311),Vector3(.45,.065,.16),Color("#dbcbb0"))
			for x in [-.3,.3]:
				for z in [-.37,.37]:
					box(root,Vector3(x,.106,z),Vector3(.09,.20,.09),dark)
			box(root,Vector3(0,.397,-.45),Vector3(.8,.39,.075),color)
			_hitbox(root,row,{},frame,Vector3(0,.29,0),Vector3(.78,.53,.96))
		"TABLE", "CHAIR", "THRONE":
			var height := .59 if model == "TABLE" else .31
			var top := box(root,Vector3(0,height,0),Vector3(.79,.12,.69),color)
			for x in [-.31,.31]:
				for z in [-.26,.26]:
					box(root,Vector3(x,height*.5,z),Vector3(.093,height,.093),dark)
			if model != "TABLE":
				box(root,Vector3(0,.57,.285),Vector3(.69,.49,.088),color)
			_hitbox(root,row,{},top,Vector3(0,height*.52,0),Vector3(.81,height+.20,.73))
		"DOOR", "FLOODGATE":
			if bool(details.get("turn",false)):
				root.rotation.y = PI * .5
			if not bool(details.get("closed",true)):
				root.rotation.y += PI*.5
				root.translate_object_local(Vector3(.39,0,0))
			var panel := box(root,Vector3(0,.525,0),Vector3(.89,1.05,.105),dark)
			for i in 5:
				box(root,Vector3(.167*float(i-2),.52,-.052),Vector3(.157,.974,.037),color.lightened(.02*float(i%3)))
			box(root,Vector3(.29,.49,-.081),Vector3(.064,.061,.043),BRASS)
			_hitbox(root,row,{},panel,panel.position,Vector3(.92,1.07,.15))
		"CABINET", "BOOKCASE":
			var cabinet := box(root,Vector3(0,.45,0),Vector3(.72,.89,.52),dark)
			for x in [-.174,.174]:
				box(root,Vector3(x,.455,-.265),Vector3(.323,.735,.046),color)
				box(root,Vector3(x*.29,.45,-.302),Vector3(.041,.072,.045),BRASS)
			box(root,Vector3(0,.91,0),Vector3(.78,.073,.58),color)
			_hitbox(root,row,{},cabinet,cabinet.position,Vector3(.76,.94,.57))
		"BARREL":
			var barrel := CylinderMesh.new()
			barrel.radial_segments = 12
			barrel.top_radius = .29
			barrel.bottom_radius = .26
			barrel.height = .62
			var form := model_part(root,Vector3(0,.315,0),barrel,color)
			for height in [.14,.49]:
				var ring := CylinderMesh.new()
				ring.radial_segments = 12
				ring.height = .045
				ring.top_radius = .294
				ring.bottom_radius = .294
				model_part(root,Vector3(0,height,0),ring,STEEL.darkened(.3))
			_hitbox(root,row,{},form,form.position,Vector3(.58,.63,.58))
		_:
			var chest := box(root,Vector3(0,.203,0),Vector3(.65,.4,.49),color)
			for x in [-.22,.22]:
				box(root,Vector3(x,.395,0),Vector3(.058,.054,.515),dark)
				box(root,Vector3(x,.203,-.246),Vector3(.058,.4,.022),dark)
			box(root,Vector3(0,.262,-.263),Vector3(.092,.081,.045),BRASS)
			_hitbox(root,row,{},chest,chest.position,Vector3(.66,.43,.53))

func _item(root: Node3D,row: Array,color: Color,model: String) -> void:
	var center := Vector3(0,.08,0)
	var dimensions := Vector3(.22,.135,.18)
	var geometry: MeshInstance3D
	if model in ["WEAPON","TOOL"]:
		var prop := Node3D.new()
		root.add_child(prop)
		prop.rotation.y = -.34
		var subtype := str(row[7].get("subtype",""))
		if "BOW" in subtype and not "CROSSBOW" in subtype:
			var tips := [Vector3(-.23,.076,-.043),Vector3(-.137,.076,.03),Vector3(0,.076,.056),
				Vector3(.137,.076,.03),Vector3(.23,.076,-.043)]
			for i in 4:
				beam(prop,tips[i],tips[i+1],.028,color)
			geometry = beam(prop,tips[0],tips[-1],.008,Color("#baa990"))
		else:
			geometry = box(prop,Vector3(.072,.071,0),Vector3(.31,.031,.058),color.lightened(.29))
			box(prop,Vector3(.221,.071,0),Vector3(.044,.028,.041),color.lightened(.22)).rotation.y = PI/4
			box(prop,Vector3(-.097,.077,0),Vector3(.035,.037,.152),BRASS)
			box(prop,Vector3(-.175,.074,0),Vector3(.126,.049,.052),LEATHER)
			box(prop,Vector3(-.237,.077,0),Vector3(.034,.055,.062),STEEL)
		dimensions = Vector3(.51,.087,.23)
	elif model == "AMMO":
		dimensions = Vector3(.37,.077,.19)
		geometry = box(root,Vector3(0,.071,0),Vector3(.29,.018,.016),LEATHER.lightened(.3))
		box(root,Vector3(.145,.071,0),Vector3(.049,.018,.032),STEEL).rotation.y = PI/4
		box(root,Vector3(-.102,.077,0),Vector3(.072,.019,.05),Color("#5f827a"))
	elif model in ["GOBLET","DRINK"]:
		var cup := CylinderMesh.new()
		cup.top_radius = .067
		cup.bottom_radius = .047
		cup.height = .13
		cup.radial_segments = 10
		geometry = model_part(root,Vector3(0,.074,0),cup,color)
		dimensions = Vector3(.14,.135,.14)
	elif model in ["ARMOR","SHOES","GLOVES","PANTS","CLOTH","BOOK"]:
		dimensions = Vector3(.26,.098,.22)
		geometry = box(root,center,dimensions,color)
		box(root,Vector3(0,.136,0),Vector3(.208,.023,.172),color.lightened(.22))
	else:
		geometry = box(root,center,dimensions,color)
		box(root,Vector3(0,.154,0),Vector3(.145,.047,.127),color.lightened(.19))
	_hitbox(root,row,{},geometry,center,dimensions+Vector3(.043,.045,.043))
