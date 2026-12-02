extends Control

signal target_selected

const COLORS := {"~":Color("#3f647b"),"f":Color("#3e6455"),"g":Color("#708459"),
	"^":Color("#978a78"),"h":Color("#7c7958"),"d":Color("#a6825a"),"i":Color("#93afb1"),
	"s":Color("#536f6f"),".":Color("#67796e")," ":Color("#19262c")}
const MARK := Color("#e8b674")
const PLAYER := Color("#9ce0da")

var _atlas := {}
var _texture: ImageTexture
var _position := Vector2.ZERO
var _target := Vector2.ZERO
var _center := Vector2.ZERO
var _has_position := false
var _has_target := false
var _selected := false
var _mode := "player"
var _span := 20.0
var _draw_span := 20.0
var _map_offset := Vector2.ZERO
var _cell := 1.0
var _press := Vector2.ZERO
var _panning := false

func _ready() -> void:
	custom_minimum_size = Vector2(510,350)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	resized.connect(queue_redraw)

func update_atlas(data: Dictionary, nav: Dictionary, target: Array, selected: bool) -> void:
	if not data.is_empty() and (data.get("revision") != _atlas.get("revision") or data.get("width") != _atlas.get("width")):
		_atlas = data
		var image := Image.create(int(data["width"]),int(data["height"]),false,Image.FORMAT_RGB8)
		var rows: Array = data.get("rows", [])
		for y in rows.size():
			var row := str(rows[y])
			for x in row.length():
				image.set_pixel(x,y,COLORS.get(row[x],COLORS["."]))
		_texture = ImageTexture.create_from_image(image)
	_has_position = nav.has("x") and nav.has("y")
	if _has_position:
		_position = Vector2(float(nav["x"]),float(nav["y"]))
	_has_target = target.size() == 2
	if _has_target:
		_target = Vector2(float(target[0])+.5,float(target[1])+.5)
	_selected = selected
	queue_redraw()

func center_player() -> void:
	_mode = "player"
	queue_redraw()

func center_target() -> void:
	_mode = "target"
	queue_redraw()

func zoom(factor: float) -> void:
	_span = clampf(_draw_span * factor, 5, 700)
	_mode = "manual"
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#141f27"))
	if not _has_position:
		return
	_draw_span = _span
	if _mode == "player":
		_center = _position
	elif _mode == "target" and _has_target:
		_center = (_position+_target) * .5
		_draw_span = maxf(_span,maxf(absf(_position.x-_target.x)+5.0,(absf(_position.y-_target.y)+5.0)*size.x/maxf(size.y,1.0)))
	_cell = size.x/maxf(_draw_span,1.0)
	_map_offset = size * .5 - _center * _cell
	if _texture:
		draw_texture_rect(_texture,Rect2(_map_offset,_texture.get_size()*_cell),false)
	if _cell > 14.0:
		for x in range(ceili(size.x/_cell)+1):
			var px := fposmod(_map_offset.x,_cell) + x*_cell
			draw_line(Vector2(px,0),Vector2(px,size.y),Color("#15232c37"))
		for y in range(ceili(size.y/_cell)+1):
			var py := fposmod(_map_offset.y,_cell) + y*_cell
			draw_line(Vector2(0,py),Vector2(size.x,py),Color("#15232c37"))
	var here := _map_offset+_position*_cell
	if _has_target:
		var there := _map_offset+_target*_cell
		if _selected:
			draw_dashed_line(here,there,MARK,2.0,6.0)
		var r := 10.0 if _selected else 8.0
		draw_colored_polygon(PackedVector2Array([there+Vector2(0,-r),there+Vector2(r,0),there+Vector2(0,r),there+Vector2(-r,0)]), MARK)
	draw_circle(here,7,Color("#142029"))
	draw_circle(here,5,PLAYER)
	draw_rect(Rect2(Vector2(8,8),Vector2(47,25)),Color("#141f27dd"))
	draw_string(get_theme_default_font(),Vector2(16,26),"↑ 北",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("#dbe7e5"))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(1.0/1.17)
			accept_event()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.17)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press = event.position
				_panning = false
			elif not _panning and _has_target and event.position.distance_to(_map_offset+_target*_cell) < 18:
				target_selected.emit()
			accept_event()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if event.position.distance_to(_press) > 4 or _panning:
			_panning = true
			_mode = "manual"
			_span = _draw_span
			_center -= event.relative/maxf(_cell,.001)
			queue_redraw()
		accept_event()
