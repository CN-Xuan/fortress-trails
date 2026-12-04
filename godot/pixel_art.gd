extends RefCounted

const TILE := Vector2i(32,24)
const OUTLINE := Color("#211d22")
const Stride = preload("res://pixel_stride.gd")
const LEADING_FOOT := [5,3,-1,-4]
const TRAILING_FOOT := [-4,-4,-2,3]
const FOOT_LIFT := [1,2,3,2]
const BODY_RISE := [0,1,0,-1]
const WALL_NORTH := 1
const WALL_EAST := 2
const WALL_SOUTH := 4
const WALL_WEST := 8
var _textures := {}
var _silhouettes := {}
var _highlights := {}
var _meadow: Texture2D

func meadow() -> Texture2D:
	if _meadow:
		return _meadow
	var noise := FastNoiseLite.new()
	noise.seed = 691
	noise.frequency = .046
	noise.fractal_octaves = 4
	var broad := noise.get_seamless_image(256,256)
	noise.seed = 211
	noise.frequency = .31
	noise.fractal_octaves = 2
	var grain := noise.get_seamless_image(256,256)
	var image := Image.create_empty(256,256,false,Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			var area := smoothstep(.20,.79,broad.get_pixel(x,y).r)
			var detail := grain.get_pixel(x,y).r
			var tone := Color("#889c78").lerp(Color("#d9d6ae"),area)
			tone *= lerpf(.83,1.14,detail)
			image.set_pixel(x,y,tone)
	_meadow = ImageTexture.create_from_image(image)
	return _meadow

func highlight(sprite: Texture2D) -> Texture2D:
	if _highlights.has(sprite):
		return _highlights[sprite]
	if _highlights.size() >= 48:
		_highlights.clear()
	var image := sprite.get_image()
	var pixels := image.get_data()
	for offset in range(0,pixels.size(),4):
		pixels[offset] = 255
		pixels[offset+1] = 255
		pixels[offset+2] = 255
	var mask := Image.create_from_data(image.get_width(),image.get_height(),false,Image.FORMAT_RGBA8,pixels)
	var texture := ImageTexture.create_from_image(mask)
	_highlights[sprite] = texture
	return texture

func tile(kind: String, variant: int) -> Texture2D:
	var key := "%s/%d" % [kind,variant]
	if not _textures.has(key):
		var image := Image.create_empty(TILE.x,TILE.y,false,Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key)
		image.fill(Color(.80,.78,.74))
		match kind:
			"stone", "paving":
				var cut := kind == "paving"
				image.fill(Color("#777474") if cut else Color("#85817d"))
				for course in (3 if cut else 2):
					var height := 8 if cut else 12
					var left := -rng.randi_range(2,13)
					while left < 32:
						var width := rng.randi_range(9,15) if cut else rng.randi_range(12,23)
						var y := course*height
						var stone := Color("#c6c0b4").lerp(Color("#e9deca"),rng.randf())
						_polygon(image,_cut_rect(left,y,width,height-1,1 if cut else 2),stone.darkened(.23))
						_polygon(image,_cut_rect(left,y,width-1,height-2,1 if cut else 2),stone)
						_fill(image,left+2,y,width-4,1,stone.lightened(.19))
						_fill(image,left+width/2,y+height/2,3,1,stone.darkened(.10))
						if not cut and rng.randf()<.46:
							_line(image,Vector2i(left+width-6,y+1),Vector2i(left+width-8,y+4),1,stone.darkened(.13))
						left += width
			"wood":
				for plank in 4:
					var value := rng.randf_range(.78,.96)
					_fill(image,0,plank*6,32,6,Color(value,value,value*.94))
					_fill(image,0,plank*6+5,32,1,Color(value*.70,value*.66,value*.64))
					_fill(image,0,plank*6,32,1,Color(value*1.08,value*1.06,value))
					var joint := rng.randi_range(5,27)
					if (variant+plank)%3 == 0:
						_fill(image,joint,plank*6+1,1,4,Color(value*.72,value*.69,value*.65))
						_fill(image,joint+2,plank*6+2,1,1,Color(value*.70,value*.68,value*.65))
					for grain in 5:
						_fill(image,rng.randi_range(0,29),plank*6+rng.randi_range(1,4),rng.randi_range(2,9),1,Color(value*.89,value*.87,value*.82))
			"grass", "dirt":
				var grass := kind == "grass"
				image.fill(Color("#c4cbb5") if grass else Color("#cabeab"))
				for _dot in (29 if grass else 36):
					var value := rng.randf_range(.68,.90)
					var x := rng.randi_range(0,31)
					var y := rng.randi_range(0,23)
					var speck := Color(value,value,value*.92)
					if grass:
						speck = speck.lerp(Color("#c4cbb5"),.42)
					_fill(image,x,y,rng.randi_range(1,5),1,speck)
			"scorch", "ashes":
				var ash := kind=="ashes"
				image.fill(Color("#aba39b") if ash else Color("#9e8e7b"))
				for fleck in 46:
					var at := Vector2i(rng.randi_range(0,31),rng.randi_range(0,23))
					var shade := Color("#605956").lerp(Color("#c9c1b6"),rng.randf())
					_fill(image,at.x,at.y,rng.randi_range(1,3),1,shade)
				if not ash:
					for crack in 4:
						var at := Vector2i(rng.randi_range(4,26),rng.randi_range(4,20))
						_line(image,at,at+Vector2i(3,1),1,Color("#604e44"))
			"water":
				image.fill(Color(.61,.77,.82,.91))
				for ripple in 8:
					var x := rng.randi_range(0,27)
					var y := rng.randi_range(2,22)
					var width := rng.randi_range(3,10)
					_fill(image,x,y,width,2,Color(.44,.66,.74,.90))
					_fill(image,x+1,y,width-2,1,Color(.84,.97,.96,.78))
			"stairs":
				for step in 6:
					var value := .56+step*.052
					_fill(image,2,step*4,28,4,Color(value,value,value*.95))
					_fill(image,2,step*4,28,1,Color(value*1.31,value*1.24,value*1.1))
		if kind != "water":
			for i in 32:
				var pt := Vector2i(rng.randi_range(0,31),rng.randi_range(0,23))
				var old := image.get_pixelv(pt)
				image.set_pixelv(pt,old.lightened(.053) if i % 3 else old.darkened(.11))
		_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]

func dirt_edge(variant: int, borders: int) -> Texture2D:
	var key := "dirt_edge/%d/%d" % [variant,borders]
	if _textures.has(key):
		return _textures[key]
	var image := tile("dirt",variant).get_image()
	var seed := float(variant)*.63
	for y in TILE.y:
		for x in TILE.x:
			var horizontal := 2.8+sin(x*.43+seed)*1.5+sin(x*1.26-seed)*.9
			var vertical := 2.8+sin(y*.51+seed)*1.6+sin(y*1.33-seed)*.9
			var distance := 8.0
			if borders & WALL_NORTH:
				distance = minf(distance,y-horizontal)
			if borders & WALL_EAST:
				distance = minf(distance,TILE.x-1-x-vertical)
			if borders & WALL_SOUTH:
				distance = minf(distance,TILE.y-1-y-horizontal)
			if borders & WALL_WEST:
				distance = minf(distance,x-vertical)
			if distance < 1.0:
				var color := image.get_pixel(x,y)
				color.a = smoothstep(-.9,1.0,distance)
				image.set_pixel(x,y,color)
	_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]

func grass_patch(ground: String, variant: int, sway: int, density: int) -> Texture2D:
	var key := "blades/%s/%d/%d/%d" % [ground,variant,sway,density]
	if _textures.has(key):
		return _textures[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([ground,variant])
	var image := Image.create_empty(TILE.x,TILE.y,false,Image.FORMAT_RGBA8)
	var dry := ground in ["GRASS_DRY","GRASS_DEAD"]
	var dense := ground == "GRASS_LIGHT"
	var root := Color("#776b40") if dry else Color("#394c2f")
	var leaf := Color("#a9935d") if dry else (Color("#81994f") if dense else Color("#6b8849"))
	var tips := Color("#dfc289") if dry else (Color("#b3bb6c") if dense else Color("#9dad62"))
	var tufts := rng.randi_range(2,3) if dry else rng.randi_range(2,4)+density*2
	for tuft in tufts:
		var at := Vector2i(rng.randi_range(4,28),rng.randi_range(6,22))
		var height := rng.randi_range(3,5) if dry else rng.randi_range(4,8 if dense else 7)
		if not dry and density==2 and tuft==0:
			height = rng.randi_range(9,12)
			at.y = maxi(at.y,height+1)
		var tone := leaf.lerp(tips,rng.randf_range(0.0,.33))
		_fill(image,at.x-3,at.y,7,1,Color(root,.72))
		_fill(image,at.x-2,at.y+1,5,1,Color(root,.40))
		for blade in [-1,1,0]:
			var base := at+Vector2i(blade,0)
			var tall := height if blade == 0 else height-rng.randi_range(1,2)
			var middle := base+Vector2i(blade,-tall/2)
			var tip := base+Vector2i(blade*2+sway,-tall)
			_line(image,base,middle,1,root.lerp(tone,.60))
			_line(image,middle,tip,1,tone if blade == 0 else tone.darkened(.14))
			_fill(image,tip.x,tip.y,1,1,tips if blade == 0 else tone)
	_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]

func clover(variant: int) -> Texture2D:
	var key := "clover/%d" % variant
	if _textures.has(key):
		return _textures[key]
	var image := Image.create_empty(TILE.x,TILE.y,false,Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var anchor := Vector2i(rng.randi_range(8,23),rng.randi_range(9,17))
	for i in rng.randi_range(3,6):
		var at := anchor+Vector2i(rng.randi_range(-6,6),rng.randi_range(-5,6))
		var leaf := Color("#536c3a").lerp(Color("#83934e"),rng.randf())
		_fill(image,at.x-2,at.y+1,5,2,Color("#3a5030"))
		_fill(image,at.x-2,at.y,2,1,leaf)
		_fill(image,at.x+1,at.y,2,1,leaf)
		_fill(image,at.x,at.y-2,1,3,leaf.lightened(.14))
		_fill(image,at.x,at.y+1,1,1,Color("#a6a265"))
	_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]

func wildflowers(variant: int, warm: bool) -> Texture2D:
	var key := "wildflowers/%d/%s" % [variant,warm]
	if _textures.has(key):
		return _textures[key]
	var image := Image.create_empty(TILE.x,TILE.y,false,Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var shade := Color("#8d5454") if warm else Color("#ac9c62")
	var bloom := Color("#c67b69") if warm else Color("#e2cc8d")
	var anchor := Vector2i(rng.randi_range(8,24),rng.randi_range(7,17))
	for i in rng.randi_range(5,9):
		var at := anchor+Vector2i(rng.randi_range(-9,9),rng.randi_range(-6,6))
		_fill(image,at.x-2,at.y+1,5,2,Color("#415d40"))
		_line(image,at+Vector2i(1,2),at,1,Color("#7a8d56"))
		_fill(image,at.x-1,at.y,3,1,shade)
		_fill(image,at.x,at.y-1,2 if i%3==0 else 1,1,bloom)
	_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]

