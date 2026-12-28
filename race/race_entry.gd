class_name RaceEntry
extends RefCounted
## One skier in the start list and one row of the results.

enum Status { WAITING, RACING, FINISHED, DNF }

var racer_name := ""
var country := ""
var code := ""
var bib := 1            ## Also the starting order.
var is_player := false
var status := Status.WAITING
var splits := PackedFloat32Array()  ## Seconds at each intermediate time passed.
var time := 0.0         ## Seconds, valid when FINISHED. Includes penalties.
var penalty := 0.0
var note := ""          ## Reason for a DNF.


static func create(p_name: String, p_country: String, p_code: String, p_bib: int, p_is_player := false) -> RaceEntry:
	var e := RaceEntry.new()
	e.racer_name = p_name
	e.country = p_country
	e.code = p_code
	e.bib = p_bib
	e.is_player = p_is_player
	return e


## Finished first (fastest on top), then those still to start, then DNF.
static func sort(entries: Array[RaceEntry]) -> void:
	entries.sort_custom(func(a: RaceEntry, b: RaceEntry) -> bool:
		var ra := _group(a.status)
		var rb := _group(b.status)
		if ra != rb:
			return ra < rb
		if a.status == Status.FINISHED:
			return a.time < b.time
		return a.bib < b.bib)


static func _group(s: Status) -> int:
	match s:
		Status.FINISHED: return 0
		Status.DNF: return 2
		_: return 1


static func format_time(t: float) -> String:
	var hundredths := int(round(t * 100.0))
	@warning_ignore("integer_division")
	return "%d:%02d.%02d" % [hundredths / 6000, (hundredths / 100) % 60, hundredths % 100]


## Ski races show gaps in hundredths, with a minus when you are faster.
static func format_gap(gap: float) -> String:
	return ("+%.2f" if gap >= 0.0 else "\u2212%.2f") % absf(gap)
