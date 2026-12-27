class_name Competitors
## Fictional racers. Countries are real skiing nations, the people are invented.

const ROSTER: Array[Dictionary] = [
	{"name": "Lukas Steinwald", "country": "Austria", "code": "AUT", "skill": 0.96, "color": Color("d8262c")},
	{"name": "Reto Amsler", "country": "Switzerland", "code": "SUI", "skill": 0.94, "color": Color("f2f2f2")},
	{"name": "Sindre Hauglund", "country": "Norway", "code": "NOR", "skill": 0.92, "color": Color("1f4fa3")},
	{"name": "Julien Morvent", "country": "France", "code": "FRA", "skill": 0.88, "color": Color("3a6fe0")},
	{"name": "Davide Valtorre", "country": "Italy", "code": "ITA", "skill": 0.86, "color": Color("1d9a53")},
	{"name": "Mia Falkenrath", "country": "Germany", "code": "GER", "skill": 0.83, "color": Color("f0b51c")},
	{"name": "Cole Ridgemont", "country": "United States", "code": "USA", "skill": 0.80, "color": Color("283a75")},
	{"name": "Elin Norrgard", "country": "Sweden", "code": "SWE", "skill": 0.78, "color": Color("ffd23f")},
	{"name": "Avery Laurentide", "country": "Canada", "code": "CAN", "skill": 0.74, "color": Color("e4572e")},
	{"name": "Ziga Planincar", "country": "Slovenia", "code": "SLO", "skill": 0.70, "color": Color("37b6a5")},
	{"name": "Haruto Shirakaba", "country": "Japan", "code": "JPN", "skill": 0.66, "color": Color("e86a92")},
]


static func pick(count: int, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var pool := ROSTER.duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Dictionary = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	pool.resize(mini(count, pool.size()))
	return pool
