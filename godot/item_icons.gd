extends RefCounted

const COLORS := { "#":"#282526", "s":"#728087", "S":"#b6c0b6", "w":"#78513c", "W":"#ad7950",
	"g":"#bc8b4d", "G":"#e7c488", "c":"#638681", "C":"#9cc0aa", "r":"#9f6359", "R":"#c98164", "i":"#efe0bf"}
const ICONS := {
	"menu":["....####....","...#GggG#...","..#GgWwgG#..",".#GgwGGwgG#.",".#GwwGGwwG#.",".#GwGiiGwG#.",".#GwGiiGwG#.",".#GwwGGwwG#.",".#GgwGGwgG#.","..#GgwwgG#..","...#GggG#...","....####...."],
	"rest":["............",".....###....","...##Gg#....","..#GiG#.....","..#iGg#.....",".#iGGg#.....",".#iGGgg##...",".#GiGGGgg##.","..#GGgGgg#..","...######...","............","............"],
	"lamp":["....####....","...#GgiG#...","...#gWWg#...","..##wGGw##..","..#GgiiGg#..","..#gGiGgg#..","..#gGggwg#..","..##wwwg##..","...#ggWg#...","....####....","............","............"],
	"weapon":[".........##.","........#S#.",".......#Ss#.","......#Ss#..",".....#Ss#...","....#Ss#....","...#Ss#.....",".##gG#......",".#Gg##......","..#W#.......",".#W#........",".##........."],
	"shield":["............","...######...","..#GGGGgg#..",".#GwwwwWgG#.",".#GwWwwWgG#.",".#GwwgwwgG#.",".#GwgGgwgG#.","..#wwgwwg#..","..#GwwgGg#..","...#GGgg#...","....#gg#....",".....##....."],
	"clothes":["..##....##..",".#CC####CC#.","#CCcSSSccCC#","#CccSSScccC#",".##csSsc##..","..#csSsc#...","..#ccccc#...","..#ggGgg#...","..#ccccc#...","..#ccccc#...","...#####....","............"],
	"helm":["............","....####....","...#SSSs#...","..#SSsSss#..","..#SscssS#..",".#SSSssSss#.",".#S#s##s#s#.","..#s#w#s##..","..#s###s#...","..##...##...","............","............"],
	"boots":["............","..###.###...","..#W#.#W#...","..#w#.#w#...","..#w#.#w#...",".##w###w##..",".#Ww#.#Ww#..","##ww###ww##.","#Wwww#Wwww#.","###########.","............","............"],
	"pack":["....####....","...#WwwW#...","..#WwwwwW#..","..#WwGGwW#..",".##WwwwwW##.",".#wWwwwwWw#.",".#wWwwwgWw#.",".##WgGgwW##.","..#WgGgwW#..","..#wwwwww#..","...######...","............"],
	"food":["............","......##....","....##Cc#...","..##CCc#....",".#RRrrRC#...","#RRrwrRRr#..","#RrrrrrRr#..","#Rrrrrrrr#..",".#Rrrrrr#...","..######....","............","............"],
	"drink":[".....###....",".....#G#....","....#ww#....","...#WwwW#...","..#WccwwW#..","..#WcCcwW#..","..#WcCcwW#..","..#WcccwW#..","...#WwwW#...","....####....","............","............"],
	"ammo":[".........##.","........#S#.",".......#is#.","......#GW#..",".....#GW#...","....#GW#....","...#GW#.....","..#GW#......",".#Cw#.......",".#cc#.......",".##.........","............"],
	"coin":["............","....####....","..##GGgG##..","..#GiGGGg#..",".#GiiGGGgg#.",".#GiiGGGgg#.",".#GGGGGggg#.","..#Gggggg#..","..##gggg##..","....####....","............","............"],
	"book":["............","..#######...","..#RrrrRr#..","..#RiirRr#..","..#RirwRr#..","..#RrrrRr#..","..#RrrrRr#..","..#RrrrRr#..","..#iiiiiw#..","..########..","............","............"],
	"tool":[".....###....","...##SSs#...","...#SSss##..","...#Ssss#...","....#GW#....","....#GW#....","...#GW#.....","..#GW#......","..#Ww#......",".#Ww#.......",".###........","............"],
	"map":["............","..###.###...","..#i###i##..",".#iG#iGcG#..",".#icCCiGi#..",".#iGcGiic#..",".##cGiGii#..","..#G###i##..","..###.###...","............","............","............"],
	"item":["............","............","....####....","..##wGGw##..","..#GWwwWg#..",".#GWwwwwWg#.",".#GwwWwwwg#.",".#GwwwwWwg#.","..#Gggggg#..","...######...","............","............"]
}
const KINDS := {"WEAPON":"weapon","SHIELD":"shield","ARMOR":"clothes","PANTS":"clothes","GLOVES":"clothes",
	"HELM":"helm","SHOES":"boots","BACKPACK":"pack","BOX":"pack","BAG":"pack","QUIVER":"pack",
	"DRINK":"drink","LIQUID_MISC":"drink","FLASK":"drink","AMMO":"ammo","COIN":"coin","GEM":"coin",
	"BOOK":"book","TOOL":"tool","FOOD":"food","MEAT":"food","PLANT":"food","PLANT_GROWTH":"food",
	"FISH":"food","EGG":"food","CROWN":"helm","RING":"coin","EARRING":"coin","AMULET":"coin",
	"BRACELET":"coin","SCEPTER":"tool","FIGURINE":"item"}

var _icons: Dictionary = {}

func get_icon(kind: String) -> Texture2D:
	var name: String = KINDS.get(kind,kind)
	if not ICONS.has(name):
		name = "item"
	if not _icons.has(name):
		var art: Array = ICONS[name]
		var image := Image.create_empty(12,12,false,Image.FORMAT_RGBA8)
		for y in art.size():
			for x in art[y].length():
				var value: String = art[y][x]
				if COLORS.has(value):
					image.set_pixel(x,y,Color(COLORS[value]))
		_icons[name] = ImageTexture.create_from_image(image)
	return _icons[name]