func outcrop(variant: int, links: int) -> Texture2D:
	var key := "outcrop/%d/%d" % [variant,links]
	if _textures.has(key):
		return _textures[key]
	var image := Image.create_empty(TILE.x,TILE.y,false,Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var edge := Color("#7a7d7c")
	var face := Color("#d4d6d2")
	var rim: Array[Vector2i] = [Vector2i(7,6),Vector2i(11,4+variant%3)]
	if links & WALL_NORTH:
		rim.append_array([Vector2i(12,0),Vector2i(21,0),Vector2i(23,5)])
	else:
		rim.append_array([Vector2i(16,3),Vector2i(22,4+variant%3)])
	rim.append_array([Vector2i(25,8),Vector2i(26,10)])
	if links & WALL_EAST:
		rim.append_array([Vector2i(31,9),Vector2i(31,16),Vector2i(25,17)])
	else:
		rim.append_array([Vector2i(27+variant%3,12),Vector2i(25,16)])
	rim.append_array([Vector2i(23,19),Vector2i(20,20)])
	if links & WALL_SOUTH:
		rim.append_array([Vector2i(21,23),Vector2i(12,23),Vector2i(10,20)])
	else:
		rim.append_array([Vector2i(16,21),Vector2i(11,19)])
	rim.append_array([Vector2i(7,18),Vector2i(5,15)])
	if links & WALL_WEST:
		rim.append_array([Vector2i(0,16),Vector2i(0,9),Vector2i(5,10)])
	else:
		rim.append(Vector2i(4+variant%3,11))
	_polygon(image,rim,face)
	for y in TILE.y:
		for x in TILE.x:
			if image.get_pixel(x,y).a == 0:
				continue
			var border := (x>0 and image.get_pixel(x-1,y).a == 0) or (y>0 and image.get_pixel(x,y-1).a == 0) \
				or (x<TILE.x-1 and image.get_pixel(x+1,y).a == 0) or (y<TILE.y-1 and image.get_pixel(x,y+1).a == 0)
			var value := rng.randf_range(-.09,.08)
			image.set_pixel(x,y,(edge if border else face).lerp(Color.BLACK if value<0 else Color.WHITE,absf(value)))
	for seam in [
		[Vector2i(9,8),Vector2i(14,10),Vector2i(16,14)],
		[Vector2i(16,14),Vector2i(21,13),Vector2i(23,10)],
		[Vector2i(16,14),Vector2i(14,17),Vector2i(10,17)]]:
		_line(image,seam[0],seam[1],1,face.darkened(.21))
		_line(image,seam[1],seam[2],1,face.darkened(.21))
	_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]

func ramp(kind: String, variant: int, rise: Vector2i, joins: int) -> Texture2D:
	var key := "ramp/%s/%d/%s/%d" % [kind,variant,rise,joins]
	if _textures.has(key):
		return _textures[key]
	var grain := tile(kind,variant).get_image()
	var image := Image.create_empty(TILE.x,TILE.y,false,Image.FORMAT_RGBA8)
	var along := Vector2(rise)
	var side := Vector2(-rise.y,rise.x)
	var lip := Color("#e7dbc5")
	var rock := Color("#b1a797")
	for y in TILE.y:
		for x in TILE.x:
			var point := Vector2((x+.5)/TILE.x-.5,(y+.5)/TILE.y-.5)
			var height := point.dot(along)+.5
			var cross := point.dot(side)+.5
			var grain_point := Vector2(x,y)
			if rise!=Vector2i.ZERO:
				grain_point = Vector2(cross*(TILE.x-1),pow(1.0-height,1.25)*(TILE.y-1))
			var color := grain.get_pixelv(Vector2i(grain_point)).lerp(rock,.44)
			color = color.darkened(.32*(1.0-height)).lightened(.08*height)
			if rise!=Vector2i.ZERO:
				var bank := lerpf(.16,.035,height)
				var edge := 1.0
				if (joins & 1)==0:
					edge = cross-bank
				if (joins & 2)==0:
					edge = minf(edge,1.0-cross-bank)
				if edge<0.0:
					color = color.darkened(.42)
				elif height>.92 and (joins & 4)==0:
					color = color.lerp(lip,.67 if height<.97 else .27)
				elif edge<.045:
					color = color.lightened(.13)
				elif height<.08 and (joins & 8)==0:
					color = color.darkened(.12)
			image.set_pixel(x,y,color)
	_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]

func wall(kind: String, variant: int, links: int, crenels := false) -> Texture2D:
	var key := "wall/%s/%d/%d/%s" % [kind,variant,links,crenels]
	if not _textures.has(key):
		var image := Image.create_empty(32,39,false,Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key)
		var wood := kind=="wood"
		var natural := kind in ["rock","earth"]
		var face := Color("#b3a99e") if kind!="earth" else Color("#aa9981")
		var cap := Color("#d7d0c1") if not wood else Color("#dfcfb7")
		var north := (links & WALL_NORTH) != 0
		var south := (links & WALL_SOUTH) != 0
		var west := (links & WALL_WEST) != 0
		var east := (links & WALL_EAST) != 0
		if not south:
			if natural:
				_wall_strata(image,24,15,face.darkened(.17),rng,kind=="earth")
			else:
				_wall_front(image,wood,rng,face)
		_fill(image,0,0,32,24,cap)
		if natural:
			_wall_strata(image,0,24,cap.darkened(.08),rng,kind=="earth")
		else:
			_wall_cap(image,wood,north or south,rng,cap)
		if not north:
			_fill(image,1,0,30,1,cap.darkened(.22))
			_fill(image,2,1,27,1,cap.lightened(.12))
		if not west:
			_fill(image,0,0,1,24,cap.darkened(.32))
			_fill(image,1,1,1,22,cap.lightened(.13))
			if not natural:
				_fill(image,2,2,1,21,cap.darkened(.08))
		if not east:
			_fill(image,28,1,2,22,cap.darkened(.16))
			_fill(image,30,1,1,22,cap.darkened(.27))
			_fill(image,31,0,1,24,cap.darkened(.43))
			if not natural and not wood:
				for y in range(4+variant%3,23,7):
					_fill(image,29,y,2,1,cap.darkened(.39))
		if not south:
			_fill(image,0,22,32,1,cap.lightened(.13))
			_fill(image,0,23,32,1,cap.darkened(.23))
		if crenels:
			var axis_x := west or east or not (north or south)
			for gap in [8,21]:
				var opening := Rect2i(gap,0,4,14) if axis_x else Rect2i(20,gap-3,12,4)
				image.fill_rect(opening,Color.TRANSPARENT)
				_fill(image,opening.position.x,opening.end.y,opening.size.x,1,cap.darkened(.39))
		_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]

static func _wall_front(image: Image, wood: bool, rng: RandomNumberGenerator, face: Color) -> void:
	_fill(image,0,24,32,15,face.darkened(.41))
	if wood:
		for board in 7:
			var x := board*5-1
			var plank := face.lightened(rng.randf_range(.02,.17))
			_fill(image,x,25,4,12,plank)
			_fill(image,x,25,1,12,plank.lightened(.12))
			_fill(image,x+2,26+board%3,1,8,plank.darkened(.18))
		_fill(image,0,32,32,2,face.darkened(.22))
		_fill(image,2,32,28,1,face.darkened(.11))
	else:
		for row in 2:
			var x := -rng.randi_range(2,12)
			while x < 32:
				var width := rng.randi_range(11,18)
				var y := 24+row*7
				var stone := face.lightened(rng.randf_range(.0,.19)).darkened(row*.10)
				_polygon(image,_cut_rect(x,y,width-1,6,1),stone)
				_fill(image,x+2,y+1,width-4,1,stone.lightened(.10))
				_fill(image,x+width-4,y+3,2,1,stone.darkened(.16))
				x += width
	_fill(image,0,37,32,2,face.darkened(.44))

static func _wall_strata(image: Image, y: int, height: int, tone: Color, rng: RandomNumberGenerator, earth: bool) -> void:
	_fill(image,0,y,32,height,tone.darkened(.12))
	for layer in (3 if height>=20 else 2):
		var top := y+layer*height/(3 if height>=20 else 2)
		var thickness := height/(3 if height>=20 else 2)
		var slab := tone.lightened(rng.randf_range(.02,.13)).darkened(layer*.07)
		_polygon(image,[Vector2i(0,top+1),Vector2i(8,top),Vector2i(16,top+1),
			Vector2i(28,top),Vector2i(32,top+1),Vector2i(32,top+thickness-1),
			Vector2i(22,top+thickness-2),Vector2i(13,top+thickness),Vector2i(3,top+thickness-1),Vector2i(0,top+thickness-2)],slab)
		_line(image,Vector2i(3,top+1),Vector2i(10,top+1),1,slab.lightened(.13))
		if not earth:
			var x := rng.randi_range(9,24)
			_line(image,Vector2i(x,top+1),Vector2i(x+2,top+thickness-2),1,slab.darkened(.23))
	for i in 16:
		var p := Vector2i(rng.randi_range(2,29),rng.randi_range(y+1,y+height-2))
		var base := image.get_pixelv(p)
		_fill(image,p.x,p.y,1 if earth else 2,1,base.lightened(.08) if i%3==0 else base.darkened(.12))

static func _wall_cap(image: Image, wood: bool, vertical: bool, rng: RandomNumberGenerator, cap: Color) -> void:
	var columns := 5 if wood else 3
	var width := 32 if vertical else 24
	var length := 24 if vertical else 32
	for column in columns:
		var from := roundi(float(column)*width/columns)
		var span := roundi(float(column+1)*width/columns)-from
		var tone := cap.darkened(rng.randf_range(.02,.12))
		var start := -rng.randi_range(2,13)
		while start < length:
			var end := mini(start+rng.randi_range(15,27),length)
			var top := maxi(0,start)
			if vertical:
				_fill(image,from,top,span,end-top,tone)
				if column>0:
					_fill(image,from,top,1,end-top,tone.darkened(.15))
				if start>=0:
					_fill(image,from,top,span,1,tone.darkened(.22))
			else:
				_fill(image,top,from,end-top,span,tone)
				if column>0:
					_fill(image,top,from,end-top,1,tone.darkened(.15))
				if start>=0:
					_fill(image,top,from,1,span,tone.darkened(.22))
			start = end
			tone = cap.darkened(rng.randf_range(.02,.12))
	for grain in 17:
		var x := rng.randi_range(2,29)
		var y := rng.randi_range(2,21)
		var tint := image.get_pixel(x,y)
		_fill(image,x,y,1 if vertical else 3,3 if vertical else 1,tint.darkened(.10))

