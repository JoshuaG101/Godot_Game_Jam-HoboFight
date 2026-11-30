extends Node
## Records the how-to-play video (tutorial.ogv) that the intro screen plays.
## It runs a real race, plays both Runners with the route bots, stages a few
## Buddy moves and Runner powers, and shows a caption for each idea.
##
## Regenerate it (from the repository root) with Godot's Movie Maker:
##   godot --path board --windowed --resolution 1280x720 --fixed-fps 30 \
##     --write-movie Minigames/PlatformRace/race/tutorial/tutorial.ogv \
##     res://Minigames/PlatformRace/race/tutorial/tutorial_recorder.tscn
## The scene quits by itself when the video is done. Set TUTORIAL_SHOTS to a
## folder to also save a screenshot at every caption (for reviewing the video).
##
## Movie Maker's default Theora quality (0.75) makes a ~90 MB file. While
## recording, put a temporary board/override.cfg next to project.godot with
##   [editor]
##   movie_writer/video_quality=0.25
## and delete it afterwards (it is read at engine start, before any scene).

const RACE_SCENE := preload("res://Minigames/PlatformRace/race/platform_race.tscn")
## Board majors shown in the video (P1..P4): Art (Paint Shield) for the Blue
## Runner, Music (dancing barrel) for the Gold Buddy.
const DEMO_MAJORS: Array[String] = ["arts", "cs", "history", "music"]

var race: PRRaceManager
var bots: Array[PRRouteBot] = []
var _caption: CaptionBar
var _shots := OS.get_environment("TUTORIAL_SHOTS")
var _shot_count := 0


func _ready() -> void:
	# The board game switches to fullscreen at start; record at the movie size.
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1280, 720))
	var gs := get_tree().root.get_node_or_null("GameState")
	if gs:
		for p in DEMO_MAJORS.size():
			gs.call("set_player_major", p + 1, DEMO_MAJORS[p])
	race = RACE_SCENE.instantiate()
	race.allow_scene_change = false
	add_child(race)
	_caption = CaptionBar.new()
	add_child(_caption)
	if _shots != "":
		_caption.changed.connect(_snap_later)
	await _run()
	PRBoardLink.stop_board_music(get_tree())
	get_tree().quit()


func _run() -> void:
	await _title("HOW TO PLAY", "PLATFORM RACE", 3.0)
	# The intro screen: majors, controls, ready up.
	await _say("BEFORE THE RACE", "Check your major and your keys, then press your Jump / Action key to get ready.", 3.0)
	for slot in PRConfig.SLOT_COUNT:
		race.overlays.intro.set_ready(slot)
		await _seconds(0.45)
	await _until(func() -> bool: return race.state == PRRaceManager.State.COUNTDOWN)
	_caption.show_text("TWO TEAMS", "Blue vs Gold. Each team has a RUNNER who climbs and a BUDDY who never runs.")
	await _until(func() -> bool: return race.state == PRRaceManager.State.RACING)
	for team in 2:
		bots.append(PRRouteBot.new(race.runners[team], race.courses[team]))
		race.buddies[team].active = false # the bots work the machines
	_run_bot(bots[1], 4.0)
	await _section_1()
	await _section_2()
	await _section_3()
	await _section_4()
	await _section_5()
	await _section_6()
	await _until(func() -> bool: return race.state == PRRaceManager.State.RESULTS, 900)
	for b in bots:
		b.cancelled = true
	_caption.to_top()
	await _say("WIN", "Your team wins together, and both players earn coins on the board.", 4.0)
	await _title("YOUR TURN", "Press your key on the intro screen. Have fun!", 3.0)


# --- Sections ---------------------------------------------------------------------

func _section_1() -> void:
	_caption.show_text("RUNNER", "Move and jump (hold Jump to go higher). Climb six sections to the FINISH.")
	await _seconds(0.3)
	var blue := bots[0]
	blue.section_start = Engine.get_physics_frames()
	await blue.walk_to(-1.9)
	await blue.hop_onto(-0.3, 1.2)
	await blue.jump_to(2.8, 3.0)
	await blue.walk_to(5.4)
	_caption.show_text("✚ BUDDY HELPS", "Your Buddy works the glowing machine in your section. Hold Action to move a lift.")
	_glow(0, "L1")
	var l1 := blue.dev("L1") as PRLift
	await blue.drive(l1, l1.track.length())
	_unglow(0)
	await blue.walk_to(2.5)


