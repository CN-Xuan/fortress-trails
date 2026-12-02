extends RefCounted

static func snapshot() -> Dictionary:
	var tiles := []
	var width := 27
	var depth := 21
	for y in depth:
		for x in width:
			if (x == 0 or x == width-1) and (y < 2 or y > depth-3):
				continue
			var under_roof := x>=5 and x<=14 and y>=3 and y<=10
			var wall := under_roof and (x in [5,14] or y in [3,10]) and Vector2i(x,y)!=Vector2i(10,10)
			var inn := under_roof and not wall
			var street := y in [11,12,13] or x in [15,16]
			var courtyard := x>=18 and x<=24 and y>=5 and y<=10
			var tree := Vector2i(x,y) in [Vector2i(3,5),Vector2i(3,9),Vector2i(2,16),Vector2i(4,18),Vector2i(20,15),Vector2i(25,15),Vector2i(22,17),Vector2i(17,3)]
			var shape := "WALL" if wall or tree else "FLOOR"
			var floor := "WOOD" if inn else ("CONSTRUCTION" if wall or courtyard else ("STONE" if street else "GRASS_DARK"))
			if tree:
				floor = "TREE"
			var puddle := x>=18 and x<=24 and y>=16 and y<=19 and absf(x-21.5)+absf(y-17.5)<4
			var material := "granite" if wall else ("cobble" if street or courtyard else ("floorboards" if inn else ""))
			tiles.append([x,y,0,shape,floor,3 if puddle else 0,0,material])
			if under_roof:
				tiles.append([x,y,1,"FLOOR","CONSTRUCTION",0,0])
	var entities := [
		["fixture",601,10,10,0,"橡木门","DOOR",{"closed":false,"turn":1}],
		["fixture",602,6,5,0,"白蜡木床","BED",{"material":"ash"}],
		["fixture",603,7,4,0,"橡木衣柜","CABINET",{"storage":true,"material":"oak"}],
		["fixture",604,11,6,0,"胡桃木圆桌","TABLE",{"material":"walnut"}],
		["fixture",605,12,6,0,"橡木椅","CHAIR",{"material":"oak"}],
		["fixture",607,20,7,0,"松木箱","CHEST",{"storage":true,"material":"ash"}],
		["fixture",608,22,8,0,"石桌","TABLE",{"material":"granite"}],
		["fixture",609,24,6,0,"花岗岩雕像","STATUE",{"material":"granite"}],
		["unit",101,9,6,0,"旅店老板 · 矮人","person",{"species":"DWARF"}],
		["unit",102,14,12,0,"路过的商人 · 人类","person",{"species":"HUMAN"}],
		["unit",103,20,10,0,"旅人 · 精灵","person",{"species":"ELF","gear":{"WEAPON":{"subtype":"ITEM_WEAPON_BOW","material":"oak","hand":"left"}}}],
		["unit",104,19,12,0,"山羊","animal",{"species":"GOAT"}],
		["item",301,12,11,0,"铜币","COIN",{"material":"copper"}],
		["item",302,12,9,0,"亚麻小袋","BAG",{}],
		["display",303,11,6,0,"陶杯","GOBLET",{"material":"copper"}],
		["item",304,7,8,0,"铁质短剑","WEAPON",{"material":"iron","subtype":"ITEM_WEAPON_SWORD_SHORT"}],
		["item",305,10,8,0,"旅行日志","BOOK",{"material":"leather"}],
		["item",306,13,7,0,"野梨","PLANT_GROWTH",{}],
		["item",307,18,8,0,"橡木桶","BARREL",{"material":"oak"}],
		["item",308,22,10,0,"青色宝石","SMALLGEM",{"material":"gem"}]
	]
	var player := ["player",1,10,11,0,"冒险者","person",{"species":"HUMAN","gear":{
		"ARMOR":{"material":"copper"},"WEAPON":{"material":"iron","subtype":"ITEM_WEAPON_SWORD_SHORT"},
		"HELM":{"material":"iron"},"SHIELD":{"material":"oak","hand":"left"},"BACKPACK":{"material":"leather"}}}]
	return {"pos":[10,11,0],"session":"pixel-preview","ready":true,"tiles":tiles,
		"needs":{"hunger":1,"thirst":0,"fatigue":0,"blood":100,"wounds":0},
		"environment":{"year":100,"month":1,"day":17,"minute_of_day":910,"celsius":8.0,"outside":true,
			"weather":"None","clouds":{"cumulus":2,"cirrus":false,"stratus":0}},
		"profile":{"name":"冒险者","race":"人类","age":29,"health":{"wounds":[],"conditions":[]}},
		"entities":entities,"player":player,"materials":{
			"copper":{"family":"metal","color":[195,140,85]},
			"iron":{"family":"metal","color":[159,171,172]},
			"leather":{"family":"leather","color":[132,97,71]},
			"ash":{"family":"wood","color":[176,138,95]},
			"oak":{"family":"wood","color":[148,105,68]},
			"walnut":{"family":"wood","color":[117,81,63]},
			"gem":{"family":"stone","color":[108,171,148]},
			"granite":{"family":"stone","color":[150,153,147]},
			"cobble":{"family":"stone","color":[144,133,119]},
			"floorboards":{"family":"wood","color":[188,136,93]}
		}}

static func item_panel(storage: bool, revision: int) -> Dictionary:
	var rows: Array[Dictionary] = [
		_item(811,"野梨","FOOD","pack","梨",6),
		_item(812,"装满水的鹿皮水囊","FLASK","pack","鹿皮",1),
		_item(813,"铁箭","AMMO","pack","铁",18),
		_item(814,"旅人日记","BOOK","pack","羊皮纸",1),
		_item(815,"亚麻兜帽","HELM","pack","亚麻",1),
		_item(816,"铜币","COIN","pack","铜",14),
	]
	if storage:
		for i in [0,1,2,3,5]:
			rows[i]["detail"] = "衣柜用于收纳衣物"
			rows[i]["instruction"] = true
		rows.append(_item(817,"羊毛外衣","ARMOR","container","羊毛",1))
		return {"kind":"storage","title":"橡木衣柜","revision":revision,"rows":rows,
			"storage":{"pack_used":1798,"pack_capacity":3000,"used":348,"capacity":6000}}
	for sample in [["铁短剑","WEAPON","铁","right"],["铜圆盾","SHIELD","铜","left"],
			["皮革护胸","ARMOR","皮革",""],["褪色羊毛兜帽","HELM","羊毛",""],["厚底长靴","SHOES","皮革",""]]:
		var worn := _item(840+rows.size(),sample[0],sample[1],"equip",sample[2],1)
		if not str(sample[3]).is_empty():
			worn["hand"] = sample[3]
		rows.append(worn)
	return {"kind":"inventory","layout":"inventory_grid","revision":revision,"rows":rows,
		"backpack":{"id":819,"label":"棕色皮革背包"}}

static func _item(id: int, title: String, kind: String, side: String, material: String, quantity: int) -> Dictionary:
	return {"label":title,"side":side,"item":{"id":id,"kind":kind,
		"material":{"name":material},"quantity":quantity,"quality":0,"wear":0}}