static func _cut_rect(x: int,y: int,w: int,h: int,cut: int) -> Array:
	return [Vector2i(x+cut,y),Vector2i(x+w-cut,y),Vector2i(x+w,y+cut),
		Vector2i(x+w,y+h-cut),Vector2i(x+w-cut,y+h),Vector2i(x+cut,y+h),
		Vector2i(x,y+h-cut),Vector2i(x,y+cut)]

func person(species: String, costume: Array, direction: int, step: int, helmet: bool, armed: bool, look := {}) -> Texture2D:
	var key := "person/%s/%d/%d/%s/%s/%d/%d" % [species,direction,step,helmet,armed,hash(costume),hash(look)]
	if not _textures.has(key):
		var image := Image.create_empty(30,39,false,Image.FORMAT_RGBA8)
		var cloth: Color = costume[0]
		var mantle: Color = costume[1]
		var elf := species == "ELF"
		var goblin := species == "GOBLIN"
		var kobold := species == "KOBOLD"
		var pale := Color("#d3aa89") if not goblin else Color("#979a75")
		var dark := Color("#8d5f50") if not goblin else Color("#56624d")
		if kobold:
			pale = Color("#b58b61")
			dark = Color("#786553")
		var variation := int(look.get("variant",0))
		var skin := pale.lerp(dark,float(posmod(variation,11))/14.0)
		var hair := Color("#342b2d").lerp(Color("#90765a") if elf else Color("#775742"),float(posmod(variation,7))/7.0)
		var facing: Vector2i = Stride.FACINGS[direction]
		var profile := facing.y == 0
		var rear := facing.y < 0
		var dwarf := species == "DWARF"
		var short_body := dwarf or kobold
		var width_adjust := 1 if dwarf else (-1 if elf or kobold else 0)
		var phase := posmod(step-1,4)
		var bob: int = BODY_RISE[phase] if step>0 else 0
		var sway := facing.x if step>0 else 0
		var chest := Vector2i(15+sway,18+(4 if short_body else 0)+bob)
		var lead := 0 if step<=4 else 1
		var ankles: Array[Vector2i] = []
		var hands: Array[Vector2i] = []
		var shoulders: Array[Vector2i] = []
		var left := 0 if facing.y<=0 else 1
		var weapon_hand := left if look.get("left",false) else 1-left
		var shield_hand := left if look.get("left_shield",true) else 1-left
		for limb in 2:
			var side := limb*2-1
			var travel: int = 0 if step==0 else (LEADING_FOOT[phase] if limb==lead else TRAILING_FOOT[phase])
			var lift: int = FOOT_LIFT[phase] if step>0 and limb!=lead else 0
			var depth := side*facing.x if facing.x!=0 else 0
			var hip_width := 2 if profile else 3+width_adjust
			ankles.append(Vector2i(15+side*hip_width+travel*facing.x,34+roundi(travel*facing.y*.52)+depth-lift))
			var arm_depth := -facing.x if limb==left else facing.x
			var shoulder := chest+Vector2i(side*((4 if profile else 6)+width_adjust),arm_depth)
			shoulders.append(shoulder)
			var hand_name := "left" if limb==left else "right"
			var holding := (armed and limb==weapon_hand) or (look.has("shield") and limb==shield_hand) or look.has(hand_name+"_item")
			var swing := roundi(-travel*(.34 if holding else .56))
			var resting := Vector2i(facing.x,facing.y*2) if holding else Vector2i.ZERO
			hands.append(shoulder+Vector2i(side+swing*facing.x,8+swing*facing.y)+resting)
		var near := 0 if facing.x<0 else 1
		var far := 1-near
		if facing.x==0:
			near = 0 if ankles[0].y>ankles[1].y else 1
			far = 1-near
		for limb in [far,near]:
			var ankle: Vector2i = ankles[limb]
			var hip := chest+Vector2i((limb*2-1)*(2+maxi(0,width_adjust)),7)
			var knee := Vector2i((Vector2(hip+ankle)*.5).round())+Vector2i(0,1)
			var trousers: Color = look.get("trousers",cloth.darkened(.27))
			var leg := trousers.darkened(.31 if limb==far else .12)
			_limb(image,hip,knee,ankle,4,leg)
			if look.get("greaves",false):
				var shin := Vector2i((Vector2(knee+ankle)*.5).round())
				_line(image,knee,shin,2,leg.lightened(.19))
				_line(image,shin,ankle-Vector2i(0,1),2,leg.darkened(.10))
				_fill(image,knee.x-1,knee.y,2,1,leg.lightened(.29))
			var boot: Color = look.get("boots",Color("#896047"))
			_boot(image,ankle,facing,boot.darkened(.24) if limb==far else boot)
		var near_arm := near if facing.x==0 else (left if facing.x<0 else 1-left)
		var back_arms: Array[int] = []
		var front_arms: Array[int] = []
		for limb in [1-near_arm,near_arm]:
			if rear or (facing.x!=0 and limb!=near_arm):
				back_arms.append(limb)
			else:
				front_arms.append(limb)
		for arm in back_arms:
			_draw_equipped_arm(image,shoulders[arm],hands[arm],cloth.darkened(.20),skin.darkened(.19),
				facing,arm==left,armed and arm==weapon_hand,look)
		var torso := Vector2i(chest.x, chest.y-3)
		var width := (5 if profile else 7)+width_adjust
		var plated := bool(look.get("plated",false))
		var garment := mantle.lerp(cloth,.35) if not plated and look.get("armored",false) else cloth
		_draw_torso(image,torso,width,garment,mantle,facing,plated)
		if rear and look.has("pack"):
			var leather: Color = look.pack
			var pack := torso+Vector2i(facing.x-4,3)
			_polygon(image,_cut_rect(pack.x,pack.y,9,10,2),OUTLINE)
			_polygon(image,_cut_rect(pack.x+1,pack.y+1,7,8,1),leather.darkened(.15))
			_fill(image,pack.x+2,pack.y+2,5,2,leather)
			_fill(image,pack.x+2,pack.y+2,4,1,leather.lightened(.21))
			_fill(image,pack.x+3,pack.y+4,2,4,leather.darkened(.30))
			_fill(image,pack.x+3,pack.y+5,2,1,Color("#aa8e62"))
		for arm in front_arms:
			_draw_equipped_arm(image,shoulders[arm],hands[arm],cloth,skin,
				facing,arm==left,armed and arm==weapon_hand,look)
		_draw_head(image,Vector2i(chest.x+facing.x*2,5+(4 if short_body else 0)+bob),
			facing,skin,hair,look.get("helmet",mantle),helmet,bool(look.get("metal_helmet",false)),species)
		_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]

static func _boot(image: Image, at: Vector2i, facing: Vector2i, leather: Color) -> void:
	var toe := at+Vector2i(facing.x,1)
	_polygon(image,[at+Vector2i(-2,-2),at+Vector2i(2,-2),toe+Vector2i(3,0),
		toe+Vector2i(2,2),toe+Vector2i(-2,2),toe+Vector2i(-3,1)],OUTLINE)
	_fill(image,at.x-1,at.y-1,3,2,leather)
	_fill(image,toe.x-1,toe.y,3,1,leather.lightened(.19))

static func _draw_torso(image: Image, at: Vector2i, width: int, cloth: Color, armor: Color,
		facing: Vector2i, plate: bool) -> void:
	var rear := facing.y<0
	var shade := -1 if facing.x<0 else 1
	_polygon(image,[at+Vector2i(-width+2,0),at+Vector2i(width-2,0),at+Vector2i(width+1,4),
		at+Vector2i(width-2,12),at+Vector2i(-width+2,12),at+Vector2i(-width-1,4)],OUTLINE)
	_polygon(image,[at+Vector2i(-width+2,1),at+Vector2i(width-2,1),at+Vector2i(width,4),
		at+Vector2i(width-2,11),at+Vector2i(-width+2,11),at+Vector2i(-width,4)],cloth.darkened(.24))
	_polygon(image,[at+Vector2i(-width+2,2),at+Vector2i(width-3,2),at+Vector2i(width-2,5),
		at+Vector2i(width-3,9),at+Vector2i(-width+3,11),at+Vector2i(-width+1,4)],cloth)
	var collar := at+Vector2i(facing.x,2)
	_fill(image,collar.x-2,collar.y-1,4,2,cloth.darkened(.45))
	if plate:
		var surface := armor.lerp(Color("#8e8377"),.21).darkened(.12 if rear else .0)
		_polygon(image,[at+Vector2i(-width+2,3),at+Vector2i(-2,2),at+Vector2i(0,3),
			at+Vector2i(2,2),at+Vector2i(width-2,3),at+Vector2i(width-2,7),
			at+Vector2i(width-3,9),at+Vector2i(-width+3,9)],surface.darkened(.27))
		_polygon(image,[at+Vector2i(-width+3,3),at+Vector2i(0,4),at+Vector2i(width-3,3),
			at+Vector2i(width-3,6),at+Vector2i(width-4,8),at+Vector2i(-width+3,8)],surface)
		_line(image,at+Vector2i(-width+3,4),at+Vector2i(0,5),1,surface.lightened(.23))
		_line(image,at+Vector2i(-width+3,8),at+Vector2i(width-3,8),1,surface.darkened(.19))
		_fill(image,at.x+facing.x,at.y+8,1,1,surface.lightened(.30))
	else:
		var seam := at+Vector2i(facing.x,4)
		_line(image,seam+Vector2i(-shade,0),seam+Vector2i(shade,5),1,cloth.darkened(.21))
		_line(image,at+Vector2i(-width+3,3),at+Vector2i(-width+2,5),1,cloth.lightened(.16))
	_fill(image,at.x-width+2,at.y+10,width*2-3,2,Color("#433329"))
	if not rear:
		_fill(image,at.x+facing.x*2-1,at.y+10,2,1,Color("#a48a60"))

