extends RefCounted

const DIRECTIONS := [Vector2i(0,-1),Vector2i(1,-1),Vector2i(1,0),Vector2i(1,1),
	Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0),Vector2i(-1,-1)]

static func snapshot() -> Dictionary:
	var tiles: Array = []
	var pos := [12,16,2]
	for x in range(4,23):
		for y in range(6,22):
			var edge := x == 4 or x == 22 or y == 6 or y == 21
			var gap := y == 6 and x in [14,15]
			var wall := edge and not gap
			var category := "CONSTRUCTION" if y < 18 else "SOIL"
			tiles.append([x,y,2,"WALL" if wall else "FLOOR",category,0,0,"masonry" if wall else "flagstone"])
			if wall or (y < 11 and x < 8):
				tiles.append([x,y,3,"WALL" if wall else "FLOOR","CONSTRUCTION",0,0,"masonry"])
	for x in range(13,23):
		for y in range(4,6):
			tiles.append([x,y,2,"FLOOR","GRASS_DARK",0,0,"grass"])
	var parts := {"HD":{"id":3,"label":"头部"},"UB":{"id":0,"label":"上身"},"LB":{"id":1,"label":"下身"},
		"NK":{"id":2,"label":"颈部"},"LUA":{"id":5,"label":"左上臂"},"RUA":{"id":4,"label":"右上臂"},
		"LH":{"id":9,"label":"左手"},"RH":{"id":8,"label":"右手"}}
	var adventurer := ["player",21,pos[0],pos[1],2,"旅行者","person",{"species":"DWARF","parts":parts,
		"held":[{"id":75,"hand":"left","kind":"WEAPON","subtype":"ITEM_WEAPON_BOW","material":"oak"}]}]
	return {"session":"preview","ack":0,"ready":true,"pos":pos,"tiles":tiles,"player":adventurer,
		"ranged":{"id":75,"name":"橡木猎弓","loaded":true,"reserve":28},
		"entities":[
			["unit",27,12,12,2,"旅店主人","person",{"species":"DWARF","parts":parts}],
			["unit",28,10,11,2,"商旅","person",{"species":"HUMAN","parts":parts}],
			["fixture",41,9,13,2,"橡木餐桌","TABLE",{"material":"oak"}],
			["fixture",42,9,14,2,"橡木椅","CHAIR",{"material":"oak"}],
			["fixture",43,15,12,2,"酒桶","BARREL",{"material":"oak"}],
			["fixture",44,17,11,2,"橡木柜","CABINET",{"material":"oak"}],
			["fixture",45,20,10,2,"松木床","BED",{"material":"oak"}],
			["fixture",46,7,10,2,"木箱","CHEST",{"material":"oak"}],
			["display",47,9,13,2,"皮装手记","BOOK",{"material":"vellum"}],
			["display",48,9,13,2,"杯子","GOBLET",{"material":"brass"}],
			["item",49,13,14,2,"铁制短剑","WEAPON",{"material":"steel","subtype":"ITEM_WEAPON_SHORT_SWORD"}],
			["unit",50,15,10,2,"猎犬","animal",{"parts":parts}]
		],"materials":{
			"oak":{"color":[.46,.26,.13]},"flagstone":{"color":[.39,.34,.28]},"masonry":{"color":[.43,.39,.36]},
			"grass":{"color":[.33,.42,.20]},"brass":{"color":[.78,.49,.22]},
			"steel":{"color":[.55,.62,.67]},"vellum":{"color":[.49,.21,.16]}
		}}

static func move(state: Dictionary,direction: int) -> Dictionary:
	var current: Array = state["pos"].duplicate()
	var candidate: Vector2i = Vector2i(int(current[0]),int(current[1])) + DIRECTIONS[direction]
	for row: Array in state["tiles"]:
		if int(row[0]) == candidate.x and int(row[1]) == candidate.y and int(row[2]) == int(current[2]) and row[3] == "FLOOR":
			current[0] = candidate.x
			current[1] = candidate.y
			state["pos"] = current
			state["ack"] += 1
			break
	return state
