extends RefCounted

const GRID := Vector2(32,24)
const SHADOW := Color("#1d2835")
const CONTACT := Color("#251d24")
const CLOUD_SHADE := Color("#283541")
const CLOUD_SIZE := 256
const CLOUD_SCALE := 3.0

var outside := Color.WHITE
var inside := Color.WHITE
var cast := Vector2(16,10)
var sun_strength := .29
var cloud_strength := 0.0
var cloud_texture: Texture2D
var _masks := {}
var _wall_contacts := {}
var _contact: Texture2D
var _cloud_noise: Image
var _cloud_mask: Image
var _cloud_style := 0
var _cloud_drift := Vector2(26,41)

func update(environment: Dictionary) -> void:
	var minute := clampf(float(environment.get("minute_of_day",910)),0.0,1439.0)
	var angle := (minute/60.0-6.0)*PI/12.0
	var sun := maxf(0.0,sin(angle))
	var daylight := smoothstep(-.18,.45,sin(angle))
	var warm := (1.0-smoothstep(.07,.61,sun))*daylight
	var cloud := .55 if str(environment.get("weather","None")).to_upper() in ["RAIN","SNOW"] else 1.0
	var sky := Color("#c5d6ef").lerp(Color("#fff7e7"),daylight)
	outside = sky.lerp(Color("#ffe1bf"),warm*.52)
	outside = outside.darkened((1.0-daylight)*.41+(1.0-cloud)*.12)
	outside *= Color.WHITE.lerp(Color(1.12,1.09,1.03),daylight*cloud)
	inside = Color("#7f8397").lerp(Color("#c2b6a5"),daylight)
	var sweep := (1.0-sun*.29)
	cast = Vector2(roundf(-cos(angle)*30.0*sweep/2.0)*2.0,roundf((22.0-10.0*sun)/2.0)*2.0)
	sun_strength = (.21+.27*smoothstep(.0,.58,sun))*daylight*cloud
	var sky_layers: Dictionary = environment.get("clouds",{})
	var cumulus := int(sky_layers.get("cumulus",0))
	var stratus := int(sky_layers.get("stratus",0))
	var cirrus := bool(sky_layers.get("cirrus",false))
	var style := 3 if stratus>0 else (2 if cumulus>1 else (1 if cumulus>0 else (4 if cirrus else 0)))
	var intensity: float = [.0,.25,.28,.22,.11][style]
	cloud_strength = intensity*daylight*lerpf(.5,1.0,sun)*cloud
	if style != _cloud_style and style != 0:
		_build_cloud_texture(style)

func advance(delta: float) -> void:
	_cloud_drift = (_cloud_drift+Vector2(7.2,2.4)*delta).posmod(CLOUD_SIZE*CLOUD_SCALE)

func cloud_source(world: Vector2) -> Vector2:
	return (world-_cloud_drift.floor()-cast*2.0)/CLOUD_SCALE

func shade_under_cloud(world: Vector2) -> float:
	if cloud_strength <= .001:
		return 0.0
	var source := Vector2i(cloud_source(world).posmod(CLOUD_SIZE).floor())
	return _cloud_mask.get_pixelv(source).a*cloud_strength

func shelter_light(exposure: float) -> Color:
	return inside.lerp(outside*Color("#f5e9d2"),exposure)

func _build_cloud_texture(style: int) -> void:
	if _cloud_noise == null:
		var noise := FastNoiseLite.new()
		noise.seed = 917
		noise.frequency = .023
		noise.fractal_octaves = 3
		noise.fractal_gain = .42
		_cloud_noise = noise.get_seamless_image(CLOUD_SIZE,CLOUD_SIZE)
	var edge: float = [.0,.52,.46,.35,.53][style]
	var feather := .23 if style==3 else .18
	_cloud_mask = Image.create_empty(CLOUD_SIZE,CLOUD_SIZE,false,Image.FORMAT_RGBA8)
	for y in CLOUD_SIZE:
		for x in CLOUD_SIZE:
			var sample_y := y*2%CLOUD_SIZE if style==4 else y
			var density := _cloud_noise.get_pixel(x,sample_y).r
			var opacity := smoothstep(edge,edge+feather,density)
			_cloud_mask.set_pixel(x,y,Color(1,1,1,opacity))
	cloud_texture = ImageTexture.create_from_image(_cloud_mask)
	_cloud_style = style