static func _draw_head(image: Image, at: Vector2i, facing: Vector2i, skin: Color, hair: Color,
		mantle: Color, helmet: bool, metal_helmet: bool, species: String) -> void:
	var x := at.x-5
	var y := at.y
	var ears := species in ["ELF","GOBLIN","KOBOLD"]
	if ears:
		for side in [-1,1]:
			if facing.x==0 or facing.x!=side:
				var outer := Vector2i(at.x+side*(7 if species=="ELF" else 8),y+2)
				_polygon(image,[outer,Vector2i(at.x+side*3,y+4),Vector2i(at.x+side*4,y+8)],OUTLINE)
				_line(image,outer+Vector2i(-side,1),Vector2i(at.x+side*4,y+6),1,skin.darkened(.14))
	_polygon(image,[Vector2i(x+3,y-1),Vector2i(x+8,y-1),Vector2i(x+10,y+2),
		Vector2i(x+10,y+7),Vector2i(x+7,y+11),Vector2i(x+3,y+11),Vector2i(x+1,y+7),Vector2i(x+1,y+2)],OUTLINE)
	_polygon(image,[Vector2i(x+3,y),Vector2i(x+8,y),Vector2i(x+9,y+2),Vector2i(x+9,y+6),
		Vector2i(x+7,y+9),Vector2i(x+4,y+10),Vector2i(x+2,y+7),Vector2i(x+2,y+2)],skin.darkened(.14))
	_polygon(image,[Vector2i(x+3,y+2),Vector2i(x+7,y+2),Vector2i(x+8,y+6),
		Vector2i(x+6,y+9),Vector2i(x+3,y+8),Vector2i(x+2,y+5)],skin)
	_polygon(image,[Vector2i(x+1,y+4),Vector2i(x+1,y+1),Vector2i(x+3,y),Vector2i(x+9,y),
		Vector2i(x+10,y+3),Vector2i(x+8,y+4),Vector2i(x+4,y+3)],hair)
	_fill(image,x+3,y+1,4,1,hair.lightened(.17))
	if helmet:
		var helmet_tone := mantle.lerp(Color("#8c8f8c"),.21) if metal_helmet else mantle
		_polygon(image,[Vector2i(x+3,y-3),Vector2i(x+8,y-3),Vector2i(x+10,y),
			Vector2i(x+11,y+3),Vector2i(x+9,y+5),Vector2i(x+2,y+4),Vector2i(x,y+2)],OUTLINE)
		_polygon(image,[Vector2i(x+3,y-2),Vector2i(x+7,y-2),Vector2i(x+9,y),
			Vector2i(x+9,y+2),Vector2i(x+1,y+2)],helmet_tone)
		_fill(image,x+3,y-1,4,1,helmet_tone.lightened(.22 if metal_helmet else .12))
		_fill(image,x+1,y+2,9,1,helmet_tone.darkened(.27))
	if facing.y<0:
		_polygon(image,_cut_rect(x+2,y+3,8,7,2),mantle.darkened(.19) if helmet else hair.darkened(.13))
		if facing.x!=0:
			_fill(image,at.x+4*facing.x,y+5,1,3,skin)
		return
	if facing.x==0:
		for eye in [x+3,x+7]:
			_fill(image,eye,y+5,1,1,hair.darkened(.12))
		_fill(image,x+5,y+6,1,2,skin.lightened(.16))
		_fill(image,x+5,y+8,2,1,skin.darkened(.27))
	else:
		_fill(image,at.x+3*facing.x,y+5,1,1,hair.darkened(.20))
		_fill(image,at.x+4*facing.x,y+6,1,2,skin.lightened(.12))
		if facing.y>0:
			_fill(image,at.x-facing.x,y+5,1,1,OUTLINE)
	if species == "DWARF":
		_polygon(image,[Vector2i(x+1,y+7),Vector2i(x+10,y+7),Vector2i(x+9,y+11),
			Vector2i(x+6,y+14),Vector2i(x+3,y+13),Vector2i(x+2,y+11)],hair.darkened(.14))
		_fill(image,x+4,y+9,1,3,hair.lightened(.23))
		_fill(image,x+6,y+10,1,3,hair.lightened(.12))
	elif species == "KOBOLD":
		_fill(image,x+3+facing.x*2,y+7,5,2,skin.lightened(.16))
		_fill(image,x+5+facing.x*3,y+7,2,1,OUTLINE)

static func _draw_sleeve(image: Image, shoulder: Vector2i, hand: Vector2i, fabric: Color, skin: Color) -> void:
	var elbow := Vector2i((Vector2(shoulder+hand)*.5).round())+Vector2i(0,1)
	_limb(image,shoulder,elbow,hand,4,fabric)
	_fill(image,hand.x-1,hand.y-1,3,1,fabric.lightened(.24))
	_fill(image,hand.x-1,hand.y,3,2,skin)

static func _draw_equipped_arm(image: Image, shoulder: Vector2i, hand: Vector2i, fabric: Color,
		skin: Color, facing: Vector2i, left: bool, armed: bool, look: Dictionary) -> void:
	var hand_tone: Color = look.get("left_glove" if left else "right_glove",skin)
	_draw_sleeve(image,shoulder,hand,fabric,hand_tone)
	if look.has("shield") and left==look.get("left_shield",true):
		_draw_held_shield(image,hand,look.shield,hand_tone,facing,left)
	elif armed:
		var outward := signi(hand.x-shoulder.x)
		var tip := hand+Vector2i(facing.x+outward*2,-9)
		_draw_weapon(image,hand,tip,str(look.get("weapon","")),look.get("metal",Color("#b4bdba")))
		_fill(image,hand.x-1,hand.y,3,2,hand_tone.darkened(.10))
	else:
		var object: Array = look.get("left_item" if left else "right_item",[])
		if not object.is_empty():
			var width := 8 if object[0] in ["BAG","BOX","BACKPACK"] else 5
			_panel(image,hand.x-width/2,hand.y+1,width,7,object[1],0)
			_fill(image,hand.x-1,hand.y,3,2,hand_tone)

static func _draw_held_shield(image: Image, hand: Vector2i, tone: Color, skin: Color,
		facing: Vector2i, left: bool) -> void:
	var direction := (1 if left else -1)*(1 if facing.y>0 else -1)
	var at := hand+Vector2i(direction,-2)
	if facing.x==0 and facing.y>0:
		_draw_shield(image,at,tone)
		return
	var width := 5 if facing.y==0 else (10 if facing.x==0 else 8)
	var x := at.x-width/2
	var y := at.y-5
	_polygon(image,_cut_rect(x,y,width,12,2),OUTLINE)
	_polygon(image,_cut_rect(x+1,y+1,width-2,10,1),tone.darkened(.20))
	_fill(image,x+2,y+1,width-4,1,tone.lightened(.25))
	_fill(image,x+width-2,y+3,1,6,tone.darkened(.39))
	if facing.y<0:
		_fill(image,x+2,y+3,width-4,1,tone.darkened(.41))
		_fill(image,x+2,y+7,width-4,1,tone.darkened(.41))
		_fill(image,hand.x-1,hand.y,3,2,skin)
	elif facing.y>0:
		_fill(image,at.x-1,at.y-1,2,3,tone.lightened(.25))

static func _limb(image: Image, start: Vector2i, joint: Vector2i, end: Vector2i, width: int, color: Color) -> void:
	_line(image,start,joint,width,OUTLINE)
	_line(image,joint,end,width,OUTLINE)
	_line(image,start,joint,width-2,color)
	_line(image,joint,end,width-2,color)

static func _line(image: Image, start: Vector2i, end: Vector2i, width: int, color: Color) -> void:
	var delta := (end-start).abs()
	var samples := maxi(1,maxi(delta.x,delta.y))
	var inset := width >> 1
	for sample in range(samples+1):
		var point := Vector2i(Vector2(start).lerp(Vector2(end),float(sample)/samples).round())
		_fill(image,point.x-inset,point.y-inset,width,width,color)