func _section_2() -> void:
	_caption.show_text("CHECKPOINTS", "Reach a checkpoint to save your progress. If you fall, you start again there.")
	var blue := bots[0]
	await blue.walk_to(1.5)
	await blue.jump_to(-1.0, 14.4)
	# On the crumbling stone nothing hangs overhead, so a barrel really reaches
	# the Runner here (most other spots have a ledge above that would stop it).
	await _shield_demo()
	await blue.jump_to(-3.75, 15.0)
	var ap1 := blue.dev("AP1") as PRLift
	await blue.wait_until(func() -> bool: return ap1.travel < 0.1, 900)
	await blue.hop_onto(-6.0, 16.2)
	await blue.ride(ap1, func() -> bool: return ap1.travel > ap1.track.length() - 0.05, 0.0)
	await blue.jump_to(-2.75, 22.8)
	await blue.walk_to(-1.95)
	await blue.jump_to(2.25, 24.2)
	await blue.walk_to(2.85)
	await blue.jump_to(5.5, 25.6)
	await _retry_until_checkpoint(blue, 3)


## The Gold Buddy drops a barrel straight onto the Blue Runner, whose Art power
## (Paint Shield) blocks it. The POWER caption only appears once the shield has
## really stopped the barrel; if it didn't, the recording is not usable.
func _shield_demo() -> void:
	_caption.show_text("✕ BUDDY HINDERS", "Or your Buddy attacks the other tower: aim the marker and drop barrels, or spring a trap.")
	var runner := race.runners[0]
	var gold_buddy := race.buddies[1]
	gold_buddy.active = true # shows the drop marker over the Blue tower
	if gold_buddy.mode != PRConfig.Mode.HINDER and gold_buddy.can_hinder():
		gold_buddy.toggle_mode()
	gold_buddy.dropper.reset_marker()
	await _seconds(1.2)
	var blocked := [false]
	var on_announce := func(_t: int, text: String) -> void:
		if text == "BLOCKED!":
			blocked[0] = true
	runner.power.announced.connect(on_announce)
	runner.power.activate()
	await _seconds(0.4)
	gold_buddy.dropper.reset_marker()
	gold_buddy.drop_cooldown = 0.0
	gold_buddy.try_drop()
	await _seconds(0.35)
	await _snap_now("shield_falling")
	await _until(func() -> bool: return blocked[0] or runner.is_stunned(), 150)
	await _snap_now("shield_blocked")
	runner.power.announced.disconnect(on_announce)
	gold_buddy.active = false
	if not blocked[0]:
		push_error("Tutorial: the Paint Shield did not block the barrel; re-record after fixing the staging.")
		print("TUTORIAL SHIELD DEMO FAILED")
	else:
		print("tutorial: paint shield blocked the barrel")
	_caption.show_text("POWER", "Every major has a power. Art's Paint Shield just blocked that barrel!")
	await _seconds(2.4)


func _section_3() -> void:
	_caption.show_text("RUNE STEPS", "Only one colour is solid at a time. Your Buddy switches it as you jump.")
	_glow(0, "RuneSteps")
	await bots[0].s3()
	_unglow(0)
	await _retry_until_checkpoint(bots[0], 4)


func _section_4() -> void:
	_caption.show_text("WALL JUMPS", "Bounce between the brick walls to climb the chimney.")
	await bots[0].s4()
	await _retry_until_checkpoint(bots[0], 5)


func _section_5() -> void:
	_caption.show_text("PICK THE MACHINE", "Left / Right picks which machine your Buddy works. A drawbridge stays out 4 seconds: watch the gold bar.")
	_glow(0, "D1")
	await bots[0].s5()
	_unglow(0)
	await _retry_until_checkpoint(bots[0], 6)


func _section_6() -> void:
	_caption.show_text("HELP OR HINDER?", "When both are possible, the Buddy chooses: switch between helping you and attacking them.")
	await _seconds(0.1)
	var blue := bots[0]
	var ap2 := blue.dev("AP2") as PRLift
	await blue.wait_until(func() -> bool: return ap2.travel < 0.1, 900)
	await blue.walk_to(-6.0)
	await blue.ride(ap2, func() -> bool: return ap2.travel > ap2.track.length() - 0.05, 0.0)
	_caption.show_text("FINISH", "First Runner through the gate wins. Falling behind gives your team a HELP BOOST.")
	await blue.jump_to(-2.25, 67.4)
	await blue.walk_to(-1.4)
	var ap3 := blue.dev("AP3") as PRLift
	await blue.wait_until(func() -> bool: return ap3.travel < 0.1, 900)
	await blue.hop_onto(0.5, 69.0)
	await blue.ride(ap3, func() -> bool: return ap3.travel > ap3.track.length() - 0.05, 0.0)
	await blue.jump_to(6.0, 70.8)
	await blue.walk_to(5.4)
	await blue.jump_to(1.5, 72.6)
	await blue.walk_to(0.9)
	await blue.jump_to(-2.25, 74.4)
	await blue.frames(20)
	while not race.runners[0].has_finished and race.state == PRRaceManager.State.RACING:
		await _retry(blue)


# --- Helpers ----------------------------------------------------------------------

## The Gold bot plays its whole route in the background (starting a little
## late, so the Blue Runner the captions follow leads), retrying after falls.
func _run_bot(bot: PRRouteBot, delay: float) -> void:
	await _seconds(delay)
	while not bot.cancelled and race.state == PRRaceManager.State.RACING and not bot.runner.has_finished:
		await _retry(bot)


