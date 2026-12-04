extends Node2D

const Art = preload("res://pixel_art.gd")
const Stride = preload("res://pixel_stride.gd")
const Light = preload("res://pixel_light.gd")
const Fire = preload("res://pixel_fire.gd")
const Ambient = preload("res://pixel_ambient.gd")
const GRID := Vector2(32,24)
const INVALID := Vector2i(-1,-1)
const VIEW_BELOW := 3
const VIEW_ABOVE := 4
const STEPS := [Vector2i(0,-1),Vector2i(1,0),Vector2i(0,1),Vector2i(-1,0),
	Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]
const SOLID := ["WALL","FORTIFICATION","TREE_TRUNK","TRUNK_BRANCH","BRANCH","TWIG"]
const EMPTY := ["EMPTY","NONE","ENDLESS_PIT","RAMP_TOP"]
const ROOF_SURFACES := ["FLOOR","WALL","FORTIFICATION"]
const GRASS := ["GRASS_LIGHT","GRASS_DARK","GRASS_DRY","GRASS_DEAD"]
const GRASS_TINT := Color("#8b9b65")
const TERRAIN_NAMES := {"FLOOR":"地面","WALL":"墙","FORTIFICATION":"城垛","RAMP":"上行斜坡",
	"RAMP_TOP":"下行坡口","STAIR_UP":"上行楼梯","STAIR_DOWN":"下行楼梯","STAIR_UPDOWN":"双向楼梯",
	"BOULDER":"巨石","PEBBLES":"碎石地","SHRUB":"灌木","SAPLING":"树苗","TREE_TRUNK":"树干",
	"TRUNK_BRANCH":"树枝","BRANCH":"树枝","TWIG":"细枝","BROOK_BED":"溪床","BROOK_TOP":"溪流"}
const GROUND_NAMES := {"WOOD":"木地板","GRASS_LIGHT":"草地","GRASS_DARK":"草地","GRASS_DRY":"枯草地",
	"GRASS_DEAD":"枯草地","SOIL":"泥地","MUD":"泥地","SAND":"沙地","FROZEN_LIQUID":"冰面","TREE":"树木"}
const AMBER := Color("#e0ba71")
const CLOTH := [Color("#74634d"),Color("#465e5d"),Color("#825a51"),Color("#626d4b"),Color("#666577")]
const WORN_ART := {"SHOES":"boots","HELM":"helmet","SHIELD":"shield","BACKPACK":"pack","PANTS":"trousers"}
const DISPLAY_SURFACES := ["TABLE","ARMORSTAND","WEAPONRACK"]
const SOUND_NAMES := {"MOVEMENT":"脚步声","COMBAT":"打斗声","VOCALIZATION":"人声或叫声",
	"GRINDING_MECHANISM":"机关运转声","STORYTELLING":"讲故事的声音","POEM_RECITATION":"朗诵声",
	"MUSICAL_VOICE":"歌声","DANCING":"舞步声","PREACHING":"布道声"}

var art := Art.new()
var _light := Light.new()
var _fire := Fire.new()
var _ambient := Ambient.new()
var cell := Vector2i.ZERO
var level := 0
var player_level := 0
var has_map := false
var cursor := INVALID
var hovering: Array = []
var path: Array[Vector3i] = []
var targeting := false
var aiming := false
var tracking := false
var _palette: Dictionary = {}
var _tiles: Dictionary = {}
var _covered: Dictionary = {}
var _occluders: Dictionary = {}
var _wall_edges := {}
var _sky_exposure := {}
var _sky_key := -1
var _fire_walls := {}
var _meadow_growth := FastNoiseLite.new()
var _meadow_edges := {}
var _below: Dictionary = {}
var _route_tiles := {}
var _lower_units: Array = []
var _ramp_layout: Dictionary = {}
var _lower_ramp_layout: Dictionary = {}
var _rock_ground := {}
var _sounds := {}
var _occupied: Dictionary = {}
var _entities: Array = []
var _items_by_cell := {}
var _fixtures_by_cell := {}
var _building_floor := {}
var _pile_surfaces := {}
var _player: Array = []
var _paints: Array[Dictionary] = []
var _picked: Array[Dictionary] = []
var _own_hit := {}
var _map_size := Vector2(680,405)
var _tiles_key := -1
var _eye := Vector2.ZERO
var _aim_pan := Vector2.ZERO
var _adventurer := Stride.new()
var _unit_strides := {}
var _session := ""
var _last_scene := {}

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_meadow_growth.seed = 315
	_meadow_growth.frequency = .17
	_meadow_growth.fractal_octaves = 2

func update_state(state: Dictionary) -> void:
	var pos: Array = state.get("pos",[])
	if pos.size() < 3:
		_ambient.update_projectiles(state.get("projectiles",[]),level)
		return
	_last_scene = state
	var next := Vector2i(int(pos[0]),int(pos[1]))
	var altitude := int(pos[2])
	var direction := next - cell
	var session := str(state.get("session",""))
	var z := level
	if not has_map or altitude!=player_level or session!=_session:
		z = altitude
	player_level = altitude
	_show_scene(state,next,z,session,direction)

func set_view_level(z: int) -> bool:
	var next := clampi(z,maxi(0,player_level-VIEW_BELOW),player_level+VIEW_ABOVE)
	if _last_scene.is_empty() or level==next:
		return false
	_show_scene(_last_scene,cell,next,_session,Vector2i.ZERO)
	return true