func prop(kind: String, tone := Color("#9e714d"), subtype := "", variant := 0, winged := false) -> Texture2D:
	var key := "prop/%s/%s/%s/%d/%s" % [kind,tone.to_html(),subtype,variant,winged]
	if not _textures.has(key):
		var image := Image.create_empty(32,36,false,Image.FORMAT_RGBA8)
		var wood := tone
		var brass := Color("#dbb675")
		var cloth := Color("#577a72")
		match kind:
			"TREE":
				_tree(image,variant)
			"ANIMAL":
				_animal(image,subtype,variant,winged)
			"DOOR", "FLOODGATE":
				_draw_door(image,wood,kind=="FLOODGATE")
			"BED":
				_legs(image,5,24,21,wood)
				_panel(image,4,9,24,21,wood.darkened(.11),0)
				_panel(image,6,11,20,15,Color("#b3a58b"),0)
				_polygon(image,[Vector2i(7,17),Vector2i(24,15),Vector2i(25,24),
					Vector2i(22,28),Vector2i(9,28),Vector2i(6,24)],cloth.darkened(.23))
				_polygon(image,[Vector2i(8,16),Vector2i(23,15),Vector2i(24,22),
					Vector2i(21,24),Vector2i(8,25),Vector2i(6,22)],cloth)
				_line(image,Vector2i(8,17),Vector2i(22,16),1,cloth.lightened(.25))
				_line(image,Vector2i(10,22),Vector2i(12,25),1,cloth.darkened(.20))
				_line(image,Vector2i(19,20),Vector2i(21,23),1,cloth.lightened(.12))
				_polygon(image,_cut_rect(9,12,13,6,2),Color("#706d5e"))
				_polygon(image,_cut_rect(9,11,12,6,2),Color("#dfd4b9"))
				_fill(image,11,12,7,1,Color("#f0e4ca"))
				_fill(image,5,10,2,8,wood.lightened(.22))
				_fill(image,25,24,1,6,wood.lightened(.16))
			"CABINET":
				_legs(image,7,24,17,wood)
				_panel(image,5,7,22,23,wood.darkened(.13),0)
				_fill(image,6,8,16,2,wood.lightened(.21))
				_fill(image,25,10,1,18,wood.darkened(.28))
				for x in [7,16]:
					_panel(image,x,10,9,17,wood,0)
					_panel(image,x+2,13,5,10,wood.darkened(.16),0)
					_fill(image,x+3,14,1,8,wood.lightened(.10))
				_fill(image,13,19,1,2,brass)
				_fill(image,18,19,1,2,brass.darkened(.15))
				_fill(image,6,28,18,1,wood.lightened(.12))
			"BOX", "CHEST", "COFFER", "BIN":
				_panel(image,5,21,22,12,wood.darkened(.14),0)
				_polygon(image,[Vector2i(5,22),Vector2i(8,18),Vector2i(23,18),Vector2i(27,21),
					Vector2i(26,25),Vector2i(6,25)],OUTLINE)
				_polygon(image,[Vector2i(6,22),Vector2i(9,19),Vector2i(22,19),
					Vector2i(25,21),Vector2i(24,23),Vector2i(7,23)],wood.lightened(.19))
				for x in [9,22]:
					_fill(image,x,20,2,11,Color("#4c4942"))
					_fill(image,x,20,1,3,Color("#827663"))
				_fill(image,14,23,4,4,brass)
				_fill(image,15,25,2,1,OUTLINE)
			"TABLE", "DISPLAY_FURNITURE":
				_legs(image,7,22,18,wood)
				_polygon(image,[Vector2i(6,13),Vector2i(24,13),Vector2i(30,20),
					Vector2i(28,25),Vector2i(4,25),Vector2i(2,21)],OUTLINE)
				_polygon(image,[Vector2i(6,14),Vector2i(24,14),Vector2i(29,20),
					Vector2i(25,22),Vector2i(5,22),Vector2i(3,20)],wood)
				for y in [16,19]:
					_fill(image,7,y,18,1,wood.darkened(.17))
					_fill(image,8,y-1,12,1,wood.lightened(.13))
				_fill(image,5,22,22,1,wood.lightened(.19))
				_fill(image,6,23,20,1,wood.darkened(.21))
			"CHAIR", "THRONE":
				_legs(image,8,24,16,wood)
				_panel(image,8,11,15,13,wood,2)
				_panel(image,6,21,19,6,wood,0)
				if kind == "THRONE":
					_polygon(image,_cut_rect(10,12,10,10,2),Color("#874d52"))
					_fill(image,9,22,14,2,Color("#986261"))
			"SLAB":
				_draw_slab(image,wood,subtype)
			"COFFIN":
				_polygon(image,[Vector2i(3,24),Vector2i(10,18),Vector2i(22,18),Vector2i(28,25),
					Vector2i(26,31),Vector2i(7,33)],OUTLINE)
				_polygon(image,[Vector2i(5,24),Vector2i(11,19),Vector2i(22,19),Vector2i(27,24),
					Vector2i(24,27),Vector2i(8,29)],wood.lightened(.12))
				_line(image,Vector2i(8,29),Vector2i(24,27),1,wood.darkened(.39))
				_fill(image,12,23,8,1,wood.darkened(.32))
			"STATUE":
				_panel(image,6,28,20,5,wood.darkened(.24),0)
				_panel(image,9,25,14,5,wood,0)
				_polygon(image,[Vector2i(12,13),Vector2i(20,12),Vector2i(24,18),Vector2i(21,27),
					Vector2i(10,27),Vector2i(8,19)],OUTLINE)
				_polygon(image,[Vector2i(13,13),Vector2i(19,14),Vector2i(22,18),
					Vector2i(19,25),Vector2i(11,26),Vector2i(10,19)],wood)
				_line(image,Vector2i(11,19),Vector2i(15,16),2,wood.lightened(.18))
				_line(image,Vector2i(19,17),Vector2i(17,25),2,wood.darkened(.24))
				_polygon(image,_cut_rect(12,6,9,10,3),wood.darkened(.26))
				_polygon(image,_cut_rect(13,7,7,8,2),wood.lightened(.17))
				_fill(image,17,10,3,1,wood.darkened(.36))
			"CAGE", "BARS":
				_draw_grille(image,wood,kind=="CAGE")
			"GRATE":
				_polygon(image,_cut_rect(4,23,24,10,2),OUTLINE)
				_polygon(image,_cut_rect(5,24,22,8,2),wood.darkened(.36))
				for x in [8,12,16,20,24]:
					_line(image,Vector2i(x,24),Vector2i(x-2,31),1,wood.lightened(.21))
				_fill(image,6,27,19,1,wood)
				_fill(image,5,31,22,1,wood.darkened(.15))
			"HATCH_COVER":
				_polygon(image,[Vector2i(6,22),Vector2i(26,22),Vector2i(29,30),Vector2i(26,33),
					Vector2i(4,33),Vector2i(3,30)],OUTLINE)
				_polygon(image,[Vector2i(7,23),Vector2i(25,23),Vector2i(27,29),Vector2i(25,31),
					Vector2i(5,31)],wood)
				for x in [10,15,20]:
					_line(image,Vector2i(x,23),Vector2i(x-1,30),1,wood.darkened(.27))
				_fill(image,6,24,19,1,wood.lightened(.15))
				_fill(image,11,27,3,2,Color("#494842"))
				_fill(image,11,27,3,1,Color("#878477"))
			"WELL":
				_draw_well(image,wood)
			"WORKSHOP":
				_draw_workshop(image,wood,subtype)
			"FURNACE":
				_draw_furnace(image,wood)
			"LEVER":
				_panel(image,7,26,18,7,wood.darkened(.24),0)
				_fill(image,10,27,10,2,wood.lightened(.16))
				_line(image,Vector2i(16,28),Vector2i(21,18),4,OUTLINE)
				_line(image,Vector2i(16,27),Vector2i(20,19),2,wood.lightened(.16))
				_polygon(image,_cut_rect(18,16,7,4,1),Color("#a17e55"))
			"SUPPORT":
				_panel(image,8,27,16,6,wood.darkened(.28),0)
				_panel(image,12,7,9,22,wood,0)
				_fill(image,13,9,2,16,wood.lightened(.19))
				_fill(image,19,8,1,20,wood.darkened(.29))
				_panel(image,9,5,15,5,wood.lightened(.11),0)
			"WINDOW":
				_panel(image,5,10,22,23,wood.darkened(.30),0)
				_fill(image,8,13,16,16,Color("#729497"))
				_line(image,Vector2i(8,21),Vector2i(15,13),2,Color("#a2bcb7"))
				_line(image,Vector2i(16,25),Vector2i(23,17),1,Color("#94b1b0"))
				_fill(image,15,12,2,18,wood.darkened(.18))
				_fill(image,7,20,18,2,wood.darkened(.18))
				_fill(image,6,30,20,1,wood.lightened(.23))
			"ARCHERY_TARGET":
				_legs(image,9,25,14,wood)
				_polygon(image,_cut_rect(7,9,18,18,5),OUTLINE)
				_polygon(image,_cut_rect(8,10,16,16,5),Color("#b39a68"))
				_polygon(image,_cut_rect(11,13,10,10,3),Color("#735145"))
				_polygon(image,_cut_rect(14,16,4,4,1),Color("#dfc88c"))
			"ARMORSTAND", "WEAPONRACK":
				_panel(image,7,28,18,5,wood,0)
				_fill(image,14,12,4,17,wood.darkened(.34))
				_fill(image,14,12,1,17,wood.lightened(.21))
				_fill(image,8,14,16,3,wood)
				if kind == "ARMORSTAND":
					_polygon(image,_cut_rect(10,11,12,14,3),wood.darkened(.10))
					_fill(image,13,12,6,3,wood.lightened(.22))
				else:
					for x in [8,22]:
						_fill(image,x,12,2,17,wood.lightened(.12))
			"BARREL", "BUCKET":
				_draw_vessel(image,wood,kind=="BARREL")
			"BACKPACK", "BAG", "QUIVER", "FLASK":
				_draw_container(image,kind,wood,subtype=="Filled")
			"WEAPON", "AMMO", "TOOL":
				_draw_weapon(image,Vector2i(9,30),Vector2i(23,20),subtype if not subtype.is_empty() else kind,wood)
			"SHIELD":
				_draw_shield(image,Vector2i(16,26),wood)
			"ARMOR", "HELM", "GLOVES", "SHOES", "PANTS":
				_clothing(image,kind,wood)
			"COIN":
				for xy in [Vector2i(13,28),Vector2i(18,28),Vector2i(16,30)]:
					_polygon(image,_cut_rect(xy.x-3,xy.y-2,7,5,1),wood.darkened(.37))
					_fill(image,xy.x-2,xy.y-1,4,2,wood.lightened(.30))
			"RING", "EARRING", "BRACELET", "AMULET":
				_draw_jewelry(image,kind,wood)
			"CROWN":
				_polygon(image,[Vector2i(9,23),Vector2i(13,26),Vector2i(16,22),Vector2i(19,26),
					Vector2i(23,23),Vector2i(21,32),Vector2i(11,32)],OUTLINE)
				_fill(image,11,27,10,4,wood.lightened(.30))
				_fill(image,14,25,5,2,wood.lightened(.42))
			"BOULDER":
				_boulder(image,wood,variant)
			"ROCK":
				_polygon(image,[Vector2i(9,29),Vector2i(12,25),Vector2i(18,24),Vector2i(22,27),
					Vector2i(21,31),Vector2i(16,33),Vector2i(11,32)],OUTLINE)
				_polygon(image,[Vector2i(10,29),Vector2i(13,26),Vector2i(18,25),Vector2i(21,27),
					Vector2i(19,30),Vector2i(14,31)],wood.lightened(.16))
				_line(image,Vector2i(13,27),Vector2i(17,26),1,wood.lightened(.38))
				_fill(image,16,31,4,1,wood.darkened(.29))
			"GEM", "SMALLGEM":
				_polygon(image,[Vector2i(10,28),Vector2i(14,24),Vector2i(20,24),Vector2i(23,28),
					Vector2i(16,33)],OUTLINE)
				_polygon(image,[Vector2i(12,28),Vector2i(15,25),Vector2i(19,25),Vector2i(21,28),
					Vector2i(16,32)],wood)
				_polygon(image,[Vector2i(12,28),Vector2i(15,25),Vector2i(18,25),Vector2i(16,28)],wood.lightened(.52))
				_line(image,Vector2i(16,28),Vector2i(16,31),1,wood.darkened(.34))
				_fill(image,14,26,2,1,wood.lightened(.75))
			"PLANT", "PLANT_GROWTH", "FOOD", "MEAT", "FISH", "FISH_RAW", "CHEESE", "EGG", "SEEDS":
				_draw_provisions(image,kind,wood)
			"GOBLET", "DRINK":
				_polygon(image,[Vector2i(11,24),Vector2i(21,24),Vector2i(19,29),Vector2i(17,29),
					Vector2i(17,31),Vector2i(20,31),Vector2i(20,33),Vector2i(12,33),Vector2i(12,31),
					Vector2i(15,31),Vector2i(15,29),Vector2i(13,29)],wood.darkened(.28))
				_fill(image,12,24,8,1,wood.lightened(.38))
				_fill(image,13,25,4,3,wood)
			"LIQUID_MISC":
				_polygon(image,_cut_rect(8,27,16,6,3),wood.lerp(Color("#6a979f"),.62).darkened(.19))
				_fill(image,12,28,8,1,Color("#9cbdbe"))
			"POWDER_MISC":
				_polygon(image,[Vector2i(9,32),Vector2i(12,28),Vector2i(16,25),
					Vector2i(21,28),Vector2i(24,32)],wood)
				_fill(image,14,28,5,1,wood.lightened(.27))
			"BOOK":
				_panel(image,9,24,14,8,wood,0)
				_fill(image,11,25,10,1,wood.lightened(.21))
				_fill(image,11,29,10,2,Color("#d5c5a5"))
				_fill(image,10,25,1,6,wood.darkened(.25))
				_fill(image,14,26,4,1,brass)
			"SCROLL", "SHEET":
				_polygon(image,[Vector2i(9,24),Vector2i(20,24),Vector2i(24,27),
					Vector2i(22,32),Vector2i(10,32),Vector2i(8,29)],Color("#766551"))
				_polygon(image,[Vector2i(10,25),Vector2i(20,25),Vector2i(23,27),
					Vector2i(21,31),Vector2i(11,31),Vector2i(9,29)],Color("#d7c6a3"))
				if kind=="SCROLL":
					_fill(image,9,25,2,6,Color("#ae986e"))
					_fill(image,20,26,2,5,Color("#c3ad83"))
					_fill(image,12,28,7,1,Color("#78584a"))
				else:
					for y in [27,29]:
						_fill(image,13,y,6,1,Color("#99876d"))
			"LOG", "WOOD":
				_panel(image,7,25,18,8,wood,0)
				_fill(image,9,27,12,1,wood.lightened(.26))
				_polygon(image,_cut_rect(20,25,6,8,2),wood.lightened(.22))
				_fill(image,22,27,2,4,wood.darkened(.21))
			"BAR", "BLOCKS":
				var metal := kind=="BAR"
				_polygon(image,[Vector2i(7,27),Vector2i(12,24),Vector2i(25,24),Vector2i(26,28),
					Vector2i(22,32),Vector2i(8,32)],OUTLINE)
				_polygon(image,[Vector2i(8,27),Vector2i(12,25),Vector2i(24,25),Vector2i(22,28),
					Vector2i(9,29)],wood.lightened(.31 if metal else .14))
				_fill(image,9,29,13,2,wood.darkened(.12))
				_line(image,Vector2i(22,29),Vector2i(25,26),2,wood.darkened(.29))
			"THREAD", "CLOTH":
				_panel(image,8,24,16,9,wood,0)
				for y in [26,28,30]:
					_fill(image,12,y,10,1,wood.lightened(.20))
			"CHAIN", "ROPE":
				for xy in [Vector2i(11,27),Vector2i(16,29),Vector2i(21,27)]:
					_polygon(image,_cut_rect(xy.x-3,xy.y-2,7,6,1),wood.darkened(.40))
					_fill(image,xy.x-2,xy.y-1,4,1,wood.lightened(.22))
			"ANVIL":
				_polygon(image,[Vector2i(6,24),Vector2i(25,23),Vector2i(28,26),Vector2i(21,28),
					Vector2i(20,32),Vector2i(11,32),Vector2i(12,29)],OUTLINE)
				_fill(image,9,24,14,2,wood.lightened(.19))
				_fill(image,14,26,7,4,wood.darkened(.18))
				_fill(image,12,30,8,1,wood)
			_:
				_panel(image,10,25,12,8,wood,0)
				_fill(image,13,27,6,1,wood.lightened(.23))
		var texture := ImageTexture.create_from_image(image)
		_silhouettes[texture] = image.get_used_rect()
		_textures[key] = texture
	return _textures[key]

