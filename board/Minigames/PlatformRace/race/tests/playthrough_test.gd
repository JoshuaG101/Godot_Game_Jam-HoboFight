extends Node
## Plays whole matches the way the board game runs them (PT-01 to PT-03, once
## per match): the intro with the players' board majors, everyone readies up,
## both Runners race at the same time (route bots), the Buddies work their
## machines and, from the second match on, hinder the other tower with barrels,
## power barrels and traps while the Runners use their powers. A bot that gets
## knocked off its route holds Respawn and tries the section again, like a
## player would. Each match must end with a result, pay the winners once, return
## to the board on CONTINUE and leave nothing behind.
## Run:  godot --headless --fixed-fps 60 --path board res://Minigames/PlatformRace/race/tests/playthrough_test.tscn

const RACE_SCENE := preload("res://Minigames/PlatformRace/race/platform_race.tscn")
## Board major ids per match (P1..P4).
const MATCHES: Array[Array] = [
	["cs", "music", "arts", "history"],
	["arts", "religion", "religion", "cs"],
	["anthro", "history", "music", "anthro"],
]
## Runner powers that don't move the Runner (safe to use mid-route).
const STILL_POWERS: Array[int] = [PRMajors.Major.ART, PRMajors.Major.ANTHROPOLOGY, PRMajors.Major.RELIGION, PRMajors.Major.COMPUTER_SCIENCE]

var failures := 0
var race: PRRaceManager
var _quit := false
## Bot loops still running (the race is only freed once both have stopped).
var _running := 0


func _ready() -> void:
	var gs := get_tree().root.get_node_or_null("GameState")
	for m in MATCHES.size():
		for p in 4:
			if gs:
				gs.call("set_player_major", p + 1, MATCHES[m][p])
		await _play_match(m)
	print("RESULT: %s (%d failure%s)" % ["PASS" if failures == 0 else "FAIL", failures, "" if failures == 1 else "s"])
	PRBoardLink.stop_board_music(get_tree())
	await _frames(2)
	OS.delay_msec(150)
	await _frames(2)
	get_tree().quit(0 if failures == 0 else 1)


func _play_match(m: int) -> void:
	var gs := get_tree().root.get_node_or_null("GameState")
	var coins_before: Array[int] = []
	for p in 4:
		coins_before.append(int(gs.call("get_player_coins", p + 1)) if gs else 0)
	race = RACE_SCENE.instantiate()
	race.allow_scene_change = false
	_quit = false
	race.quit_requested.connect(func() -> void: _quit = true)
	add_child(race)
	await _frames(5)
	var intro_ok := race.state == PRRaceManager.State.INTRO and race.roster.majors == PRBoardLink.board_majors(get_tree())
	for slot in PRConfig.SLOT_COUNT:
		Input.action_press(PRInput.seat_confirm(slot))
		await _frames(2)
		Input.action_release(PRInput.seat_confirm(slot))
	for i in 400:
		if race.state == PRRaceManager.State.RACING:
			break
		await get_tree().physics_frame
	var hinder := m > 0
	var bots: Array[PRRouteBot] = []
	for team in 2:
		bots.append(PRRouteBot.new(race.runners[team], race.courses[team]))
		race.buddies[team].active = hinder
		_bot_loop(bots[team])
	var frames := 0
	while race.state != PRRaceManager.State.RESULTS and frames < int(PRConfig.TIME_LIMIT * 60) + 120:
		if hinder:
			_hinder_tick(frames)
		frames += 1
		await get_tree().physics_frame
	for b in bots:
		b.cancelled = true
	for i in 600:
		if _running == 0:
			break
		await get_tree().physics_frame
	for b in bots:
		b.steer(0)
		b.release(&"jump")
	var res := race.result
	var winner: int = res.get("winner", -2)
	var paid := true
	if gs and winner >= 0:
		for p in 4:
			var team := PRRoster.slot_team(p)
			var want := coins_before[p] + (PRBoardLink.WIN_COINS if team == winner else 0)
			paid = paid and int(gs.call("get_player_coins", p + 1)) == want
	_check("PT-01.%d" % (m + 1), intro_ok and race.state == PRRaceManager.State.RESULTS and paid,
		"match %d (%s): %s in %.1f s, Blue cp %d, Gold cp %d, falls %d / %d, stuns %d / %d, coins paid %s" % [
			m + 1, "hindering" if hinder else "clean race", res.get("kind", "?"), float(res.get("time", 0.0)),
			race.runners[0].checkpoint_index, race.runners[1].checkpoint_index, race.runners[0].falls, race.runners[1].falls,
			race.runners[0].stuns, race.runners[1].stuns, paid])
	await _frames(int(PRConfig.RESULTS_INPUT_DELAY * 60) + 5)
	Input.action_press(PRInput.menu_action("accept"))
	await _frames(3)
	Input.action_release(PRInput.menu_action("accept"))
	await _frames(3)
	_check("PT-02.%d" % (m + 1), _quit, "CONTINUE returns to the board")
	# Everything the match spawned must be gone once the effects run out.
	await _frames(int(PRMajors.PAINT_TIME * 60) + 60)
	var leftovers := get_tree().get_nodes_in_group(&"pr_barrels").size()
	for team in 2:
		for c in race.courses[team].get_children():
			if c is PRPaintZone or c is PRBurst:
				leftovers += 1
	race.queue_free()
	await _frames(3)
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	_check("PT-03.%d" % (m + 1), leftovers == 0 and orphans == 0, "nothing left behind (%d effects, %d orphan nodes)" % [leftovers, orphans])


## Plays the Runner's route section by section until it finishes. After a fall
## or a knock it holds Respawn (when not already back) and retries the section.
func _bot_loop(bot: PRRouteBot) -> void:
	_running += 1
	var r := bot.runner
	var attempts := 0
	while not bot.cancelled and race.state == PRRaceManager.State.RACING and not r.has_finished and attempts < 40:
		attempts += 1
		await bot.wait_until(func() -> bool: return not r.is_respawning() and not r.is_stunned(), 600)
		if race.state != PRRaceManager.State.RACING:
			break
		if r.global_position.distance_to(r.checkpoint_position) > 0.6:
			bot.steer(0)
			bot.press(&"respawn")
			await bot.wait_until(func() -> bool: return r.is_respawning(), int(r.manual_respawn_hold * 60) + 30)
			bot.release(&"respawn")
			await bot.wait_until(func() -> bool: return not r.is_respawning(), 120)
			await bot.frames(10)
		await bot.run_section(r.checkpoint_index)
	_running -= 1


## Scripted hindering for both Buddies, plus Runner powers.
func _hinder_tick(frame: int) -> void:
	for team in 2:
		var b := race.buddies[team]
		var r := race.runners[team]
		var t := frame + team * 97
		if t % 240 == 0:
			if b.mode != PRConfig.Mode.HINDER and b.can_hinder():
				b.toggle_mode()
			b.dropper.reset_marker()
			if t % 720 == 0:
				b.arm_power()
			b.try_drop()
		if t % 600 == 300:
			b.try_trap()
		if t % 360 == 180 and r.power.major in STILL_POWERS:
			r.power.activate()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(id: String, ok: bool, detail: String) -> void:
	print("%s %s  %s" % ["PASS" if ok else "FAIL", id, detail])
	if not ok:
		failures += 1
