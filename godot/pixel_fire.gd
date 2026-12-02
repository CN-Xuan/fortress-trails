extends RefCounted

const Art = preload("res://pixel_art.gd")
const GRID := Vector2(32,24)
const HALO := Vector2(56,39)
const FLAME_RATE := 12.0
const FLAME_FRAMES := 12
const EMBER_TIME := .46
const AMBER := Color("#ffac49")
const BASES := {"FIRE":.91,"CAMPFIRE":.72}

var sources := {}
var _lights := {}
var _frames: Array[Texture2D] = []
var _halo: Texture2D
var _smoke: Texture2D
var _clock := 0.0
var _signature := 0

func sync(tiles: Dictionary, flows: Array, barriers: Dictionary, level: int, revision: int, reset: bool) -> void:
	var key := hash([revision,flows,barriers])
	if not reset and key == _signature:
		return
	_signature = key
	if reset:
		sources.clear()
	var next := {}
	for tile: Vector2i in tiles:
		var row: Array = tiles[tile]
		var material: String = row[4]
		if BASES.has(material):
			var kind := "campfire" if material=="CAMPFIRE" else ("ground" if row[3]=="FLOOR" else "tree")
			next[tile] = {"heat":float(BASES[material]),"smoke":.14,"kind":kind}
	for flow: Array in flows:
		if flow.size()<5 or int(flow[2])!=level:
			continue
		var tile := Vector2i(int(flow[0]),int(flow[1]))
		var strength := clampf(float(flow[4])/100.0,0.0,1.0)
		if strength <= .0:
			continue
		var entry: Dictionary = next.get(tile,{"heat":0.0,"smoke":0.0,"kind":"flow"})
		match str(flow[3]):
			"Smoke":
				entry.smoke = maxf(entry.smoke,sqrt(strength))
			"Fire","Dragonfire":
				entry.heat = maxf(entry.heat,lerpf(.51,1.0,strength))
			_:
				continue
		next[tile] = entry
	for tile: Vector2i in sources:
		if not next.has(tile) and not sources[tile].has("gone"):
			sources[tile]["gone"] = _clock
	for tile: Vector2i in next:
		var entry: Dictionary = next[tile]
		var previous: Dictionary = sources.get(tile,{})
		entry.born = previous.born if previous.get("heat",0.0)>0.0 and not previous.has("gone") else _clock
		entry.phase = float(posmod(tile.x*43+tile.y*67,97))/97.0
		sources[tile] = entry
	_build_lights(next,tiles,barriers)

func advance(delta: float) -> void:
	_clock += delta
	for tile: Vector2i in sources.keys():
		var entry: Dictionary = sources[tile]
		if entry.has("gone") and _clock-float(entry.gone)>=EMBER_TIME:
			sources.erase(tile)

func burning(tile: Vector2i) -> bool:
	var entry: Dictionary = sources.get(tile,{})
	return float(entry.get("heat",0.0))>0.0 and not entry.has("gone")

func _build_lights(active: Dictionary, tiles: Dictionary, barriers: Dictionary) -> void:
	_lights.clear()
	for tile: Vector2i in active:
		if float(active[tile].heat)<=0.0:
			continue
		for y in range(-2,3):
			for x in range(-2,3):
				var destination := tile+Vector2i(x,y)
				if not tiles.has(destination) or not _light_reaches(tile,destination,tiles,barriers):
					continue
				if not _lights.has(destination):
					_lights[destination] = []
				_lights[destination].append(tile)

func _light_reaches(from: Vector2i, to: Vector2i, tiles: Dictionary, barriers: Dictionary) -> bool:
	var offset := to-from
	var steps := maxi(abs(offset.x),abs(offset.y))
	var previous := from
	for i in range(1,steps+1):
		var cell := from+Vector2i((Vector2(offset)*float(i)/steps).round())
		if not tiles.has(cell):
			return false
		var step := cell-previous
		if step.x!=0 and step.y!=0 and barriers.has(previous+Vector2i(step.x,0)) and barriers.has(previous+Vector2i(0,step.y)):
			return false
		if cell!=to and barriers.has(cell):
			return false
		previous = cell
	return true

