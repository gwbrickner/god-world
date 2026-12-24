extends GutTest
## The music (#531): one piece after the other, with nature in between.

const Music := preload("res://client/music.gd")
const Sounds := preload("res://client/sounds.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}
const FAST := {"speed": {"mode": "fast", "until_tick": null, "until_text": null}}

var _music: Music
var _model: ViewModel
var _tick := 0


func before_each() -> void:
	_tick = 0
	_music = add_child_autofree(Music.new())
	_music._random.seed = 7
	_model = ViewModel.new()
	_model.apply("welcome", {"world_id": "w", "time_text": "", "speed": SPEED}, 0)
	_at("summer day 5, year 1, 12:00")


func _at(time: String, more := {}) -> void:
	_tick += 1
	var body := {"time_text": time, "speed": SPEED, "villagers": []}
	_model.apply("snapshot", body.merged(more, true), _tick)


func _wait(seconds: float) -> void:
	for i in ceili(seconds * 2.0):
		_music.go(0.5, _model)


## Goes on until the next piece begins, and says how long that took.
func _until_the_next() -> float:
	var before := _music.piece
	var silent := 0.0
	for i in 4000:
		_music.go(0.5, _model)
		if _music.piece.is_empty():
			silent += 0.5
			before = ""
		elif _music.piece != before:
			return silent
	fail_test("no music")
	return 0.0


func test_every_piece_is_there_and_as_long_as_a_piece() -> void:
	assert_gte(Music.PIECES.size(), 10)
	for piece: String in Music.PIECES:
		var stream := load(Music.FOLDER + piece + ".ogg") as AudioStreamOggVorbis
		assert_not_null(stream, piece)
		assert_between(stream.get_length(), 30.0, 500.0, piece)
		assert_false(stream.loop, piece)
	var files := Array(DirAccess.get_files_at(Music.FOLDER)).filter(
		func(file: String) -> bool: return file.ends_with(".ogg")
	)
	assert_eq(files.size(), Music.PIECES.size(), "and none that nothing plays")


func test_nature_first_and_a_minute_or_two_in_between() -> void:
	assert_between(_until_the_next(), Music.FIRST.x - 0.5, Music.FIRST.y + 0.5)
	assert_eq(_music.player.bus, Sounds.MUSIC)
	for i in 5:
		assert_between(_until_the_next(), Music.PAUSE.x - 0.5, Music.PAUSE.y + 0.5)


func test_never_the_same_within_an_hour() -> void:
	var heard := []  # [piece, when]
	for i in 40:
		_until_the_next()
		for one: Array in heard:
			if one[0] == _music.piece:
				assert_gte(_music._time - one[1], Music.AGAIN - 700.0, _music.piece)
		heard = heard.filter(func(one: Array) -> bool: return one[0] != _music.piece)
		heard.append([_music.piece, _music._time])
	assert_eq(heard.size(), Music.PIECES.size(), "in the end one hears all of them")


func test_each_time_of_day_has_its_own() -> void:
	var hours := {
		"12:00": Music.DAY, "19:30": Music.EVENING, "23:00": Music.NIGHT, "03:00": Music.NIGHT
	}
	for hour: String in hours:
		_at("summer day 5, year 1, %s" % hour)
		for i in 8:
			assert_eq(Music.PIECES[_music.choose(_model)], hours[hour])
	_at("winter day 5, year 1, 12:00")
	assert_eq(_music.choose(_model), "november_snow")
	_music._played["november_snow"] = 0.0
	assert_eq(Music.PIECES[_music.choose(_model)], Music.DAY, "not again so soon")


func test_it_goes_away_softly_for_big_moments_and_comes_back_later() -> void:
	var moments := [
		FAST,
		{"weather": {"kind": "storm"}},
		{"funeral": {"villager_id": "tom"}},
		{"farewell": {"villager_id": "tom"}},
		{"wedding": {"start_tick": 1}},
	]
	for moment: Dictionary in moments:
		_at("summer day 5, year 1, 12:00")
		_until_the_next()
		_wait(3.0)
		_at("summer day 5, year 1, 12:00", moment)
		_wait(Music.FADES / 2.0)
		assert_between(_music._loud, 0.2, 0.8, "softly")
		_wait(Music.FADES)
		assert_eq(_music.piece, "", str(moment))
		_wait(400.0)
		assert_eq(_music.piece, "", "and none while it lasts")


func test_a_wedding_later_today_changes_nothing_yet() -> void:
	_at("summer day 5, year 1, 12:00", {"wedding": {"start_tick": 300}})
	assert_true(Music.is_time(_model))


func test_quieter_while_he_talks() -> void:
	_until_the_next()
	_model.chat = {"villager_id": "tom", "lines": []}
	_wait(Music.FADES)
	assert_almost_eq(_music._loud, Music.WHILE_TALKING, 0.01)
	_model.chat["ended"] = "left"
	_wait(Music.FADES)
	assert_almost_eq(_music._loud, 1.0, 0.01)