## Plays the section of the bot's current checkpoint again from the start.
func _retry(bot: PRRouteBot) -> void:
	var r := bot.runner
	await bot.wait_until(func() -> bool: return not r.is_respawning() and not r.is_stunned(), 600)
	if r.global_position.distance_to(r.checkpoint_position) > 0.6:
		r.start_respawn()
		await bot.wait_until(func() -> bool: return not r.is_respawning(), 120)
		await bot.frames(10)
	await bot.run_section(r.checkpoint_index)


func _retry_until_checkpoint(bot: PRRouteBot, index: int) -> void:
	var tries := 0
	while bot.runner.checkpoint_index < index and tries < 4:
		tries += 1
		await _retry(bot)


## Shows a machine as picked by the Blue Buddy (its glow and key prompt).
func _glow(team: int, device: String) -> void:
	var d := race.courses[team].get_node("Devices/" + device) as PRDevice
	d.set_worked(true, race.buddies[team].key_name("action"), device == "D1")


func _unglow(team: int) -> void:
	for d in race.courses[team].get_devices():
		d.set_worked(false)


func _title(top: String, big: String, seconds: float) -> void:
	_caption.show_title(top, big)
	await _seconds(seconds)
	_caption.hide_title()


func _say(title: String, body: String, seconds: float) -> void:
	_caption.show_text(title, body)
	await _seconds(seconds)


## Saves a review screenshot right now (only with TUTORIAL_SHOTS set).
func _snap_now(file_name: String) -> void:
	if _shots == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, file_name])


## Saves a review screenshot a moment after a caption appears.
func _snap_later() -> void:
	_shot_count += 1
	var file := "%s/tut_%02d.png" % [_shots, _shot_count]
	await _seconds(1.0)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(file)


func _seconds(s: float) -> void:
	for i in int(s * 60.0):
		await get_tree().physics_frame


func _until(cond: Callable, max_frames := 1800) -> void:
	for i in max_frames:
		if cond.call():
			return
		await get_tree().physics_frame


## The caption bar along the bottom and the full-screen title card.
class CaptionBar extends CanvasLayer:
	var _panel: PanelContainer
	var _title: Label
	var _body: Label
	var _card: Control
	var _card_top: Label
	var _card_big: Label

	func _init() -> void:
		layer = 40
		process_mode = Node.PROCESS_MODE_ALWAYS
		var root := Control.new()
		root.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(root)
		var tag := PRTheme.chip("TUTORIAL", PRTheme.GOLD, 14)
		tag.position = Vector2(18, 650)
		root.add_child(tag)
		_panel = PanelContainer.new()
		var sb := PRTheme.panel(PRTheme.GOLD, PRTheme.NAVY, 0.94, PRTheme.LEAN, 6)
		sb.content_margin_left = 24
		sb.content_margin_right = 24
		sb.content_margin_top = 8
		sb.content_margin_bottom = 10
		_panel.add_theme_stylebox_override("panel", sb)
		_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_panel.offset_bottom = -70
		_panel.offset_top = -70
		_panel.custom_minimum_size = Vector2(860, 0)
		_panel.visible = false
		root.add_child(_panel)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		_panel.add_child(col)
		_title = PRTheme.title("", 26, PRTheme.GOLD)
		col.add_child(_title)
		_body = PRTheme.label("", 19, PRTheme.WHITE)
		_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.custom_minimum_size = Vector2(800, 0)
		col.add_child(_body)
		_card = ColorRect.new()
		(_card as ColorRect).color = Color(PRTheme.INK, 0.92)
		_card.set_anchors_preset(Control.PRESET_FULL_RECT)
		_card.visible = false
		root.add_child(_card)
		var card_col := VBoxContainer.new()
		card_col.set_anchors_preset(Control.PRESET_FULL_RECT)
		card_col.alignment = BoxContainer.ALIGNMENT_CENTER
		_card.add_child(card_col)
		_card_top = PRTheme.title("", 30, PRTheme.GOLD)
		_card_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card_col.add_child(_card_top)
		_card_big = PRTheme.title("", 64, PRTheme.WHITE)
		_card_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card_col.add_child(_card_big)

	signal changed

	func show_text(title: String, body: String) -> void:
		_title.text = title
		_body.text = body
		_panel.visible = true
		PRTheme.wipe_in(_panel, 0.0, 0.25)
		changed.emit()

	## Moves the caption to the top of the screen (clear of the results menu).
	func to_top() -> void:
		_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_panel.grow_vertical = Control.GROW_DIRECTION_END
		_panel.offset_top = 24
		_panel.offset_bottom = 24

	func show_title(top: String, big: String) -> void:
		_card_top.text = top
		_card_big.text = big
		_card.visible = true
		PRTheme.pop(_card_big, 0.2, 0.3)

	func hide_title() -> void:
		_card.visible = false