func _show_scene(state: Dictionary, next: Vector2i, z: int, session: String, direction: Vector2i) -> void:
	var new_view := not has_map or z != level or session != _session
	if session != _session:
		_tiles_key = -1
	if new_view or direction.length_squared() > 2:
		_adventurer.place(_foot(next))
		_eye = _adventurer.position
		_aim_pan = Vector2.ZERO
		_picked.clear()
		_own_hit.clear()
	elif direction != Vector2i.ZERO:
		_adventurer.step(_foot(next),direction)
	_session = session
	cell = next
	level = z
	has_map = true
	_light.update(state.get("environment",{}))
	_ambient.update(state,level)
	_ambient.update_projectiles(state.get("projectiles",[]),level,new_view)
	_palette = state.get("materials",{})
	var rows: Array = state.get("tiles",[])
	var key := hash([level,rows])
	if key != _tiles_key:
		_tiles_key = key
		_tiles.clear()
		_covered.clear()
		_below.clear()
		_route_tiles.clear()
		_fire_walls.clear()
		var upper := {}
		var lower := {}
		for row: Array in rows:
			if row.size() < 7:
				continue
			var point := Vector2i(int(row[0]),int(row[1]))
			var altitude := int(row[2])
			_route_tiles[Vector3i(point.x,point.y,altitude)] = row
			if altitude == level:
				_tiles[point] = row
				if row[3] in SOLID:
					_fire_walls[point] = true
			elif altitude > level:
				if altitude == level+1:
					upper[point] = row
				if row[3] in ROOF_SURFACES and row[4] != "TREE":
					_covered[point] = true
			elif altitude == level-1:
				lower[point] = row
				if row[3] not in EMPTY and row[3] not in SOLID:
					_below[point] = row
		_ramp_layout = _map_ramps(_tiles,upper)
		_lower_ramp_layout = _map_ramps(lower,_tiles)
		_collect_occluders()
		_index_rock_ground()
		_index_meadow_edges()
	_sounds.clear()
	for cue: Dictionary in state.get("sounds",[]):
		var heard_at: Array = cue.get("pos",[])
		if heard_at.size() == 3 and int(heard_at[2]) == level:
			_sounds[Vector2i(int(heard_at[0]),int(heard_at[1]))] = cue
	_player = state.get("player",[])
	if _player.size()>7:
		_adventurer.observe_action(_player[7].get("motion",{}))
	_entities = []
	_lower_units.clear()
	_items_by_cell.clear()
	_fixtures_by_cell.clear()
	_building_floor.clear()
	_pile_surfaces.clear()
	_occupied.clear()
	var strides := {}
	var fire_barriers := _fire_walls.duplicate()
	for row: Array in state.get("entities",[]):
		if row.size() < 8:
			continue
		var altitude := int(row[4])
		if row[0] == "unit":
			_occupied[Vector3i(int(row[2]),int(row[3]),altitude)] = true
			if altitude == level-1 and _shows_below(_entity_cell(row)):
				_lower_units.append(row)
		if altitude != level:
			continue
		_entities.append(row)
		_index_object(row)
		if row[0]=="fixture":
			for point: Array in row[7].get("footprint",[]):
				if point.size()==2:
					_building_floor[Vector2i(int(point[0]),int(point[1]))] = row
		if row[0]=="fixture" and row[6]=="DOOR" and row[7].get("closed",false):
			fire_barriers[_entity_cell(row)] = true
		if row[0] == "unit":
			var target := _entity_cell(row)
			var id := int(row[1])
			var previous: Dictionary = _unit_strides.get(id,{}) if not new_view else {}
			var stride: Stride = previous.get("stride")
			if stride == null:
				stride = Stride.new()
				stride.place(_foot(target))
			else:
				var change: Vector2i = target-previous.cell
				if change.length_squared() > 2:
					stride.place(_foot(target))
				elif change != Vector2i.ZERO:
					stride.step(_foot(target),change)
			stride.observe_action(row[7].get("motion",{}))
			strides[id] = {"stride":stride,"cell":target}
	_unit_strides = strides
	_fire.sync(_tiles,state.get("fire_flows",[]),fire_barriers,level,_tiles_key,new_view)
	_update_shelter_openings(fire_barriers)
	for tile: Vector2i in _items_by_cell:
		for entry: Array in items_at(tile):
			if entry[0]=="item" and entry[6] in DISPLAY_SURFACES:
				_pile_surfaces[tile] = entry
				break
		for fixture: Array in _fixtures_by_cell.get(tile,[]):
			if fixture[6] in DISPLAY_SURFACES:
				_pile_surfaces[tile] = fixture
				break

func _process(delta: float) -> void:
	if has_map:
		_light.advance(delta)
		_fire.advance(delta)
		_ambient.clock += delta
		_adventurer.advance(delta)
		_eye = _eye.lerp(_adventurer.position+_aim_pan,1.0-exp(-delta*13.0))
		for entry in _unit_strides.values():
			entry.stride.advance(delta)
	queue_redraw()

func screen_point(point: Vector2i) -> Vector2:
	return _foot(point) + (_map_size*.5-_eye).round()

func follow_aim(point: Vector2i) -> void:
	var center := _adventurer.position+_aim_pan
	var offset := _foot(point)-center
	var available := (_map_size*.5-GRID).max(Vector2.ZERO)
	_aim_pan += offset-offset.clamp(-available,available)

func reset_aim_camera() -> void:
	_aim_pan = Vector2.ZERO

func unit_at(point: Vector2i) -> Array:
	for row: Array in _entities:
		if row[0]=="unit" and _entity_cell(row)==point:
			return row
	return []

func _foot(point: Vector2i) -> Vector2:
	return Vector2(point)*GRID + Vector2(16,20)

func _entity_cell(row: Array) -> Vector2i:
	return Vector2i(int(row[2]),int(row[3]))

func map_point(screen: Vector2) -> Vector2i:
	var p := screen-(_map_size*.5-_eye).round()
	return Vector2i(floori(p.x/GRID.x),floori(p.y/GRID.y))

func pick(screen: Vector2, include_player := false, include_lower := false) -> Dictionary:
	if include_player and not _own_hit.is_empty() and _own_hit.rect.has_point(screen):
		return _own_hit
	for i in range(_picked.size()-1,-1,-1):
		var hit := _picked[i]
		if hit.rect.has_point(screen) and (int(hit.row[4])==level or (include_lower and _shows_below(map_point(screen)))):
			return hit
	return {}

func closed_door(point: Vector2i) -> bool:
	for row: Array in _entities:
		if row[0] == "fixture" and row[6] == "DOOR" and _entity_cell(row) == point:
			return row[7].get("closed",false)
	return false

func targetable(point: Vector2i) -> bool:
	return _tiles.has(point) and _tiles[point][3] not in EMPTY

func sound_name(screen: Vector2) -> String:
	var cue: Dictionary = _sounds.get(map_point(screen),{})
	return str(SOUND_NAMES.get(cue.get("kind",""),"听到动静")) if not cue.is_empty() else ""

func track_name(point: Vector2i) -> String:
	return _ambient.track_name(point)

func track_count() -> int:
	return _ambient.tracks.size()

func terrain_name(point: Vector2i) -> String:
	var row: Array = _tiles.get(point,[])
	if row.is_empty():
		return ""
	var shape := str(row[3])
	match row[4]:
		"FIRE": return "燃烧的地面" if shape=="FLOOR" else "燃烧的树木"
		"CAMPFIRE": return "篝火"
		"ASHES": return "灰烬"
	if _fire.burning(point):
		return "火焰"
	if int(row[5])>0 and shape in EMPTY:
		return "岩浆" if int(row[6]) else "水面"
	var caption := str(TERRAIN_NAMES.get(shape,""))
	if caption.is_empty():
		return ""
	if shape=="RAMP_TOP":
		# Air at the top does not carry the ramp's material.
		row = _below.get(point,row)
	var category := str(row[4])
	if shape=="FLOOR" and GROUND_NAMES.has(category):
		return GROUND_NAMES[category]
	if category=="TREE":
		return "树干" if shape=="WALL" else caption
	var key := str(row[7]) if row.size()>7 else ""
	var material: Dictionary = _palette.get(key,{})
	var label := str(material.get("name",""))
	if category=="CONSTRUCTION" and (key=="0:-1" or label=="rock"):
		return "岩石方块"+caption
	if not label.is_empty():
		return "%s · %s" % [label,caption]
	match category:
		"CONSTRUCTION": return "建造"+caption
		"STONE","MINERAL": return "岩石"+caption
		"WOOD": return "木质"+caption
		"SOIL","MUD": return "泥土"+caption
		"GRASS_LIGHT","GRASS_DARK","GRASS_DRY","GRASS_DEAD": return "草地"+caption
	return caption