func prop_bounds(texture: Texture2D) -> Rect2:
	return _silhouettes.get(texture,Rect2(Vector2.ZERO,texture.get_size()))

static func _draw_slab(image: Image, tone: Color, subtype: String) -> void:
	if "Sign" in subtype:
		_fill(image,8,25,2,8,tone.darkened(.44))
		_fill(image,22,25,2,8,tone.darkened(.36))
		_panel(image,5,13,22,16,tone.darkened(.12),0)
		_fill(image,8,15,15,1,tone.lightened(.21))
		for x in [8,23]:
			_fill(image,x,17,1,1,Color("#ae9164"))
			_fill(image,x,25,1,1,Color("#ae9164"))
		var ink := tone.darkened(.43)
		if "Leather" in subtype:
			_polygon(image,[Vector2i(11,18),Vector2i(14,17),Vector2i(16,19),Vector2i(20,17),
				Vector2i(21,19),Vector2i(19,22),Vector2i(21,25),Vector2i(17,25),Vector2i(15,23),
				Vector2i(12,25),Vector2i(13,22)],ink)
		else:
			_line(image,Vector2i(11,20),Vector2i(21,20),1,ink)
			_line(image,Vector2i(12,23),Vector2i(19,23),1,ink)
		return
	_panel(image,7,28,18,5,tone.darkened(.23),0)
	_polygon(image,[Vector2i(10,29),Vector2i(10,15),Vector2i(13,11),Vector2i(20,11),
		Vector2i(23,15),Vector2i(22,29)],OUTLINE)
	_polygon(image,[Vector2i(11,28),Vector2i(11,16),Vector2i(14,12),Vector2i(19,12),
		Vector2i(21,15),Vector2i(21,28)],tone)
	_line(image,Vector2i(11,16),Vector2i(14,13),1,tone.lightened(.29))
	for line in 4:
		_fill(image,13,17+line*2,6-line%3,1,tone.darkened(.31))

static func _draw_grille(image: Image, tone: Color, cage: bool) -> void:
	var steel := tone.lerp(Color("#858986"),.58)
	var top := 12 if cage else 15
	if cage:
		_polygon(image,[Vector2i(5,top+3),Vector2i(9,top),Vector2i(26,top),
			Vector2i(29,top+4),Vector2i(24,top+7),Vector2i(6,top+7)],steel.darkened(.27))
		_fill(image,26,top+4,2,17,steel.darkened(.32))
	_panel(image,5,top+3,23,4,steel.darkened(.30),0)
	for x in [6,11,16,21,26]:
		_fill(image,x,top+6,2,24-top,steel.darkened(.37))
		_fill(image,x,top+8,1,22-top,steel.lightened(.14))
	_panel(image,5,30,23,3,steel.darkened(.28),0)
	if cage:
		_fill(image,19,24,3,2,Color("#8e754f"))

static func _draw_well(image: Image, tone: Color) -> void:
	_polygon(image,_cut_rect(4,20,25,13,5),OUTLINE)
	_polygon(image,_cut_rect(5,21,23,11,4),tone.darkened(.18))
	_polygon(image,_cut_rect(5,19,23,10,4),tone.lightened(.18))
	_polygon(image,_cut_rect(8,21,17,6,3),Color("#282a2b"))
	for x in [9,17,24]:
		_fill(image,x,28,1,4,tone.darkened(.41))
	_fill(image,7,9,3,14,Color("#6d5541"))
	_fill(image,23,9,3,14,Color("#504239"))
	_polygon(image,[Vector2i(4,10),Vector2i(9,5),Vector2i(24,5),Vector2i(29,10),
		Vector2i(26,12),Vector2i(6,12)],Color("#51443a"))
	_fill(image,10,6,13,1,Color("#936d50"))
	_fill(image,16,11,1,10,Color("#bbac89"))
	_fill(image,15,20,3,2,Color("#827062"))

static func _draw_workshop(image: Image, tone: Color, subtype: String) -> void:
	var wood := tone.lerp(Color("#8a644a"),.51)
	_legs(image,5,21,22,wood)
	_panel(image,3,17,26,10,wood.darkened(.14),0)
	_polygon(image,[Vector2i(6,14),Vector2i(26,14),Vector2i(29,19),Vector2i(26,22),Vector2i(3,22)],wood)
	_fill(image,5,21,23,1,wood.lightened(.28))
	_fill(image,10,18,10,1,wood.darkened(.30))
	if "Carp" in subtype or "Bow" in subtype:
		_line(image,Vector2i(9,17),Vector2i(19,15),2,Color("#9fa39c"))
		_fill(image,8,17,3,2,Color("#524032"))
	else:
		_polygon(image,_cut_rect(9,13,10,7,2),Color("#7d827e"))
		_fill(image,11,14,5,1,Color("#aaaba1"))
	_fill(image,22,16,3,4,Color("#655444"))

static func _draw_furnace(image: Image, tone: Color) -> void:
	var clay := tone.lerp(Color("#876d5f"),.29)
	_panel(image,6,26,20,7,clay.darkened(.15),0)
	_polygon(image,[Vector2i(7,28),Vector2i(7,18),Vector2i(11,13),Vector2i(12,8),
		Vector2i(21,8),Vector2i(21,14),Vector2i(25,18),Vector2i(25,28)],OUTLINE)
	_polygon(image,[Vector2i(8,27),Vector2i(8,19),Vector2i(13,13),Vector2i(13,9),
		Vector2i(20,9),Vector2i(20,15),Vector2i(24,20),Vector2i(24,27)],clay)
	_fill(image,12,8,9,2,clay.lightened(.19))
	_polygon(image,[Vector2i(11,27),Vector2i(11,22),Vector2i(14,18),Vector2i(19,18),
		Vector2i(22,22),Vector2i(22,27)],Color("#40332d"))
	_line(image,Vector2i(11,22),Vector2i(15,18),1,clay.lightened(.31))
	_fill(image,12,26,9,1,clay.darkened(.36))

static func _draw_vessel(image: Image, wood: Color, barrel: bool) -> void:
	var y := 17 if barrel else 24
	_polygon(image,[Vector2i(9,y+2),Vector2i(13,y),Vector2i(21,y),Vector2i(24,y+3),
		Vector2i(25,29),Vector2i(20,33),Vector2i(12,33),Vector2i(8,30)],OUTLINE)
	_polygon(image,[Vector2i(10,y+3),Vector2i(20,y+2),Vector2i(23,y+4),
		Vector2i(24,29),Vector2i(20,32),Vector2i(12,32),Vector2i(9,29)],wood)
	_fill(image,10,y+4,3,29-y,wood.lightened(.19))
	_fill(image,21,y+4,2,29-y,wood.darkened(.28))
	_polygon(image,_cut_rect(10,y,13,6,2),wood.lightened(.16))
	_polygon(image,_cut_rect(12,y+1,9,3,1),wood.darkened(.32))
	for at in ([y+6,29] if barrel else [30]):
		_fill(image,10,at,14,1,Color("#555650"))
		_fill(image,12,at,7,1,Color("#88877a"))
	if not barrel:
		_line(image,Vector2i(11,y+2),Vector2i(13,y-2),1,Color("#77786d"))
		_line(image,Vector2i(13,y-2),Vector2i(20,y-2),1,Color("#77786d"))
		_line(image,Vector2i(20,y-2),Vector2i(22,y+2),1,Color("#77786d"))

