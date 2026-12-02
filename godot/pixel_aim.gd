extends RefCounted

const GRADES := {
	"easy":["容易命中",Color("#98d39a")],
	"normal":["普通",Color("#a6d7e8")],
	"hard":["较难命中",Color("#ffba72")],
	"impossible":["极难命中",Color("#e68a78")]}

static func preview(snapshot: Dictionary, row: Array) -> Dictionary:
	var current: Dictionary = snapshot.get("ranged_preview",{})
	if row.is_empty() or row[0]!="unit" or int(current.get("target",-1))!=int(row[1]):
		return {}
	if current.get("turn")!=snapshot.get("turn") or current.get("origin")!=snapshot.get("pos") \
		or current.get("weapon")!=snapshot.get("ranged",{}).get("id") \
		or current.get("pos")!=row.slice(2,5):
		return {}
	return current

static func target(point: Vector2i, level: int, row := []) -> String:
	var tile := "%d/%d/%d" % [point.x,point.y,level]
	return tile+"/%d" % int(row[1]) if not row.is_empty() and row[0]=="unit" else tile

static func choices(aim: Dictionary, row: Array) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var fallback := str(aim.get("fallback",""))
	if fallback=="normal":
		entries.append({"action":"shot","label":"普通射击"})
	elif fallback=="tile":
		entries.append({"action":"shot_tile","label":"射向目标所在格","hint":"原版允许射向地面"})
	var grades: Dictionary = aim.get("parts",{})
	for part: Dictionary in row[7].get("parts",{}).values():
		var id := int(part.get("id",-1))
		var grade: Array = GRADES.get(str(grades.get(str(id),"")),[])
		if not grade.is_empty():
			entries.append({"action":"shot_part_%d" % id,"label":str(part.get("label","部位")),
				"hint":grade[0],"color":grade[1]})
	return entries
