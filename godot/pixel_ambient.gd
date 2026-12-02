extends RefCounted

const DIRS := {"north":Vector2.UP,"northeast":Vector2(1,-1),"east":Vector2.RIGHT,
	"southeast":Vector2.ONE,"south":Vector2.DOWN,"southwest":Vector2(-1,1),
	"west":Vector2.LEFT,"northwest":Vector2(-1,-1)}
const NAMES := {"north":"北","northeast":"东北","east":"东","southeast":"东南",
	"south":"南","southwest":"西南","west":"西","northwest":"西北"}
const PROJECTILE_BLEND := .11
var weather := ""
var tracks := {}
var clock := 0.0
var projectiles := {}

func update(state: Dictionary, level: int) -> void:
	weather = str(state.get("environment",{}).get("weather",""))
	tracks.clear()
	for row: Dictionary in state.get("tracks",[]):
		var pos: Array = row.get("pos",[])
		if pos.size()==3 and int(pos[2])==level:
			tracks[Vector2i(int(pos[0]),int(pos[1]))] = row

func track_name(tile: Vector2i) -> String:
	var row: Dictionary = tracks.get(tile,{})
	if row.is_empty():
		return ""
	var direction := str(NAMES.get(str(row.get("direction","")).to_lower(),""))
	var title := "自己的痕迹" if row.get("own",false) else str(row.get("label","痕迹"))
	return title if direction.is_empty() else title+" · 朝"+direction

func update_projectiles(rows: Array, level: int, reset := false) -> void:
	if reset:
		projectiles.clear()
	var present := {}
	for row: Array in rows:
		if row.size()<7 or int(row[3])!=level:
			continue
		var id := int(row[0])
		present[id] = true
		var cell := Vector2(row[1],row[2])
		var previous: Dictionary = projectiles.get(id,{})
		var direction := Vector2(row[7],row[8]) if row.size()>=9 else Vector2.ZERO
		if previous.get("to")!=cell or previous.get("direction")!=direction or previous.has("ended"):
			var start := Vector2(row[4],row[5])
			if direction!=Vector2.ZERO and not previous.is_empty() and not previous.has("ended") \
				and Vector2(previous.direction).dot(direction)>.999:
				start = _projectile_position(previous)
			projectiles[id] = {"to":cell,"from":start,"kind":str(row[6]),"since":clock,"direction":direction}
	for id: int in projectiles.keys():
		var trail: Dictionary = projectiles[id]
		if not present.has(id):
			if not trail.has("ended"):
				trail.ended = clock
			elif clock-float(trail.ended)>.16:
				projectiles.erase(id)

func _projectile_position(trail: Dictionary) -> Vector2:
	var progress := clampf((clock-float(trail.since))/PROJECTILE_BLEND,0.0,1.0)
	return Vector2(trail.from).lerp(trail.to,progress)

func draw_projectiles(canvas: CanvasItem, offset: Vector2, grid: Vector2, margin: Rect2) -> void:
	for trail: Dictionary in projectiles.values():
		var from: Vector2 = trail.from * grid + offset
		var to: Vector2 = trail.to * grid + offset
		if not margin.has_point(to):
			continue
		var direction: Vector2 = trail.direction
		var vector := (to-from).normalized() if direction==Vector2.ZERO else (direction*grid).normalized()
		var point := (_projectile_position(trail)*grid+offset-Vector2(0,12.0)).round()
		var fade := 1.0-float(trail.has("ended"))*clampf((clock-float(trail.get("ended",clock)))/.16,0.0,1.0)
		match trail.kind:
			"ammo":
				canvas.draw_line(point-vector*16.0,point,Color("#e7bd80",fade*.50),1)
				canvas.draw_line(point-vector*6.0,point,Color("#fff3cf",fade),1)
				canvas.draw_rect(Rect2(point-Vector2.ONE,Vector2(2,2)),Color("#faf0d6",fade))
			"magic":
				canvas.draw_line(point-vector*17.0,point,Color("#f68a54",fade*.45),3)
				canvas.draw_rect(Rect2(point-Vector2(2,2),Vector2(5,5)),Color("#ffbe60",fade*.85))
				canvas.draw_rect(Rect2(point,Vector2(2,2)),Color("#fff1aa",fade))
			"unit":
				canvas.draw_line(point-vector*8.0,point,Color("#d8cebc",fade*.45),1)
			_:
				canvas.draw_line(point-vector*9.0,point,Color("#c9b7a1",fade*.48),1)
				canvas.draw_rect(Rect2(point-Vector2.ONE,Vector2(4,3)),Color("#aeaaa4",fade))