func distance(point: Vector2i) -> int:
	var offset := (point-cell).abs()
	return maxi(offset.x,offset.y)

func _shows_below(point: Vector2i) -> bool:
	var above: Array = _tiles.get(point,[])
	return _below.has(point) and (above.is_empty() or (above[3] in EMPTY and int(above[5])==0))

func player_position() -> Vector3i:
	return Vector3i(cell.x,cell.y,player_level)

func _walkable_at(point: Vector3i) -> bool:
	var row: Array = _route_tiles.get(point,[])
	return not row.is_empty() and row[3] not in EMPTY and row[3] not in SOLID and not _occupied.has(point) and int(row[5]) < 4

func walkable(point: Vector2i) -> bool:
	return _walkable_at(Vector3i(point.x,point.y,level))

func walk_destination(point: Vector2i) -> Vector3i:
	return Vector3i(point.x,point.y,level-1 if _shows_below(point) else level)

func _shape(point: Vector3i) -> String:
	var row: Array = _route_tiles.get(point,[])
	return "" if row.is_empty() else str(row[3])

func _has_ramp_exit(low: Vector3i) -> bool:
	if _shape(low) != "RAMP" or _shape(low+Vector3i(0,0,1)) != "RAMP_TOP":
		return false
	for offset: Vector2i in STEPS:
		if _shape(low+Vector3i(offset.x,offset.y,0)) in ["WALL","FORTIFICATION"]:
			return true
	return false

func _step_destination(from: Vector3i, offset: Vector2i) -> Vector3i:
	var flat := from+Vector3i(offset.x,offset.y,0)
	if _walkable_at(flat):
		if offset.x == 0 or offset.y == 0 or (_walkable_at(from+Vector3i(offset.x,0,0)) and _walkable_at(from+Vector3i(0,offset.y,0))):
			return flat
		return from
	if _shape(flat) == "RAMP_TOP":
		var down := flat-Vector3i(0,0,1)
		if _walkable_at(down) and _has_ramp_exit(down):
			return down
	var up := flat+Vector3i(0,0,1)
	if _shape(flat) in ["WALL","FORTIFICATION"] and _has_ramp_exit(from) and _walkable_at(up):
		return up
	return from

func _stair_destination(from: Vector3i, up: bool) -> Vector3i:
	var next := from+Vector3i(0,0,1 if up else -1)
	var lower := from if up else next
	var upper := next if up else from
	if _walkable_at(next) and _shape(lower) in ["STAIR_UP","STAIR_UPDOWN"] and _shape(upper) in ["STAIR_DOWN","STAIR_UPDOWN"]:
		return next
	return from

func can_route_step(from: Vector3i, to: Vector3i) -> bool:
	var offset := Vector2i(to.x-from.x,to.y-from.y)
	if offset == Vector2i.ZERO:
		return absi(to.z-from.z)==1 and _stair_destination(from,to.z>from.z)==to
	return offset in STEPS and _step_destination(from,offset)==to

func route_to(goals: Array[Vector3i]) -> Array[Vector3i]:
	var origin := player_position()
	var next: Array[Vector3i] = [origin]
	var visited := {origin:origin}
	var index := 0
	while index < next.size():
		var from := next[index]
		index += 1
		if from in goals:
			var route: Array[Vector3i] = []
			while from != origin:
				route.push_front(from)
				from = visited[from]
			return route
		var neighbors: Array[Vector3i] = [_stair_destination(from,true),_stair_destination(from,false)]
		for step: Vector2i in STEPS:
			neighbors.append(_step_destination(from,step))
		for to in neighbors:
			if visited.has(to):
				continue
			visited[to] = from
			next.append(to)
	return []

func visible_choices() -> Array:
	return _entities

func _index_object(row: Array) -> void:
	if row[0] not in ["item","display","fixture"]:
		return
	var tile := _entity_cell(row)
	var index := _fixtures_by_cell if row[0]=="fixture" else _items_by_cell
	if not index.has(tile):
		index[tile] = []
	# Prefer a visible item on the furniture when a tile has both types.
	if row[0]=="display" and not index[tile].is_empty() and index[tile][0][0]=="item":
		index[tile].push_front(row)
	else:
		index[tile].append(row)

func items_at(tile: Vector2i) -> Array:
	return _items_by_cell.get(tile,[])

func has_item_pile(tile: Vector2i) -> bool:
	return items_at(tile).size()>1 or (not items_at(tile).is_empty() and not _fixtures_by_cell.get(tile,[]).is_empty())

func stack_quantity(tile: Vector2i) -> int:
	var total := 0
	for row: Array in items_at(tile):
		total += maxi(1,int(row[7].get("quantity",1)))
	return total

func _pile_representative(tile: Vector2i) -> Array:
	for entry: Array in items_at(tile):
		if entry[6] not in DISPLAY_SURFACES:
			return entry
	return items_at(tile)[0]

func name_candidates() -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	for paint in _paints:
		if paint.has("row") and paint.order != 4 and distance(paint.tile)<=7:
			candidates.append(paint)
	candidates.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		var a_distance := distance(a.tile)
		var b_distance := distance(b.tile)
		if a_distance!=b_distance:
			return a_distance<b_distance
		return int(a.row[1])<int(b.row[1]))
	return candidates

func name_obstacles() -> Array[Rect2]:
	var bodies: Array[Rect2] = []
	for paint in _paints:
		if paint.order not in [2,4]:
			continue
		var bounds: Rect2 = paint.bounds
		var body := Rect2(7,3,16,33) if paint.person else art.prop_bounds(paint.texture)
		body.position += bounds.position
		bodies.append(body)
	return bodies