static func _draw_container(image: Image, kind: String, tone: Color, filled: bool) -> void:
	var leather := tone.lerp(Color("#976e4f"),.24)
	match kind:
		"FLASK":
			_polygon(image,[Vector2i(14,20),Vector2i(18,20),Vector2i(19,24),Vector2i(22,27),
				Vector2i(20,32),Vector2i(12,33),Vector2i(10,29),Vector2i(11,26),Vector2i(14,24)],OUTLINE)
			_polygon(image,[Vector2i(15,22),Vector2i(17,22),Vector2i(18,25),Vector2i(21,28),
				Vector2i(19,31),Vector2i(13,32),Vector2i(11,29),Vector2i(12,27)],leather)
			_fill(image,14,20,4,2,Color("#b49a6d"))
			_line(image,Vector2i(13,28),Vector2i(16,26),1,leather.lightened(.23))
		"QUIVER":
			if filled:
				_line(image,Vector2i(16,23),Vector2i(13,16),1,Color("#cdb48a"))
				_line(image,Vector2i(19,23),Vector2i(20,16),1,Color("#ada081"))
			_polygon(image,[Vector2i(12,22),Vector2i(23,21),Vector2i(22,29),Vector2i(14,33),
				Vector2i(11,31)],OUTLINE)
			_polygon(image,[Vector2i(13,23),Vector2i(22,22),Vector2i(21,28),
				Vector2i(15,32),Vector2i(12,30)],leather)
			_line(image,Vector2i(13,24),Vector2i(21,23),1,leather.darkened(.27))
			_line(image,Vector2i(14,29),Vector2i(20,26),1,leather.lightened(.26))
		"BAG":
			_polygon(image,[Vector2i(12,23),Vector2i(19,23),Vector2i(18,26),Vector2i(22,29),
				Vector2i(20,33),Vector2i(11,33),Vector2i(9,30),Vector2i(13,26)],OUTLINE)
			_polygon(image,_cut_rect(11,26,10,6,2),tone)
			_fill(image,12,25,7,1,Color("#bb9d71"))
			_line(image,Vector2i(14,27),Vector2i(12,30),1,tone.lightened(.21))
		_:
			_panel(image,9,22,14,11,leather,0)
			_fill(image,12,21,8,1,leather.darkened(.34))
			_fill(image,12,23,8,2,leather.lightened(.17))
			_fill(image,14,26,4,4,leather.darkened(.21))
			_fill(image,15,27,2,1,Color("#a88b58"))

static func _draw_jewelry(image: Image, kind: String, tone: Color) -> void:
	var metal := tone.lightened(.18)
	match kind:
		"RING":
			_polygon(image,_cut_rect(12,25,9,8,3),OUTLINE)
			_polygon(image,_cut_rect(13,26,7,6,2),metal)
			_fill(image,15,28,3,2,OUTLINE)
			_fill(image,15,25,3,2,metal.lightened(.36))
		"EARRING":
			_line(image,Vector2i(11,24),Vector2i(15,29),1,metal)
			_line(image,Vector2i(18,24),Vector2i(22,29),1,metal)
			_fill(image,13,28,3,3,metal.lightened(.24))
			_fill(image,20,28,3,3,metal.lightened(.27))
		"BRACELET":
			_polygon(image,_cut_rect(8,24,16,9,3),OUTLINE)
			_polygon(image,_cut_rect(9,25,14,7,3),metal)
			_polygon(image,_cut_rect(12,27,8,3,1),OUTLINE)
			_fill(image,12,25,7,1,metal.lightened(.27))
		_:
			_line(image,Vector2i(9,23),Vector2i(16,29),1,metal.darkened(.15))
			_line(image,Vector2i(22,23),Vector2i(16,29),1,metal)
			_polygon(image,_cut_rect(13,27,7,6,2),OUTLINE)
			_polygon(image,_cut_rect(14,28,5,4,1),metal.lightened(.27))

static func _draw_provisions(image: Image, kind: String, tone: Color) -> void:
	var skin := tone.lightened(.14)
	match kind:
		"PLANT", "PLANT_GROWTH":
			_polygon(image,_cut_rect(10,25,12,8,3),OUTLINE)
			_polygon(image,_cut_rect(11,25,10,7,3),tone)
			_fill(image,13,26,4,1,skin.lightened(.12))
			_line(image,Vector2i(15,26),Vector2i(17,22),1,Color("#5e6c47"))
			_fill(image,17,22,4,2,Color("#83975d"))
		"FISH", "FISH_RAW":
			_polygon(image,[Vector2i(8,25),Vector2i(12,27),Vector2i(17,24),Vector2i(22,25),
				Vector2i(25,28),Vector2i(23,31),Vector2i(16,32),Vector2i(12,29),Vector2i(8,32)],
				tone.lerp(Color("#818f8d"),.46))
			_fill(image,16,26,5,1,skin)
			_fill(image,22,27,1,1,OUTLINE)
		"EGG", "SEEDS":
			for at: Vector2i in [Vector2i(12,27),Vector2i(18,28),Vector2i(15,30)]:
				var size := Vector2i(5,6) if kind=="EGG" else Vector2i(3,3)
				_polygon(image,_cut_rect(at.x,at.y-2,size.x,size.y,1),tone.darkened(.24))
				_fill(image,at.x+1,at.y-1,size.x-2,2,skin.lightened(.14))
		_:
			var flesh := tone.lerp(Color("#a96b59"),.39) if kind=="MEAT" else tone
			_polygon(image,[Vector2i(7,29),Vector2i(10,25),Vector2i(19,24),
				Vector2i(24,28),Vector2i(23,32),Vector2i(9,33)],OUTLINE)
			_polygon(image,[Vector2i(8,29),Vector2i(12,26),Vector2i(19,25),
				Vector2i(23,28),Vector2i(21,30),Vector2i(10,31)],flesh)
			_line(image,Vector2i(11,28),Vector2i(17,26),1,flesh.lightened(.29))

static func _draw_door(image: Image, wood: Color, metal: bool) -> void:
	var frame := wood.darkened(.29)
	_panel(image,5,3,22,30,frame,0)
	_fill(image,6,4,19,1,wood.lightened(.18))
	_fill(image,7,6,2,25,wood.darkened(.31))
	_fill(image,9,6,15,25,wood)
	for plank in 4:
		var x := 9+plank*4
		_fill(image,x,6,1,25,wood.darkened(.24))
		_fill(image,x+1,7,1,21,wood.lightened(.15 if plank<2 else .08))
		_line(image,Vector2i(x+2,8+plank*4),Vector2i(x+2,14+plank*4),1,wood.darkened(.12))
	var iron := Color("#777b77").lerp(wood,.44 if metal else .12)
	for y in [10,24]:
		_polygon(image,_cut_rect(8,y,10,3,1),iron.darkened(.36))
		_fill(image,10,y,5,1,iron.lightened(.15))
		_fill(image,15,y+1,1,1,iron)
		if metal:
			_fill(image,18,y,6,2,iron.darkened(.12))
	_fill(image,20,18,3,4,Color("#302821"))
	_fill(image,20,19,2,1,Color("#bda070"))
	_fill(image,21,20,1,1,Color("#615149"))

static func _boulder(image: Image, tone: Color, variant: int) -> void:
	var ridge := 18+variant%3
	_polygon(image,[Vector2i(4,25),Vector2i(8,20),Vector2i(14,17),Vector2i(ridge,16),
		Vector2i(24,19),Vector2i(28,23),Vector2i(27,29),Vector2i(22,32),Vector2i(12,33),
		Vector2i(6,31)],OUTLINE)
	_polygon(image,[Vector2i(5,25),Vector2i(8,22),Vector2i(25,21),Vector2i(27,24),
		Vector2i(26,28),Vector2i(21,31),Vector2i(12,32),Vector2i(7,30)],tone.darkened(.38))
	_polygon(image,[Vector2i(7,24),Vector2i(10,20),Vector2i(15,18),Vector2i(ridge,17),
		Vector2i(23,20),Vector2i(26,23),Vector2i(23,26),Vector2i(15,28),Vector2i(9,27)],tone.lightened(.12))
	_polygon(image,[Vector2i(10,22),Vector2i(15,19),Vector2i(ridge,18),Vector2i(21,20),
		Vector2i(17,22),Vector2i(13,22),Vector2i(11,24)],tone.lightened(.28))
	_line(image,Vector2i(14,26),Vector2i(21,24),1,tone)
	_fill(image,10,29,3,1,tone.darkened(.24))
	_fill(image,20,28,3,1,tone.darkened(.20))

static func _panel(image: Image,x: int,y: int,w: int,h: int,tone: Color,boards: int) -> void:
	if h <= 5:
		_fill(image,x,y,w,h,OUTLINE)
		_fill(image,x+1,y+1,w-2,h-2,tone)
		_fill(image,x+1,y+1,w-2,1,tone.lightened(.22))
		return
	_polygon(image,_cut_rect(x,y,w,h,2),OUTLINE)
	_polygon(image,_cut_rect(x+1,y+1,w-2,h-2,1),tone.darkened(.18))
	_polygon(image,_cut_rect(x+2,y+1,w-4,h-4,1),tone)
	_fill(image,x+3,y+1,w-6,1,tone.lightened(.27))
	_fill(image,x+w-3,y+3,1,h-6,tone.darkened(.35))
	for i in boards:
		var at := x+roundi((i+1.)*w/(boards+1))
		_fill(image,at,y+3,1,h-6,tone.darkened(.30))
		_fill(image,at-1,y+4,1,h-8,tone.lightened(.13))

static func _legs(image: Image,left: int,y: int,width: int,tone: Color) -> void:
	for x in [left,left+width-4]:
		_fill(image,x,y,4,33-y,OUTLINE)
		_fill(image,x+1,y,2,32-y,tone.darkened(.28))
		_fill(image,x+1,y,1,31-y,tone.lightened(.13))

static func _draw_weapon(image: Image, grip: Vector2i, tip: Vector2i, kind: String, metal: Color) -> void:
	var vec := Vector2(tip-grip)
	var across := Vector2i(Vector2(-vec.y,vec.x).normalized()*4.0)
	var wood := Color("#8c6445")
	if kind.ends_with("CROSSBOW"):
		_line(image,grip,tip,4,OUTLINE)
		_line(image,grip,tip,2,wood)
		var end := Vector2i(Vector2(grip)+vec*.7)
		_line(image,end-across,end+across,3,OUTLINE)
		_line(image,end-across,end+across,1,metal.lightened(.19))
	elif kind.ends_with("BOW"):
		var center := grip if vec.length()<12 else Vector2i((Vector2(tip+grip)*.5).round())
		var length := Vector2i(vec.normalized()*7.0)
		var inset := Vector2i(Vector2(-length.y,length.x).normalized()*3.1)
		var upper := center+length-inset
		var lower := center-length-inset
		var upper_limb := center+Vector2i((Vector2(length)*.59).round())
		var lower_limb := center-Vector2i((Vector2(length)*.59).round())
		var stave := metal.lerp(wood,.24)
		_line(image,upper,lower,1,Color("#a59478"))
		_line(image,lower,lower_limb,2,OUTLINE)
		_line(image,lower_limb,upper_limb,3,OUTLINE)
		_line(image,upper_limb,upper,2,OUTLINE)
		_line(image,lower,lower_limb,1,stave)
		_line(image,lower_limb,upper_limb,1,stave.lightened(.20))
		_line(image,upper_limb,upper,1,stave)
	elif kind.ends_with("AXE") or kind.ends_with("HAMMER") or kind.ends_with("PICK"):
		_line(image,grip,tip,3,OUTLINE)
		_line(image,grip,tip,1,wood.lightened(.22))
		_line(image,tip-across/2,tip+across,4,OUTLINE)
		_line(image,tip-across/2,tip+across,2,metal.lightened(.21))
	elif kind=="AMMO" or "ARROW" in kind or "BOLT" in kind:
		_line(image,grip,tip,2,wood)
		_line(image,tip-Vector2i(vec.normalized()*3.0),tip,2,metal.lightened(.28))
		_line(image,grip,grip+Vector2i(2,2),2,Color("#cac3ad"))
	else:
		var base := grip+Vector2i(vec.normalized()*3.0)
		_line(image,grip,tip,4,OUTLINE)
		_line(image,grip,base,2,wood.lightened(.12))
		_line(image,base,tip,2,metal.lightened(.20))
		_line(image,base-across/2,base+across/2,1,Color("#d3ab70"))

