extends RefCounted
## The files in res://sounds, by their names alone (#529): `axe_1.wav` to `axe_12.ogg` are twelve of
## the same sound. New ones only have to be put there. art/sound/README.md has the rule.

const FOLDER := "res://sounds/"
const ENDINGS: Array[String] = ["wav", "ogg", "mp3"]
## A file comes again only after so many others, or as many as there are.
const OTHERS := 4
## In a name, these say when something is to be heard. Without any it's always.
const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
const TIMES: Array[String] = ["dawn", "day", "evening", "night"]

## Sound -> its files, sorted.
var groups: Dictionary[String, Array] = {}
var last_file := ""

var _random: RandomNumberGenerator
var _streams: Dictionary[String, AudioStream] = {}
var _recent: Dictionary[String, Array] = {}  # sound -> its last files, the newest at the end


func _init(random: RandomNumberGenerator) -> void:
	_random = random
	groups = groups_in(ResourceLoader.list_directory(FOLDER))


static func groups_in(files: PackedStringArray) -> Dictionary[String, Array]:
	var found: Dictionary[String, Array] = {}
	for file in files:
		var name := file.get_basename()
		var number := name.get_slice("_", name.get_slice_count("_") - 1)
		if file.get_extension() in ENDINGS and number.is_valid_int() and name != number:
			found.get_or_add(name.trim_suffix("_" + number), []).append(file)
	for sound in found:
		found[sound].sort()
	return found


func has(sound: String) -> bool:
	return sound in groups


## All kinds of something that fit now, like `bird_robin_spring` for `bird`.
func kinds(sound: String, season: String, time: String) -> Array[String]:
	var found: Array[String] = []
	for group in groups:
		if group == sound or group.begins_with(sound + "_"):
			if _fits(group, SEASONS, season) and _fits(group, TIMES, time):
				found.append(group)
	return found


static func _fits(group: String, words: Array[String], now: String) -> bool:
	var said := Array(group.split("_")).filter(func(word: String) -> bool: return word in words)
	return said.is_empty() or now in said


## One that hasn't been heard for the longest time, by chance. Null if there's none, or while the
## project was never imported, and then it's quiet.
func pick(sound: String) -> AudioStream:
	return pick_from(sound, [sound] as Array[String])


## The same from several kinds of something, like all birds that sing now, as if they were one.
func pick_from(sound: String, kinds_of_it: Array[String]) -> AudioStream:
	var files := []
	for kind in kinds_of_it:
		files.append_array(groups.get(kind, []))
	if files.is_empty():
		return null
	var recent: Array = _recent.get_or_add(sound, [])
	while recent.size() > mini(OTHERS, files.size() - 1):
		recent.pop_front()  # there were more before
	var free := files.filter(func(file: String) -> bool: return file not in recent)
	last_file = free[_random.randi() % free.size()]
	recent.append(last_file)
	return _stream(last_file)


## Nothing goes on sounding once the app is put away.
func clear() -> void:
	_streams.clear()


func _stream(file: String) -> AudioStream:
	if file not in _streams:
		var path := FOLDER + file
		_streams[file] = load(path) if ResourceLoader.exists(path) else null
	return _streams[file]
