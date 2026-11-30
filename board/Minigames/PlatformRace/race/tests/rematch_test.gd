extends SceneTree
## Checks the real Restart / Change sides path, which reloads the scene and
## carries the roster across (RM-01 to RM-03), and that reloading again and
## again doesn't leak objects or nodes (RM-04). A SceneTree script, because it
## has to survive the scene being reloaded. The board game's autoloads are
## loaded here too, so the race runs as it does inside the board game: the
## players' majors always come from the board.
## Run:  godot --headless --fixed-fps 60 --path board -s res://Minigames/PlatformRace/race/tests/rematch_test.gd

const SCENE := "res://Minigames/PlatformRace/race/platform_race.tscn"
const RELOADS := 6

var failures := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	change_scene_to_file(SCENE)
	await _frames(5)
	var race: PRRaceManager = current_scene
	var board := PRBoardLink.board_majors(self)
	_check("RM-01", race != null and race.state == PRRaceManager.State.INTRO and race.roster.majors == board,
		"a fresh start from the board opens the intro with the board majors %s" % str(board))
	race.roster.devices.assign([0, -1, -1, -1]) # pretend pad 0 took the Blue Runner seat
	race.restart(true)
	await _frames(6)
	race = current_scene
	_check("RM-02", race != null and race.state == PRRaceManager.State.VERSUS and race.roster.devices == [0, -1, -1, -1] and race.roster.majors == board and race.runners[0].power.major == board[0],
		"Restart reloads straight to the VS screen, keeping the seats and the board majors")
	race.restart(false)
	await _frames(6)
	race = current_scene
	_check("RM-03", race != null and race.state == PRRaceManager.State.INTRO and race.roster.majors == board,
		"Change sides (no pads plugged in) reloads to the intro, majors still from the board")

	# Let everything settle, then reload many times: object and node counts must
	# come back to where they were.
	await _frames(30)
	var objects0 := Performance.get_monitor(Performance.OBJECT_COUNT)
	var nodes0 := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	for i in RELOADS:
		(current_scene as PRRaceManager).restart(true)
		await _frames(40)
	(current_scene as PRRaceManager).restart(false)
	await _frames(30)
	var objects1 := Performance.get_monitor(Performance.OBJECT_COUNT)
	var nodes1 := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	_check("RM-04", absf(objects1 - objects0) < 60 and nodes1 == nodes0 and orphans == 0,
		"%d reloads: objects %d → %d, nodes %d → %d, orphan nodes %d" % [RELOADS, objects0, objects1, nodes0, nodes1, orphans])
	print("RESULT: %s (%d failure%s)" % ["PASS" if failures == 0 else "FAIL", failures, "" if failures == 1 else "s"])
	current_scene.queue_free()
	await _frames(3)
	PRBoardLink.stop_board_music(self)
	await _frames(2)
	OS.delay_msec(150)
	await _frames(2)
	quit(0 if failures == 0 else 1)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(id: String, ok: bool, detail: String) -> void:
	print("%s %s  %s" % ["PASS" if ok else "FAIL", id, detail])
	if not ok:
		failures += 1