func _tile_style(row: Array) -> Array:
	var key := str(row[4])
	var tint := Color("#8b8274")
	var kind := "stone"
	match key:
		"WOOD":
			kind = "wood"
			tint = Color("#a07d5a")
		"GRASS_LIGHT","GRASS_DARK","PLANT","TREE":
			kind = "grass"
			tint = GRASS_TINT if key in ["GRASS_LIGHT","PLANT"] else Color("#859663")
		"SOIL","MUD","SAND":
			kind = "dirt"
			tint = Color("#9a7a55")
		"CONSTRUCTION":
			kind = "paving"
		"GRASS_DRY","GRASS_DEAD":
			kind = "grass"
			tint = Color("#9b8854")
		"FROZEN_LIQUID":
			tint = Color("#90afb3")
		"FIRE", "CAMPFIRE":
			kind = "scorch"
			tint = Color("#6a5749")
		"ASHES":
			kind = "ashes"
			tint = Color("#77716a")
	if key == "CONSTRUCTION" and row.size() > 7 and _palette.get(str(row[7]),{}).get("family") == "wood":
		kind = "wood"
		tint = Color("#9c7555")
	if str(row[3]).begins_with("STAIR"):
		kind = "stairs"
	return [kind,_color_key(row[7] if row.size()>7 else "",tint)]

func _index_meadow_edges() -> void:
	_meadow_edges.clear()
	for tile: Vector2i in _tiles:
		var row: Array = _tiles[tile]
		if row[3] != "FLOOR" or row[4] not in ["SOIL","MUD","SAND"] or int(row[5]) > 0 or _sheltered(tile):
			continue
		var borders := 0
		for i in 4:
			var neighbor: Vector2i = tile+STEPS[i]
			var grass: Array = _tiles.get(neighbor,[])
			if not grass.is_empty() and grass[3] == "FLOOR" and grass[4] in ["GRASS_LIGHT","GRASS_DARK"] and int(grass[5]) == 0 and not _sheltered(neighbor):
				borders |= 1 << i
		if borders:
			_meadow_edges[tile] = borders

func _index_rock_ground() -> void:
	_rock_ground.clear()
	for tile: Vector2i in _tiles:
		var row: Array = _tiles[tile]
		if row[3] not in ["BOULDER","FLOOR"] or row[4] not in ["STONE","MINERAL"]:
			continue
		for step: Vector2i in STEPS:
			var neighbor: Array = _tiles.get(tile+step,[])
			if not neighbor.is_empty() and neighbor[3]=="FLOOR" and str(neighbor[4]).begins_with("GRASS"):
				_rock_ground[tile] = neighbor
				break

func _outcrop_links(tile: Vector2i, material: String) -> int:
	var links := 0
	for edge in 4:
		var next: Vector2i = tile+STEPS[edge]
		if not _rock_ground.has(next):
			continue
		var row: Array = _tiles[next]
		if row[3]=="FLOOR" and str(row[7] if row.size()>7 else row[4])==material:
			links |= 1<<edge
	return links

func _map_ramps(floor: Dictionary, above: Dictionary) -> Dictionary:
	var ramps := {}
	var rise := {}
	var queue: Array[Vector2i] = []
	for point: Vector2i in floor:
		if floor[point][3] != "RAMP":
			continue
		ramps[point] = true
		var best := 0
		for i in 4:
			var side: Vector2i = STEPS[i]
			var high: Array = above.get(point+side,[])
			if high.is_empty() or high[3] in EMPTY or high[3] in SOLID:
				continue
			var support: Array = floor.get(point+side,[])
			var score := 2 if not support.is_empty() and support[3] in SOLID else 1
			if score>best:
				best = score
				rise[point] = side
		if best>0:
			queue.append(point)
	# Carry the visible crest through the interior of a wide slope.
	var index := 0
	while index<queue.size():
		var from: Vector2i = queue[index]
		index += 1
		for i in 4:
			var next: Vector2i = from+STEPS[i]
			if ramps.has(next) and not rise.has(next):
				rise[next] = rise[from]
				queue.append(next)
	var layout := {}
	for point: Vector2i in ramps:
		var direction: Vector2i = rise.get(point,Vector2i.ZERO)
		var bank := Vector2i(-direction.y,direction.x)
		var joins := 0
		var edges := [-bank,bank,direction,-direction]
		for i in 4:
			if direction!=Vector2i.ZERO and rise.get(point+edges[i],Vector2i.ZERO)==direction:
				joins |= 1 << i
		layout[point] = [direction,joins]
	return layout

func _ground_texture(kind: String, variant: int, ramp_layout: Dictionary, tile: Vector2i) -> Texture2D:
	if ramp_layout.has(tile):
		var slope: Array = ramp_layout[tile]
		return art.ramp(kind,variant,slope[0],slope[1])
	return art.tile(kind,variant)

func _color_key(key: Variant, fallback: Color, weight := .25) -> Color:
	var channels: Array = _palette.get(str(key),{}).get("color",[])
	if channels.size() == 3:
		var max_channel := maxf(channels[0],maxf(channels[1],channels[2]))
		var divisor := 255.0 if max_channel > 1.0 else 1.0
		return fallback.lerp(Color(channels[0]/divisor,channels[1]/divisor,channels[2]/divisor),weight)
	return fallback

func _wall_links(tile: Vector2i) -> int:
	var links := 0
	for i in 4:
		var near: Array = _tiles.get(tile+STEPS[i],[])
		if not near.is_empty() and near[3] in SOLID and near[4] != "TREE":
			links |= 1 << i
	return links

func _wall_kind(row: Array, ground: String) -> String:
	if ground=="wood":
		return "wood"
	if row[4] in ["SOIL","MUD","SAND"]:
		return "earth"
	var finish := str(row[9]) if row.size()>9 else ""
	if row[4] in ["STONE","MINERAL","LAVA_STONE","FEATURE"] and finish not in ["SMOOTH","ENGRAVED"]:
		return "rock"
	return "masonry"

func _draw_building_floor(tile: Vector2i, area: Rect2, light: Color, variant: int) -> void:
	var row: Array = _building_floor[tile]
	var material: String = str(row[7].get("material",""))
	var family: String = _palette.get(material,{}).get("family","")
	var wooden: bool = row[6]=="WORKSHOP" and family not in ["stone","metal"]
	var tint := _color_key(material,Color("#827057") if wooden else Color("#79756c"),.24)
	draw_texture_rect(art.tile("wood" if wooden else "paving",variant),area,false,tint*light)
	for edge: Vector2i in STEPS.slice(0,4):
		if _building_floor.get(tile+edge,[])==row:
			continue
		var start := area.position+Vector2(30 if edge.x>0 else 0,22 if edge.y>0 else 0)
		var span := Vector2(32,2) if edge.y!=0 else Vector2(2,24)
		draw_rect(Rect2(start,span),Color(tint.darkened(.36)*light,.78))