static func _draw_shield(image: Image, at: Vector2i, tone: Color) -> void:
	var x := at.x
	var y := at.y
	_polygon(image,_cut_rect(x-6,y-6,12,12,3),OUTLINE)
	_polygon(image,_cut_rect(x-5,y-5,10,10,2),tone)
	_fill(image,x-3,y-4,6,1,tone.lightened(.29))
	_fill(image,x-1,y-1,3,3,tone.lightened(.27))
	_fill(image,x,y+3,3,1,tone.darkened(.28))

static func _clothing(image: Image, kind: String, tone: Color) -> void:
	match kind:
		"ARMOR":
			_polygon(image,[Vector2i(7,24),Vector2i(13,22),Vector2i(19,22),Vector2i(25,24),
				Vector2i(23,28),Vector2i(21,27),Vector2i(21,33),Vector2i(11,33),
				Vector2i(11,27),Vector2i(9,28)],OUTLINE)
			_panel(image,10,23,12,9,tone,0)
		"HELM":
			_panel(image,10,23,12,9,tone,0)
			_fill(image,14,28,7,2,tone.darkened(.56))
		_:
			for x in [10,16]:
				_panel(image,x,24,6,9,tone,0)
				_fill(image,x+1,30,5,1,tone.lightened(.19))

static func _tree(image: Image, variant: int) -> void:
	var green := Color("#52684e").lerp(Color("#737c52"),float(variant%5)/5.0)
	var branch := Color("#635041")
	var bias := variant%3-1
	_polygon(image,[Vector2i(10,34),Vector2i(14,30),Vector2i(14+bias,23),Vector2i(16+bias,14),
		Vector2i(20+bias,15),Vector2i(19,27),Vector2i(20,31),Vector2i(24,34),
		Vector2i(18,33),Vector2i(15,35)],Color("#35322a"))
	_line(image,Vector2i(15,32),Vector2i(17+bias,21),2,branch.lightened(.28))
	_line(image,Vector2i(18,31),Vector2i(17+bias,22),1,branch)
	_line(image,Vector2i(16,27),Vector2i(10+bias,20),2,branch)
	_line(image,Vector2i(18,26),Vector2i(23+bias,19),2,branch.darkened(.11))
	_polygon(image,[Vector2i(1,17),Vector2i(3,12),Vector2i(7,10),Vector2i(9,5),
		Vector2i(14,4),Vector2i(17+bias,2),Vector2i(23,5),Vector2i(25,8),Vector2i(29,11),
		Vector2i(31,17),Vector2i(29,22),Vector2i(25,26),Vector2i(20,25),Vector2i(16,28),
		Vector2i(12,25),Vector2i(7,25),Vector2i(3,22)],green.darkened(.51))
	_polygon(image,[Vector2i(2,17),Vector2i(5,12),Vector2i(9,10),Vector2i(11,6),
		Vector2i(17+bias,4),Vector2i(23,7),Vector2i(27,10),Vector2i(29,16),Vector2i(28,21),
		Vector2i(22,24),Vector2i(16,25),Vector2i(10,23),Vector2i(6,23),Vector2i(3,20)],green.darkened(.16))
	_polygon(image,[Vector2i(4,14),Vector2i(8,11),Vector2i(11,7),Vector2i(16+bias,5),
		Vector2i(22,8),Vector2i(23,12),Vector2i(21,15),Vector2i(16,16),Vector2i(13,19),
		Vector2i(7,20),Vector2i(4,18)],green)
	_polygon(image,[Vector2i(18,17),Vector2i(22,12),Vector2i(26,12),Vector2i(28,16),
		Vector2i(27,20),Vector2i(23,23),Vector2i(19,22)],green.darkened(.12))
	var rng := RandomNumberGenerator.new()
	rng.seed = 117*variant+18
	for i in 36:
		var at := Vector2i(rng.randi_range(4,27),rng.randi_range(6,23))
		var tone := image.get_pixelv(at)
		if tone.a>0.0 and tone.g>=green.g*.75:
			var gleam := tone.lightened(.13+float(23-at.y)*.005) if i%3!=0 else tone.darkened(.17)
			_fill(image,at.x,at.y,1+int(i%5==0),1,gleam)

static func _animal(image: Image, species: String, variant: int, winged: bool) -> void:
	var horse := species.contains("HORSE") or species.contains("DONKEY") or species.contains("MULE")
	var cat := species.contains("CAT")
	var goat := "GOAT" in species or "DEER" in species
	var cattle := "COW" in species or "YAK" in species
	var dark_fur := species.contains("DOG") or cat or horse
	var furry := Color("#92755a") if dark_fur else (Color("#a6a092") if goat else Color("#b4a087"))
	var fur := furry.darkened(.07*(variant%3))
	var small := cat or species.contains("RABBIT") or species.contains("RAT")
	var head_y := 22 if small else (13 if horse else 16)
	var body_y := 25 if small else (19 if horse else 21)
	if winged:
		_polygon(image,[Vector2i(6,23),Vector2i(11,24),Vector2i(16,22),Vector2i(20,23),
			Vector2i(25,25),Vector2i(24,29),Vector2i(17,32),Vector2i(10,29)],OUTLINE)
		_polygon(image,[Vector2i(9,25),Vector2i(16,23),Vector2i(22,24),Vector2i(23,28),
			Vector2i(17,30),Vector2i(11,28)],fur)
		_line(image,Vector2i(12,25),Vector2i(18,28),1,fur.darkened(.23))
		_line(image,Vector2i(14,24),Vector2i(19,26),1,fur.lightened(.20))
		_polygon(image,_cut_rect(19,19,7,8,2),fur.lightened(.19))
		_fill(image,25,22,3,1,Color("#cba168"))
		_fill(image,23,21,1,1,OUTLINE)
		_fill(image,15,31,2,2,Color("#b58a52"))
		_fill(image,19,31,2,2,Color("#b58a52"))
		return
	for x in [10,22,8,24]:
		var far: bool = x in [10,22]
		var ankle := Vector2i(x-1,32 if far else 33)
		var knee := Vector2i(x if x>15 else x-2,mini(32,body_y+8))
		_limb(image,Vector2i(x,body_y+4),knee,ankle,3 if not horse and not small else 2,fur.darkened(.41 if far else .24))
		_fill(image,ankle.x-1,ankle.y,2,1,Color("#4d4035"))
	_polygon(image,[Vector2i(5,body_y+4),Vector2i(6,body_y+1),Vector2i(10,body_y),
		Vector2i(21,body_y-1),Vector2i(25,body_y+2),Vector2i(25,body_y+6),
		Vector2i(20,body_y+8),Vector2i(9,body_y+8)],OUTLINE)
	_polygon(image,[Vector2i(6,body_y+4),Vector2i(9,body_y+1),Vector2i(19,body_y),
		Vector2i(23,body_y+2),Vector2i(23,body_y+5),Vector2i(19,body_y+7),Vector2i(9,body_y+6)],fur)
	_line(image,Vector2i(9,body_y+2),Vector2i(18,body_y+1),1,fur.lightened(.15))
	_line(image,Vector2i(10,body_y+6),Vector2i(19,body_y+6),1,fur.darkened(.19))
	if cattle:
		_polygon(image,_cut_rect(12,body_y+1,6,5,1),fur.darkened(.38))
	var tail := fur.darkened(.30)
	if horse:
		_line(image,Vector2i(7,body_y+1),Vector2i(3,body_y+8),3,tail)
		_line(image,Vector2i(19,body_y+1),Vector2i(24,head_y+3),8,OUTLINE)
		_line(image,Vector2i(20,body_y),Vector2i(24,head_y+3),5,fur)
		_line(image,Vector2i(19,body_y),Vector2i(22,head_y+1),2,tail)
	else:
		_line(image,Vector2i(7,body_y+2),Vector2i(3,body_y-3),2,tail)
	var face := fur.lightened(.15)
	_polygon(image,[Vector2i(22,head_y),Vector2i(26,head_y),Vector2i(29,head_y+4),
		Vector2i(31,head_y+6),Vector2i(29,head_y+8),Vector2i(25,head_y+8),Vector2i(21,head_y+5)],OUTLINE)
	_polygon(image,[Vector2i(23,head_y+1),Vector2i(26,head_y+1),Vector2i(28,head_y+4),
		Vector2i(29,head_y+6),Vector2i(26,head_y+7),Vector2i(22,head_y+5)],face)
	_fill(image,26,head_y+3,1,1,OUTLINE)
	_fill(image,28,head_y+6,2,1,face.darkened(.35))
	if goat or cattle:
		_line(image,Vector2i(24,head_y+2),Vector2i(21,head_y-3),1,Color("#cfc2a0"))
		_line(image,Vector2i(27,head_y+1),Vector2i(25,head_y-4),1,Color("#cfc2a0"))
	elif cat:
		_line(image,Vector2i(22,head_y),Vector2i(22,head_y-3),2,tail)
		_line(image,Vector2i(27,head_y),Vector2i(28,head_y-3),2,tail)
	else:
		_fill(image,23,head_y-2,2,4,fur.darkened(.17))

static func _fill(image: Image,x: int,y: int,w: int,h: int,color: Color) -> void:
	if w <= 0 or h <= 0:
		return
	var rect := Rect2i(x,y,w,h).intersection(Rect2i(Vector2i.ZERO,image.get_size()))
	if rect.has_area():
		image.fill_rect(rect,color)

static func _polygon(image: Image, points: Array, color: Color) -> void:
	var first: Vector2i = points.front()
	var minimum := first
	var maximum := first
	for point: Vector2i in points:
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	for y in range(maxi(0,minimum.y),mini(image.get_height(),maximum.y)):
		for x in range(maxi(0,minimum.x),mini(image.get_width(),maximum.x)):
			var inside := false
			var previous: Vector2i = points.back()
			for point: Vector2i in points:
				if (point.y>y) != (previous.y>y) and x < float(previous.x-point.x)*float(y-point.y)/float(previous.y-point.y)+point.x:
					inside = not inside
				previous = point
			if inside:
				image.set_pixel(x,y,color)
