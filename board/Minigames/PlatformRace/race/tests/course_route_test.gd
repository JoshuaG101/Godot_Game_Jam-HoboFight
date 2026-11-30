extends Node
## Plays the Blue course start to finish with the scripted route bot (working
## the HELP machines the way the Buddy would) to prove every section can be
## completed (RT-01). Then checks that the Rune Steps and the Drawbridge can't
## be skipped without the Buddy (RT-02).
## Run:  godot --headless --fixed-fps 60 --path board res://Minigames/PlatformRace/race/tests/course_route_test.tscn
## Set ROUTE_TRACE=1 to print every move.

const RACE_SCENE := preload("res://Minigames/PlatformRace/race/platform_race.tscn")
const SECTIONS: Array[String] = [
	"S1 crate, ledge + lift (HELP)", "S2 rampart hops (HINDER)", "S3 rune steps (HELP)",
	"S4 chimney (HINDER)", "S5 drawbridges + lift (HELP)", "S6 final climb (HINDER)",
]

var failures := 0
var race: PRRaceManager
var r: PRRunner
var course: PRCourse
var bot: PRRouteBot


func _ready() -> void:
	race = RACE_SCENE.instantiate()
	race.allow_scene_change = false
	race.auto_ready = true
	add_child(race)
	for i in 400:
		await get_tree().physics_frame
		if race.state == PRRaceManager.State.RACING:
			break
	r = race.runners[0]
	course = race.courses[0]
	bot = PRRouteBot.new(r, course)
	bot.trace = OS.get_environment("ROUTE_TRACE") != ""
	# Keep the other team's Buddy from interfering.
	race.buddies[1].active = false
	var total := 0.0
	for i in SECTIONS.size():
		var ok := await _section(i + 1)
		total += (Engine.get_physics_frames() - bot.section_start) / 60.0
		if not ok:
			break
	print("     bot total %.1f s (time limit %.0f s)" % [total, PRConfig.TIME_LIMIT])
	await _test_cant_skip()
	print("RESULT: %s (%d failure%s)" % ["PASS" if failures == 0 else "FAIL", failures, "" if failures == 1 else "s"])
	# Free the race, then give the audio thread real time to drop its sounds
	# (headless tests run far faster than real time).
	race.queue_free()
	await _frames(3)
	PRBoardLink.stop_board_music(get_tree())
	await _frames(2)
	OS.delay_msec(150)
	await _frames(2)
	get_tree().quit(0 if failures == 0 else 1)


func _section(index: int) -> bool:
	race.race_time = 0.0 # keep the time limit out of the way
	await bot.run_section(index)
	var secs := (Engine.get_physics_frames() - bot.section_start) / 60.0
	var ok := r.has_finished if index == 6 else r.checkpoint_index >= index + 1
	print("%s %-34s %5.1f s   cp %d   at (%.1f, %.1f)" % ["PASS" if ok else "FAIL", SECTIONS[index - 1], secs, r.checkpoint_index, bot.x(), r.global_position.y])
	if not ok:
		failures += 1
	return ok


# --- RT-02: HELP machines can't be skipped -------------------------------------------

func _test_cant_skip() -> void:
	# The race ended when the bot finished; give the Runner control back.
	r.has_finished = false
	r.controls_enabled = true
	r._anim_lock = 0.0
	# Rune Steps with the Buddy idle (gold set solid): the first blue step is
	# not there, so the Runner must not reach the chimney.
	var rs := bot.dev("RuneSteps") as PRSwapSteps
	if rs.solid_set != 1:
		rs.press(0)
	await _frames(10)
	var cp3 := course.get_checkpoint(3)
	r.place_at(cp3.global_position, 3)
	await _frames(10)
	await bot.walk_to(4.5)
	await bot.hop_onto(1.75, 27.8)
	await bot.hop_onto(-0.75, 29.6)
	await _frames(30)
	_check("RT-02a", r.checkpoint_index == 3 and r.global_position.y < 29.0, "without switching, the Rune Steps can't be climbed (cp %d, y %.1f)" % [r.checkpoint_index, r.global_position.y])
	# Drawbridge left in: a full running jump across the pit must fail.
	var d1 := bot.dev("D1") as PRDrawbridge
	await bot.wait_until(func() -> bool: return d1.phase == PRDrawbridge.Phase.IN, 900)
	var cp5 := course.get_checkpoint(5)
	r.place_at(cp5.global_position + Vector3(-1.0, 0, 0), 5)
	await _frames(10)
	var falls := r.falls
	bot.steer(1)
	await _frames(14)
	bot.press(&"jump")
	for i in 120:
		await get_tree().physics_frame
		if r.is_respawning() or r.is_on_floor() and i > 10:
			break
	bot.release(&"jump")
	bot.steer(0)
	await _frames(90)
	var crossed := bot.x() > 3.8 and r.global_position.y > 51.5 and r.falls == falls
	_check("RT-02b", not crossed, "without the drawbridge, the pit can't be jumped (x %.1f, y %.1f, fell %s)" % [bot.x(), r.global_position.y, r.falls > falls])


func _check(id: String, ok: bool, detail: String) -> void:
	print("%s %s  %s" % ["PASS" if ok else "FAIL", id, detail])
	if not ok:
		failures += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