func ground_shadow(walls: int, trees: int) -> Texture2D:
	var key := Vector4i(walls,trees,int(cast.x),int(cast.y))
	if _masks.has(key):
		return _masks[key]
	if _masks.size() >= 224:
		_masks.clear()
	var image := Image.create_empty(int(GRID.x),int(GRID.y),false,Image.FORMAT_RGBA8)
	var stride := image.get_width()+2
	var samples := PackedFloat32Array()
	samples.resize(stride*(image.get_height()+2))
	for y in image.get_height()+2:
		for x in stride:
			samples[y*stride+x] = _occlusion(Vector2(x-.5,y-.5),walls,trees)
	for y in image.get_height():
		for x in image.get_width():
			var center := (y+1)*stride+x+1
			var opacity := samples[center]*.56
			opacity += (samples[center-1]+samples[center+1]+samples[center-stride]+samples[center+stride])*.11
			if opacity>0.0:
				image.set_pixel(x,y,Color(1,1,1,opacity))
	var texture := ImageTexture.create_from_image(image)
	_masks[key] = texture
	return texture

func cast_opacity(at: Vector2, walls: int, trees: int) -> float:
	var edge := cast.normalized().orthogonal()*1.45
	return _occlusion(at,walls,trees)*.50 + (_occlusion(at-edge,walls,trees)+_occlusion(at+edge,walls,trees))*.25

func _occlusion(at: Vector2, walls: int, trees: int) -> float:
	for i in range(1,13):
		var distance := float(i)/12.0
		var pos := at-cast*distance
		var cell := Vector2i((pos/GRID).floor())
		if absi(cell.x)>1 or absi(cell.y)>1:
			continue
		var bit := 1 << (cell.x+1+(cell.y+1)*3)
		if (walls & bit) != 0:
			return 1.0-smoothstep(.80,1.03,distance)*.70
		if distance>.78 or (trees & bit)==0:
			continue
		var local := pos-Vector2(cell)*GRID-GRID*.5
		if (local/Vector2(13,9)).length_squared() < 1.0:
			return .63*(1.0-smoothstep(.47,.83,distance))
	return 0.0

func wall_contact(edges: int) -> Texture2D:
	if _wall_contacts.has(edges):
		return _wall_contacts[edges]
	var image := Image.create_empty(int(GRID.x),int(GRID.y),false,Image.FORMAT_RGBA8)
	for y in image.get_height():
		for x in image.get_width():
			var distances := Vector4(y+.5,GRID.x-x-.5,GRID.y-y-.5,x+.5)
			var opacity := 0.0
			for side in 4:
				if (edges & (1 << side)) != 0:
					var fade := 1.0-smoothstep(.0,6.5,distances[side])
					opacity += (1.0-opacity)*fade*(.60 if side==0 else .47)
			if opacity>.0:
				image.set_pixel(x,y,Color(1,1,1,opacity))
	var texture := ImageTexture.create_from_image(image)
	_wall_contacts[edges] = texture
	return texture

func contact_texture() -> Texture2D:
	if _contact:
		return _contact
	var image := Image.create_empty(24,12,false,Image.FORMAT_RGBA8)
	for y in 12:
		for x in 24:
			var offset := (Vector2(x+.5,y+.5)-Vector2(12,6))/Vector2(12,6)
			var opacity := 1.0-smoothstep(.27,1.0,offset.length())
			image.set_pixel(x,y,Color(1,1,1,roundf(opacity*6.0)/6.0))
	_contact = ImageTexture.create_from_image(image)
	return _contact