func _power(entry: Dictionary) -> float:
	var phase: float = _clock+entry.phase
	var noise := sin(phase*13.1)*.065+sin(phase*25.7)*.034
	var flash := 1.0-smoothstep(.0,.28,_clock-float(entry.born))
	return float(entry.heat)*(.88+noise+.18*flash)

func tint(tile: Vector2i, ambient: Color) -> Color:
	if not _lights.has(tile):
		return ambient
	var total := 0.0
	for source: Vector2i in _lights[tile]:
		var distance := (Vector2(tile-source)*GRID/HALO).length()
		total += _power(sources[source])*(1.0-smoothstep(.08,1.08,distance))
	return ambient.lerp(Color(1.24,.98,.70),minf(.65,total*.56))

func draw_glow(canvas: CanvasItem, tile: Vector2i, area: Rect2, ambient: Color) -> void:
	if not _lights.has(tile):
		return
	if _halo == null:
		_halo = _radial(HALO*2.0,1.0)
	for source: Vector2i in _lights[tile]:
		var center := area.position+GRID*.5+Vector2(source-tile)*GRID
		var bounds := Rect2(center-HALO,HALO*2.0)
		var clipped := area.intersection(bounds)
		if not clipped.has_area():
			continue
		var power := _power(sources[source])
		var strength := power*lerpf(.32,.16,ambient.get_luminance())
		var region := Rect2(clipped.position-bounds.position,clipped.size)
		canvas.draw_texture_rect_region(_halo,clipped,region,Color(AMBER,strength))

func draw_effect(canvas: CanvasItem, tile: Vector2i, foot: Vector2) -> void:
	var entry: Dictionary = sources[tile]
	var anchor := foot-Vector2(0,4)
	var heat: float = entry.heat
	var age: float = _clock-float(entry.born)
	var active := not entry.has("gone")
	var trailing := 1.0 if active else 1.0-clampf((_clock-float(entry.gone))/EMBER_TIME,0.0,1.0)
	var height := 29.0 if entry.kind=="tree" else 23.0
	if entry.kind=="campfire":
		height = 19.0
	if heat>0.0 and entry.kind=="campfire" and active:
		_draw_hearth(canvas,anchor)
	if float(entry.smoke)>.01:
		_draw_wisps(canvas,entry,anchor,height if heat>0.0 else 0.0,trailing)
	if heat<=0.0:
		return
	if active:
		var size := Vector2(25, height)*lerpf(.76,1.07,heat)
		if entry.kind=="campfire":
			size.x *= .77
		var flare := 1.0-smoothstep(.0,.22,age)
		size *= 1.0+.16*flare
		var frame := floori((_clock+float(entry.phase))*FLAME_RATE)
		canvas.draw_texture_rect(flame(frame),Rect2((anchor-Vector2(size.x*.5,size.y-2)).round(),size.round()),false)
	else:
		for offset in [Vector2(-5,1),Vector2(-1,2),Vector2(3,1)]:
			canvas.draw_rect(Rect2(anchor+offset,Vector2(2,1)),Color("#c76135",trailing*.85))
	_draw_embers(canvas,entry,anchor,height,trailing)

func _draw_hearth(canvas: CanvasItem, anchor: Vector2) -> void:
	# The grey stones and charred logs distinguish campfires from spreading fire.
	for offset in [Vector2(-8,0),Vector2(-6,3),Vector2(5,3),Vector2(7,0)]:
		canvas.draw_rect(Rect2(anchor+offset,Vector2(4,2)),Color("#605a50"))
		canvas.draw_rect(Rect2(anchor+offset,Vector2(3,1)),Color("#898071"))
	canvas.draw_line(anchor+Vector2(-6,0),anchor+Vector2(6,3),Color("#352121"),2.0)
	canvas.draw_line(anchor+Vector2(-6,3),anchor+Vector2(5,0),Color("#583524"),2.0)