func _collect_occluders() -> void:
	_occluders.clear()
	_wall_edges.clear()
	for tile: Vector2i in _tiles:
		if _tiles[tile][3] in SOLID:
			continue
		var contact := 0
		for i in 4:
			var adjacent: Array = _tiles.get(tile+STEPS[i],[])
			if not adjacent.is_empty() and adjacent[3] in SOLID and adjacent[4] != "TREE":
				contact |= 1 << i
		if contact != 0:
			_wall_edges[tile] = contact
		if _sheltered(tile):
			continue
		var walls := 0
		var trees := 0
		for y in range(-1,2):
			for x in range(-1,2):
				var neighbor: Array = _tiles.get(tile+Vector2i(x,y),[])
				if neighbor.is_empty() or neighbor[3] not in SOLID:
					continue
				var bit := 1 << (x+1+(y+1)*3)
				if neighbor[4] != "TREE":
					walls |= bit
				elif neighbor[3] in ["WALL","TREE_TRUNK","TRUNK_BRANCH"]:
					trees |= bit
		if walls != 0 or trees != 0:
			_occluders[tile] = Vector2i(walls,trees)

func _sheltered(tile: Vector2i) -> bool:
	if _covered.has(tile):
		return true
	var row: Array = _tiles.get(tile,[])
	return row.size()>8 and not bool(row[8])

func _update_shelter_openings(barriers: Dictionary) -> void:
	var key := hash([_tiles_key,barriers])
	if key == _sky_key:
		return
	_sky_key = key
	_sky_exposure.clear()
	var edge: Array[Vector2i] = []
	for tile: Vector2i in _tiles:
		if not barriers.has(tile) and not _sheltered(tile) and _tiles[tile][3] not in EMPTY:
			edge.append(tile)
	for strength in [.57,.36,.18]:
		var inside_edge: Array[Vector2i] = []
		for tile in edge:
			for i in 4:
				var neighbor: Vector2i = tile+STEPS[i]
				if not _tiles.has(neighbor) or barriers.has(neighbor) or _sky_exposure.has(neighbor):
					continue
				if _sheltered(neighbor) and _tiles[neighbor][3] not in EMPTY:
					_sky_exposure[neighbor] = strength
					inside_edge.append(neighbor)
		edge = inside_edge

func _sprite_light(tile: Vector2i, at: Vector2) -> Color:
	if _sheltered(tile):
		return _fire.tint(tile,_light.shelter_light(_sky_exposure.get(tile,0.0)))
	var world := at-(_map_size*.5-_eye).round()
	var ambient := _light.outside.lerp(_light.outside*Light.CLOUD_SHADE,_light.shade_under_cloud(world))
	if _light.sun_strength>.01 and _occluders.has(tile):
		var occluders: Vector2i = _occluders[tile]
		var local := (at-screen_point(tile)+Vector2(16,17)).clamp(Vector2.ZERO,GRID-Vector2.ONE)
		var shadow := _light.cast_opacity(local,occluders.x,occluders.y)*_light.sun_strength
		ambient = ambient.lerp(ambient*Color("#777e93"),shadow)
	return _fire.tint(tile,ambient)

