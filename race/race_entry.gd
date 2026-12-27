class_name RaceEntry
extends RefCounted
## One row of the leaderboard.

enum Status { RACING, FINISHED, DNF }

var racer_name := ""
var country := ""
var code := ""
var is_player := false
var status := Status.RACING
var progress := 0.0     ## Metres along the centreline.
var speed := 0.0        ## m/s, used for the live gap estimate.
var time := 0.0         ## Seconds, valid when FINISHED.
var note := ""          ## Reason for a DNF.


static func create(p_name: String, p_country: String, p_code: String, p_is_player := false) -> RaceEntry:
	var e := RaceEntry.new()
	e.racer_name = p_name
	e.country = p_country
	e.code = p_code
	e.is_player = p_is_player
	return e


## Finished first (fastest on top), then racing (furthest on top), then DNF.
static func sort(entries: Array[RaceEntry]) -> void:
	entries.sort_custom(func(a: RaceEntry, b: RaceEntry) -> bool:
		var ra := _group(a.status)
		var rb := _group(b.status)
		if ra != rb:
			return ra < rb
		if a.status == Status.FINISHED:
			return a.time < b.time
		return a.progress > b.progress)


static func _group(s: Status) -> int:
	match s:
		Status.FINISHED: return 0
		Status.RACING: return 1
		_: return 2


static func format_time(t: float) -> String:
	var ms := int(round(t * 1000.0))
	@warning_ignore("integer_division")
	return "%d:%02d.%03d" % [ms / 60000, (ms / 1000) % 60, ms % 1000]