func _draw_wisps(canvas: CanvasItem, entry: Dictionary, anchor: Vector2, height: float, trailing: float) -> void:
	if _smoke == null:
		_smoke = _radial(Vector2(16,12),.70)
	for i in 3:
		var rise := fposmod(_clock*.67+float(entry.phase)+float(i)/3.0,1.0)
		var drift := sin(rise*3.7+float(i))*(2.0+rise*5.0)
		var position := anchor+Vector2(drift+rise*6.0,-height*.65-8.0-rise*20.0)
		var dimensions := Vector2(9.0+rise*13.0,6.0+rise*7.0)
		var opacity := float(entry.smoke)*trailing*sin(rise*PI)*.62
		canvas.draw_texture_rect(_smoke,Rect2((position-dimensions*.5).round(),dimensions.round()),false,
			Color(Color("#a59c92"),opacity))

func _draw_embers(canvas: CanvasItem, entry: Dictionary, anchor: Vector2, height: float, trailing: float) -> void:
	for i in 4:
		var age := fposmod(_clock*(.83+float(i)*.11)+float(entry.phase)+i*.241,1.0)
		var x := sin(i*2.7+age*3.8)*(3.0+age*10.0)
		var at := (anchor+Vector2(x,-height*.38-age*(height+9.0))).round()
		var color := Color("#ffdd85").lerp(Color("#c95630"),age)
		color.a = sin(age*PI)*float(entry.heat)*trailing
		canvas.draw_rect(Rect2(at,Vector2(2,1) if age<.5 else Vector2.ONE),color)

func flame(frame: int) -> Texture2D:
	if _frames.is_empty():
		for i in FLAME_FRAMES:
			_frames.append(_flame_frame(i))
	return _frames[posmod(frame,FLAME_FRAMES)]

func _flame_frame(frame: int) -> Texture2D:
	var image := Image.create_empty(28,29,false,Image.FORMAT_RGBA8)
	var time := TAU*float(frame)/FLAME_FRAMES
	var tip := Vector2i(13+roundi(sin(time)*4.0),2+roundi(cos(time*2.0)*2.0))
	var left := Vector2i(5+roundi(sin(time+1.7)*2.0),9+roundi(cos(time)*3.0))
	var right := Vector2i(23+roundi(sin(time*2.0+1.0)*2.0),10+roundi(sin(time+1.0)*3.0))
	Art._polygon(image,[Vector2i(2,24),Vector2i(2,18),left,Vector2i(8,15),Vector2i(9,10),
		tip,tip+Vector2i(1,6),Vector2i(17,13),Vector2i(18,17),right,Vector2i(26,18),
		Vector2i(26,25),Vector2i(22,27),Vector2i(8,28)],Color("#873423"))
	Art._polygon(image,[Vector2i(4,23),Vector2i(4,19),left+Vector2i(1,3),Vector2i(8,19),Vector2i(11,13),
		tip+Vector2i(0,3),tip+Vector2i(1,9),Vector2i(17,16),Vector2i(20,20),right+Vector2i(-1,4),
		Vector2i(24,20),Vector2i(24,24),Vector2i(20,26),Vector2i(8,27)],Color("#ed692d"))
	Art._polygon(image,[Vector2i(6,24),Vector2i(7,20),Vector2i(10,22),Vector2i(12,17),
		tip+Vector2i(0,8),Vector2i(17,19),Vector2i(18,22),Vector2i(22,19),Vector2i(22,24),
		Vector2i(17,26),Vector2i(10,26)],Color("#ffae42"))
	Art._polygon(image,[Vector2i(9,25),Vector2i(10,22),Vector2i(12,23),Vector2i(14+roundi(sin(time)*2.0),15),
		Vector2i(17,22),Vector2i(19,24),Vector2i(17,25),Vector2i(12,27)],Color("#ffe794"))
	image.set_pixel(14,25,Color("#fff6cf"))
	image.set_pixel(15,24,Color("#fff6cf"))
	return ImageTexture.create_from_image(image)

func _radial(size: Vector2, edge: float) -> Texture2D:
	var image := Image.create_empty(int(size.x),int(size.y),false,Image.FORMAT_RGBA8)
	for y in image.get_height():
		for x in image.get_width():
			var at := (Vector2(x+.5,y+.5)/size-Vector2(.5,.5))*2.0
			var alpha := 1.0-smoothstep(.05,edge,at.length())
			image.set_pixel(x,y,Color(1,1,1,alpha))
	return ImageTexture.create_from_image(image)