func _draw() -> void:
	_map_size = get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO,_map_size),Color("#17191b"))
	_picked.clear()
	_own_hit.clear()
	if not has_map:
		return
	_paints.clear()
	var margin := Rect2(Vector2(-44,-47),_map_size+Vector2(88,98))
	for tile: Vector2i in _below:
		var foot := screen_point(tile)
		if not margin.has_point(foot) or not _shows_below(tile):
			continue
		var style := _tile_style(_below[tile])
		var color: Color = style[1]
		var inset := Rect2(foot-Vector2(16,20),GRID)
		var variant := posmod(tile.x*17+tile.y*13,11)
		var shading := .27 if _lower_ramp_layout.has(tile) else .53
		draw_texture_rect(_ground_texture(style[0],variant,_lower_ramp_layout,tile),inset,false,
			color.lerp(Color("#354044"),shading).darkened(.16))
	for row: Array in _lower_units:
		var tile := _entity_cell(row)
		var foot := screen_point(tile)+Vector2(0,2)
		if margin.has_point(foot):
			_prepare_actor_or_object(row,tile,foot,null,2)
	for paint in _paints:
		_draw_actor_or_object(paint)
	_paints.clear()
	for tile: Vector2i in _tiles:
		var foot := screen_point(tile)
		if not margin.has_point(foot):
			continue
		var r: Array = _tiles[tile]
		if r[3] in EMPTY and int(r[5]) == 0:
			continue
		var surface := Rect2(foot-Vector2(16,20),GRID)
		var texture: Array = _tile_style(r)
		var variant := posmod(tile.x*37+tile.y*53+tile.x*tile.y*11,11)
		var tone: Color = texture[1]
		if texture[0] != "grass":
			tone = tone.lerp(Color("#92836b"),.055*(1.0+sin(tile.x*.78+tile.y*.52)))
		var sheltered := _sheltered(tile)
		var light := _light.shelter_light(_sky_exposure.get(tile,0.0)) if sheltered else _light.outside
		if r[3] in SOLID and r[4]!="FIRE":
			var tree: bool = r[4] == "TREE"
			if tree:
				var trunk: bool = r[3] in ["WALL","TREE_TRUNK","TRUNK_BRANCH"]
				if trunk:
					_paints.append({"at":foot,"tile":tile,"color":Color.WHITE.lerp(tone,.33)*_sprite_light(tile,foot),
						"texture":art.prop("TREE",Color.WHITE,"",variant%5),"order":0})
			else:
				var links := _wall_links(tile)
				_paints.append({"at":foot,"tile":tile,"color":tone.lightened(.20)*_sprite_light(tile,foot),
					"texture":art.wall(_wall_kind(r,texture[0]),variant,links,r[3]=="FORTIFICATION"),"order":0,
					"wall_height":24 if (links & Art.WALL_SOUTH) else 39})
		var ground_kind: String = texture[0]
		var ground_tone := tone
		if _rock_ground.has(tile):
			var backdrop := _tile_style(_rock_ground[tile])
			ground_kind = backdrop[0]
			ground_tone = backdrop[1]
		elif r[3]=="BOULDER":
			ground_kind = "dirt" if texture[0]=="dirt" else "stone"
		var grass_floor: bool = ground_kind == "grass" and r[3] in ["FLOOR","BOULDER","PEBBLES"]
		var borders: int = _meadow_edges.get(tile,0) if not _fire.burning(tile) else 0
		if grass_floor or borders:
			var source := Rect2(Vector2(tile)*GRID,GRID)
			var grass_tone := ground_tone if grass_floor else GRASS_TINT
			draw_texture_rect_region(art.meadow(),surface,source,grass_tone*light,false,false)
			if borders:
				draw_texture_rect(art.dirt_edge(variant,borders),surface,false,ground_tone*light)
		else:
			draw_texture_rect(_ground_texture(ground_kind,variant,_ramp_layout,tile),surface,false,ground_tone*light)
		if _building_floor.has(tile) and r[3] not in SOLID:
			_draw_building_floor(tile,surface,light,variant)
		if r[3]=="BOULDER":
			var rock_color := _color_key(r[7] if r.size()>7 else "",Color("#857462"),.22)
			_paints.append({"at":foot,"tile":tile,"color":_sprite_light(tile,foot),"boulder":true,
				"texture":art.prop("BOULDER",rock_color,"",variant%3),"order":0})
		elif _rock_ground.has(tile):
			var material := str(r[7] if r.size()>7 else r[4])
			var flat_color := _color_key(material,Color("#8d9b9f"),.14)
			draw_texture_rect(art.outcrop(variant,_outcrop_links(tile,material)),surface,false,flat_color*light)
		if int(r[5]) > 0 or r[3]=="BROOK_TOP":
			var fluid := Color("#a86252") if int(r[6]) else Color("#64949d")
			draw_texture_rect(art.tile("water",variant),surface,false,fluid.darkened(float(r[5])*.032)*light)
			_draw_shore(tile,surface.position,fluid*light)
			_ambient.draw_liquid(self,tile,surface,bool(r[6]),light)
		elif r[3]=="FLOOR" and r[4] in GRASS and not _building_floor.has(tile) and not _fire.burning(tile):
			_draw_meadow_cover(tile,surface,r[4],variant,light,sheltered)
		if r[3] not in SOLID:
			if not sheltered and _light.cloud_strength>.001:
				var source := Rect2(_light.cloud_source(Vector2(tile)*GRID),GRID/Light.CLOUD_SCALE)
				draw_texture_rect_region(_light.cloud_texture,surface,source,Color(Light.CLOUD_SHADE,_light.cloud_strength),false,false)
			_draw_ground_edges(tile,surface.position,ground_kind,variant)
			if _light.sun_strength>.01 and _occluders.has(tile):
				var occluders: Vector2i = _occluders[tile]
				var shadow := _light.ground_shadow(occluders.x,occluders.y)
				draw_texture_rect(shadow,surface,false,Color(Light.SHADOW,_light.sun_strength))
			if _wall_edges.has(tile):
				draw_texture_rect(_light.wall_contact(_wall_edges[tile]),surface,false,Color(Light.CONTACT,.69))
		_fire.draw_glow(self,tile,surface,light)
		if tracking:
			_ambient.draw_track(self,tile,foot)
	for row: Array in _entities:
		var fixed := _entity_cell(row)
		var above_surface: bool = row[0]=="display"
		if row[0] in ["item","display"]:
			var surface_entry: Array = _pile_surfaces.get(fixed,[])
			if row!=surface_entry and row!=_pile_representative(fixed):
				continue
			above_surface = above_surface or (not surface_entry.is_empty() and row!=surface_entry)
		var foot := screen_point(fixed)
		var stride: Stride
		if row[0]=="unit" and _unit_strides.has(int(row[1])):
			stride = _unit_strides[int(row[1])].stride
			foot = stride.position.round()+(_map_size*.5-_eye).round()
		if margin.has_point(foot):
			_prepare_actor_or_object(row,fixed,foot,stride,2 if row[0]=="unit" else (3 if above_surface else 1))
	if level==player_level and not _player.is_empty():
		_prepare_actor_or_object(_player,cell,_adventurer.position.round()+(_map_size*.5-_eye).round(),_adventurer,4)
	for paint in _paints:
		if paint.has("row") and paint.order != 3:
			_draw_shadow(paint)
		elif not paint.has("row") and not paint.has("wall_height"):
			var root: Vector2 = paint.at
			draw_texture_rect(_light.contact_texture(),Rect2(root-Vector2(15,1),Vector2(30,8)),
				false,Color(Light.CONTACT,.51))
	for point in path:
		var tile := Vector2i(point.x,point.y)
		var lower := point.z == level-1 and _shows_below(tile)
		var dot := screen_point(tile)-Vector2(0,6)
		if margin.has_point(dot) and (point.z==level or lower):
			draw_rect(Rect2(dot-Vector2(2,1),Vector2(4,2)),Color(Color("#a7c2c6") if lower else AMBER,.62))
	if aiming and cursor!=INVALID:
		var tint := Color("#a6d7e8") if targetable(cursor) and cursor!=cell else Color("#aba7a1")
		var box := _aim_box()
		draw_rect(box,Color(tint,.20))
	elif targetable(cursor) and (targeting or hovering.is_empty()):
		var tint := Color("#eaa16e") if targeting else AMBER
		var box := Rect2(screen_point(cursor)-Vector2(15,19),Vector2(30,22))
		draw_rect(box,Color(tint,.13))
		draw_rect(box,tint,false,1)
	for tile: Vector2i in _fire.sources:
		var foot := screen_point(tile)
		if margin.has_point(foot):
			_paints.append({"effect":true,"at":foot,"tile":tile,"order":0})
	_paints.sort_custom(_draw_before)
	for paint in _paints:
		if paint.has("effect"):
			_fire.draw_effect(self,paint.tile,paint.at)
		elif not paint.has("row"):
			_draw_obstacle(paint)
		else:
			_draw_actor_or_object(paint)
	_draw_sounds(margin)
	_ambient.draw_projectiles(self,screen_point(Vector2i.ZERO),GRID,margin)
	if _ambient.weather in ["Rain","Snow"]:
		for tile: Vector2i in _tiles:
			var foot := screen_point(tile)
			if margin.has_point(foot) and not _sheltered(tile):
				_ambient.draw_weather(self,tile,foot,int(_tiles[tile][5])>0)
	if aiming and cursor!=INVALID:
		_draw_aim_box()

func _aim_box() -> Rect2:
	return Rect2(screen_point(cursor)-Vector2(15,19),Vector2(30,22))

func _draw_aim_box() -> void:
	var box := _aim_box()
	var tint := Color("#bee8f3") if targetable(cursor) and cursor!=cell else Color("#aba7a1")
	draw_rect(box,Color("#15252cdd"),false,3.0)
	draw_rect(box,Color(tint,.58),false,1.0)
	for side: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]:
		var corner := box.get_center()+box.size*.5*side
		draw_line(corner,corner-Vector2(side.x*7,0),tint,2.0)
		draw_line(corner,corner-Vector2(0,side.y*6),tint,2.0)