func draw_track(canvas: CanvasItem, tile: Vector2i, foot: Vector2) -> void:
	if not tracks.has(tile):
		return
	var row: Dictionary = tracks[tile]
	var tint := Color("#9bd0b6") if row.get("own",false) else Color("#efc584")
	tint.a = .91 if row.get("latest",false) else .67
	var direction: Vector2 = DIRS.get(str(row.get("direction","")).to_lower(),Vector2.ZERO)
	var at := foot-Vector2(0,7)
	var cross := Vector2(-direction.y,direction.x)*2.0
	var stride := direction*2.0
	if row.get("kind")=="ITEMT_ITEMST_ORIENT":
		canvas.draw_rect(Rect2((at+cross+stride).round(),Vector2(2,3)),tint)
		canvas.draw_rect(Rect2((at-cross-stride-Vector2(2,0)).round(),Vector2(2,3)),tint)
	else:
		canvas.draw_line(at-Vector2(3,1),at+Vector2(1,1),tint,1.0)
		canvas.draw_rect(Rect2(at+Vector2(3,-2),Vector2(2,1)),tint)
	if direction!=Vector2.ZERO:
		var tip := (at+direction*7.0).round()
		canvas.draw_line(tip,(tip-direction*3.0+cross).round(),tint,1.0)
		canvas.draw_line(tip,(tip-direction*3.0-cross).round(),tint,1.0)

func draw_weather(canvas: CanvasItem, tile: Vector2i, at: Vector2, liquid: bool) -> void:
	var seed := posmod(tile.x*43+tile.y*67+tile.x*tile.y*7,131)
	if weather=="Rain":
		if seed%4==0:
			var progress := fposmod(clock*2.9+float(seed)/131.0,1.0)
			var hit := at+Vector2(seed%19-9,seed%7-7)
			if progress<.76:
				var drop := (hit+Vector2(-7.0,-20.0)*(1.0-progress/.76)).round()
				canvas.draw_line(drop,drop+Vector2(-2,-6),Color("#b4cde2",.42),1.0)
			elif liquid:
				var ripple := (progress-.76)/.24
				canvas.draw_rect(Rect2((hit-Vector2(ripple*3,0)).round(),Vector2(1.0+ripple*6.0,1)),
					Color("#c5e3e9",.68*(1.0-ripple)))
	elif weather=="Snow" and seed%3==0:
		var drift := fposmod(clock*.49+float(seed)/131.0,1.0)
		var flake := (at+Vector2(sin(drift*4.0+seed)*4.0+seed%23-11,-23.0+drift*22.0)).round()
		canvas.draw_rect(Rect2(flake,Vector2.ONE if seed%5 else Vector2(2,2)),
			Color("#e7f1f5",sin(drift*PI)*.88))

func draw_liquid(canvas: CanvasItem, tile: Vector2i, area: Rect2, magma: bool, light: Color) -> void:
	var seed := posmod(tile.x*37+tile.y*31,19)
	for index in (2 if magma else 3):
		var phase := fposmod(clock*(.49 if magma else .69)+seed*.13+index*.31,1.0)
		var x := 3+posmod(seed*7+index*11,21)
		var y := 5+posmod(seed*3+index*5,15)
		var color := Color("#ffd07a" if magma else "#b5deea")*light
		color.a = sin(phase*PI)*(.57 if magma else .38)
		canvas.draw_rect(Rect2(area.position+Vector2(x+floorf(phase*3.0),y),Vector2(3+seed%3,1)),color)