func _draw_sounds(margin: Rect2) -> void:
	for tile: Vector2i in _sounds:
		var at := screen_point(tile)-Vector2(0,8)
		if not margin.has_point(at):
			continue
		var fill := Color("#ebe7d9") if _sounds[tile].get("recent",false) else Color("#a8ada8")
		var edge := Color("#232a29")
		var tip := at+Vector2(-2,3)
		draw_rect(Rect2(at-Vector2(6,3),Vector2(12,7)),edge)
		draw_rect(Rect2(at-Vector2(5,4),Vector2(10,9)),edge)
		draw_rect(Rect2(tip,Vector2(4,3)),edge)
		draw_rect(Rect2(at-Vector2(5,2),Vector2(10,5)),fill)
		draw_rect(Rect2(at-Vector2(4,3),Vector2(8,7)),fill)
		draw_rect(Rect2(tip+Vector2(1,0),Vector2(2,2)),fill)
		for x in [-3,0,3]:
			draw_rect(Rect2(at+Vector2(x,0),Vector2(1,1)),edge)

func _draw_meadow_cover(tile: Vector2i, surface: Rect2, ground: String, variant: int, light: Color, sheltered: bool) -> void:
	var growth := _meadow_growth.get_noise_2dv(Vector2(tile))
	var density := 1
	if growth < -.18:
		density = 0
	elif growth > .20:
		density = 2
	if not sheltered and ground in ["GRASS_LIGHT","GRASS_DARK"]:
		var bloom := _meadow_growth.get_noise_2dv(Vector2(tile+Vector2i(133,217)))
		if bloom > .22:
			draw_texture_rect(art.wildflowers(variant,bloom > .34),surface,false,light)
		elif bloom < -.25 and density > 0:
			draw_texture_rect(art.clover(variant),surface,false,light)
	var wind := sin(_ambient.clock*1.55+tile.x*.51+tile.y*.32)
	var sway := 0 if sheltered else roundi(wind)
	draw_texture_rect(art.grass_patch(ground,variant,sway,density),surface,false,light)

func _draw_ground_edges(tile: Vector2i, origin: Vector2, kind: String, variant: int) -> void:
	var north: Array = _tiles.get(tile+Vector2i.UP,[])
	if kind in ["stone","paving"] and not north.is_empty() and str(north[4]).begins_with("GRASS"):
		var moss := Color("#68724f")
		for x in [variant%4,9+variant,23+variant%5]:
			draw_rect(Rect2(origin+Vector2(x,0),Vector2(4,2)),moss)
			draw_rect(Rect2(origin+Vector2(x+1,2),Vector2(2,1)),Color(moss,.64))

func _draw_shore(tile: Vector2i, origin: Vector2, color: Color) -> void:
	var edge := color.lightened(.31)
	for side in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
		var neighbor: Array = _tiles.get(tile+side,[])
		if not neighbor.is_empty() and int(neighbor[5])>0:
			continue
		var start := origin+Vector2(31 if side.x>0 else 0,23 if side.y>0 else 0)
		var span := Vector2(32,1) if side.y!=0 else Vector2(1,24)
		draw_rect(Rect2(start,span),Color(edge,.55))

func _draw_before(a: Dictionary,b: Dictionary) -> bool:
	var y: float = a.at.y-b.at.y
	if absf(y) >= .01:
		return y < 0.0
	if a.order != b.order:
		return a.order < b.order
	return a.at.x < b.at.x

func _draw_obstacle(paint: Dictionary) -> void:
	var origin: Vector2 = paint.at
	var texture: Texture2D = paint.texture
	var area := Rect2(origin-Vector2(16,texture.get_height()-4),texture.get_size())
	var shade: Color = paint.color
	if paint.get("boulder",false):
		var silhouette := art.prop_bounds(texture)
		_picked.append({"rect":Rect2(area.position+silhouette.position,silhouette.size),"tile":paint.tile})
		draw_texture_rect(texture,area,false,shade)
		return
	var actor := _adventurer.position+(_map_size*.5-_eye).round()
	var offset := origin-actor
	if level==player_level and offset.y > 0.0:
		var exposure := (1.0-smoothstep(26.0,63.0,offset.y))*(1.0-smoothstep(16.0,54.0,absf(offset.x)))
		shade.a = lerpf(1.0,.34 if paint.has("wall_height") else .46,exposure)
	if shade.a >= .80:
		var occupied := Rect2(area.position,Vector2(area.size.x,float(paint.get("wall_height",area.size.y))))
		_picked.append({"rect":occupied,"tile":paint.tile})
	draw_texture_rect(texture,area,false,shade)

func _prepare_actor_or_object(row: Array,tile: Vector2i,foot: Vector2,stride: Stride,order: int) -> void:
	var anchor := foot
	var own := order==4
	var person: bool = own or (row[0]=="unit" and row[6]!="animal")
	var tex: Texture2D
	var half := Vector2(16,30)
	var data: Dictionary = row[7] if row.size() > 7 else {}
	if stride:
		foot += stride.action_offset()
	if person:
		var pose := stride.facing if stride else 0
		var step := stride.frame() if stride else 0
		tex = character_texture(row,own,pose,step)
		half = Vector2(15,37)
	else:
		var kind := "ANIMAL" if row[0]=="unit" else str(row[6])
		if kind == "DOOR" and not data.get("closed",false):
			half.x += 10 if int(data.get("turn",0))%2==0 else -12
		if order==3:
			foot.y -= 13
		var tone := _color_key(data.get("material",""),_prop_base(kind),.76)
		var subtype := str(data.get("species","")) if kind=="ANIMAL" else str(data.get("subtype",""))
		var variant := posmod(int(row[1]),9) if kind=="ANIMAL" else 0
		tex = art.prop(kind,tone,subtype,variant,bool(data.get("winged",false)))
	var bounds := Rect2((foot-half).round(),tex.get_size())
	var name_at := foot+Vector2(0,2)
	if not person:
		var silhouette := art.prop_bounds(tex)
		name_at = bounds.position+Vector2(silhouette.get_center().x,silhouette.end.y)
	_paints.append({"row":row,"at":anchor,"foot":foot,"tile":tile,"order":order,"texture":tex,
		"bounds":bounds,"person":person,"name_at":name_at,"stride":stride})
	if row[0] in ["item","display"] and row[6] not in DISPLAY_SURFACES and items_at(tile).size()>1:
		_paints.back()["caption"] = "物品堆 · %d 件" % stack_quantity(tile)

func _draw_shadow(paint: Dictionary) -> void:
	var tex: Texture2D = paint.texture
	var foot: Vector2 = paint.foot
	var bounds: Rect2 = paint.bounds
	var sprite := Rect2(4,3,22,35) if paint.person else art.prop_bounds(tex)
	var center := bounds.position+Vector2(sprite.get_center().x,sprite.end.y-1)
	center.y = minf(center.y,foot.y+3)
	var stride: Stride = paint.stride
	if stride and stride.motion=="jump":
		center.y -= stride.action_offset().y
	var width := clampf(sprite.size.x+4,8,30)
	var depth := 7.0 if paint.order in [2,4] else 5.0
	var sheltered := _sheltered(paint.tile)
	var force := .08 if sheltered else _light.sun_strength
	if force > .01:
		var x_axis := Vector2(.67,0)
		var direction := Vector2(6,4) if sheltered else _light.cast
		var y_axis := -direction/32.0
		var pivot := center-bounds.position
		draw_set_transform_matrix(Transform2D(x_axis,y_axis,center-x_axis*pivot.x-y_axis*pivot.y))
		draw_texture(tex,Vector2.ZERO,Color(Light.SHADOW,force*.76))
		draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_texture_rect(_light.contact_texture(),
		Rect2((center-Vector2(width,depth)*.5).round(),Vector2(width,depth)),false,Color(Light.CONTACT,.48))

func _draw_actor_or_object(paint: Dictionary) -> void:
	var row: Array = paint.row
	var foot: Vector2 = paint.foot
	var own: bool = paint.order==4
	var person: bool = paint.person
	var tex: Texture2D = paint.texture
	var bounds: Rect2 = paint.bounds
	if not row.is_empty():
		var hit := Rect2(3,1,24,36) if person else art.prop_bounds(tex).grow(3.0)
		hit.position += bounds.position
		var target := {"rect":hit,"row":row,"tile":paint.tile}
		if own:
			_own_hit = target
		else:
			_picked.append(target)
	if paint.order==3:
		draw_texture_rect(_light.contact_texture(),Rect2(foot-Vector2(7,0),Vector2(14,4)),false,Color(Light.CONTACT,.42))
	if own:
		draw_rect(Rect2(foot-Vector2(9,-3),Vector2(18,1)),Color("#d4c087b6"))
	var lower := int(row[4]) < level
	var shade := _sprite_light(paint.tile,foot)
	if lower:
		shade *= Color("#a6bcc4")
	draw_texture_rect(tex,bounds,false,shade)
	var stride: Stride = paint.stride
	if stride and stride.motion_time<.28:
		_draw_action_effect(stride,foot)
	if not own and not hovering.is_empty() and hovering[0]==row[0] and hovering[1]==row[1]:
		draw_texture_rect(art.highlight(tex),bounds,false,Color(1.0,1.0,1.0,.34))

func _draw_action_effect(stride: Stride, foot: Vector2) -> void:
	var progress := clampf(stride.motion_time/.28,0.0,1.0)
	var direction := stride.motion_direction
	var shoulder := (foot-Vector2(0,15)).round()
	var angle := direction.angle()
	if stride.motion=="attack":
		var fade := sin(progress*PI)
		var end := angle+lerpf(-.55,.85,progress)
		if stride.motion_armed:
			draw_arc(shoulder,13.0,end-1.05,end,7,Color("#d5b581",fade*.72),3.0)
			draw_arc(shoulder,14.0,end-.68,end,6,Color("#fff2c9",fade*.87),1.0)
		else:
			var reach := direction*(5.0+9.0*progress)
			draw_line((shoulder+reach-direction*4.0).round(),(shoulder+reach).round(),Color("#dfceb5",fade*.72),1.0)
	elif stride.motion in ["block","parry"]:
		var at := (shoulder+direction*10.0).round()
		draw_arc(at,8.0,angle-.82,angle+.82,7,Color("#b6d2e2",(1.0-progress)*.88),1.0)

func character_texture(row: Array, own: bool, pose: int, step: int, portrait := false) -> Texture2D:
	var data: Dictionary = row[7] if row.size() > 7 else {}
	var gear: Dictionary = data.get("gear",{})
	var index := int(row[1]) if row.size()>1 else 0
	var cloth: Color = Color("#5f8079") if own else CLOTH[posmod(index,CLOTH.size())]
	var armor: Dictionary = gear.get("ARMOR",{})
	var plate := _color_key(armor.get("material",""),cloth.lightened(.19),.77)
	var weapon: Dictionary = gear.get("WEAPON",{})
	var look := {"variant":posmod(index,77),"plated":_is_metal(armor),"armored":not armor.is_empty(),
		"weapon":str(weapon.get("subtype","")),"metal":_color_key(weapon.get("material",""),Color("#b4bdba"),.80),
		"left":weapon.get("hand","")=="left","metal_helmet":_is_metal(gear.get("HELM",{})),
		"greaves":_is_metal(gear.get("PANTS",{}))}
	for slot in WORN_ART:
		if gear.has(slot):
			look[WORN_ART[slot]] = _color_key(gear[slot].get("material",""),Color("#9a7859"),.81)
	var gloves: Dictionary = data.get("gloves",{})
	for hand in ["left","right"]:
		var glove: Dictionary = gloves.get(hand,gear.get("GLOVES",{}) if gloves.is_empty() else {})
		if not glove.is_empty():
			look[hand+"_glove"] = _color_key(glove.get("material",""),Color("#827e72"),.73)
	look["left_shield"] = gear.get("SHIELD",{}).get("hand","left")=="left"
	for held in data.get("held",[]):
		if held.get("kind","") not in ["WEAPON","SHIELD"] and held.get("hand","") in ["left","right"]:
			look[held.hand+"_item"] = [str(held.kind),_color_key(held.get("material",""),Color("#a27c54"),.76)]
	if portrait:
		for key in ["right_item","left_item","shield"]:
			look.erase(key)
	return art.person(str(data.get("species","DWARF" if row.is_empty() else "HUMAN")),
		[cloth,plate],pose,step,gear.has("HELM"),gear.has("WEAPON") and not portrait,look)

func _is_metal(item: Dictionary) -> bool:
	return _palette.get(str(item.get("material","")),{}).get("family","")=="metal"

static func _prop_base(kind: String) -> Color:
	match kind:
		"COIN": return Color("#c49349")
		"WEAPON","AMMO","TOOL","HELM","ARMOR","GRATE": return Color("#9aabb0")
		"SLAB","STATUE","BOULDER","ROCK","WELL","FURNACE","SUPPORT": return Color("#aaa396")
		"WINDOW": return Color("#879b92")
		"BARS","LEVER": return Color("#777d77")
		"GEM","SMALLGEM": return Color("#758fa0")
		"PLANT","SEEDS": return Color("#8f995f")
		"PLANT_GROWTH","FOOD","MEAT","FISH","FISH_RAW": return Color("#b77e5b")
		"BOOK","SCROLL": return Color("#786857")
		"GOBLET": return Color("#bc9b70")
		_: return Color("#a07551")
