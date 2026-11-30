class_name PRIntroScreen
extends Control
## The minigame introduction: what PlatformRace is about, the rules in four
## lines, and a card for every player with their major, its power and their own
## controls. Each player presses their confirm key (Runner: Jump, Buddy: Action)
## when ready; the race starts once all four are ready, or after AUTOSTART
## seconds. Tab (or a pad's Back / Select button) opens the tutorial video.

signal confirmed
signal tutorial_requested

const AUTOSTART := 60.0
## Seconds everyone must be ready before the race starts (a beat to see it).
const READY_DELAY := 0.6
const TUTORIAL_PATH := "res://Minigames/PlatformRace/race/tutorial/tutorial.ogv"

const RULES: Array[Array] = [
	["RUN", "Climb six sections. First through the FINISH wins."],
	["✚ HELP", "Buddy works your tower's glowing machines."],
	["✕ HINDER", "Or drops barrels and traps on the other tower."],
	["POWER", "Your major gives you a special ability."],
]

var input: PRInput
var roster: PRRoster
var ready_flags: Array[bool] = [false, false, false, false]
## Seconds until the race starts by itself.
var time_left := AUTOSTART
## The countdown waits while the tutorial is open.
var paused := false

var _cards: Array[PanelContainer] = []
var _status: Array[HBoxContainer] = []
var _timer_label: Label
var _tutorial_button: Button
var _all_ready_time := 0.0
var _built := false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


static func has_tutorial() -> bool:
	return ResourceLoader.exists(TUTORIAL_PATH)


func open(p_input: PRInput, p_roster: PRRoster) -> void:
	input = p_input
	roster = p_roster
	if not _built:
		_build()
	ready_flags = [false, false, false, false]
	time_left = AUTOSTART
	paused = false
	_all_ready_time = 0.0
	for slot in PRConfig.SLOT_COUNT:
		_fill_card(slot)
	_refresh_timer()
	visible = true
	for i in _cards.size():
		PRTheme.wipe_in(_cards[i], 0.06 * i)


func close() -> void:
	visible = false


func all_ready() -> bool:
	return not ready_flags.has(false)


## Marks a seat ready (its confirm key, or a test).
func set_ready(slot: int) -> void:
	if ready_flags[slot]:
		return
	ready_flags[slot] = true
	PRSfx.emit(self, "ready", -3.0)
	_fill_status(slot)
	PRTheme.pop(_cards[slot], 0.06)


func _process(delta: float) -> void:
	if not visible or input == null or paused:
		return
	for slot in PRConfig.SLOT_COUNT:
		if Input.is_action_just_pressed(PRInput.seat_confirm(slot)):
			set_ready(slot)
	if Input.is_action_just_pressed(&"pr2_tutorial") and has_tutorial():
		tutorial_requested.emit()
		return
	time_left = maxf(time_left - delta, 0.0)
	_refresh_timer()
	if all_ready():
		_all_ready_time += delta
	if time_left <= 0.0 or _all_ready_time >= READY_DELAY:
		paused = true # fire once
		confirmed.emit()


# --- Drawing --------------------------------------------------------------------------

func _build() -> void:
	_built = true
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 28
	col.offset_right = -28
	col.offset_top = 18
	col.offset_bottom = -16
	col.add_theme_constant_override("separation", 12)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	col.add_child(PROverlays.header("PLATFORM RACE", "Race your Runner to the top of the tower. Your Buddy helps you, or slows the other team down."))

	var rules := HBoxContainer.new()
	rules.alignment = BoxContainer.ALIGNMENT_CENTER
	rules.add_theme_constant_override("separation", 10)
	rules.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rules)
	for r in RULES:
		var box := VBoxContainer.new()
		box.custom_minimum_size = Vector2(250, 0)
		box.add_theme_constant_override("separation", 3)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var color := PRConfig.HINDER_COLOR if str(r[0]).contains("HINDER") else (PRTheme.GOLD if r[0] == "POWER" else PRTheme.WHITE)
		var c := PRTheme.chip(str(r[0]), color, 14)
		c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		box.add_child(c)
		var line := PRTheme.label(str(r[1]), 13, PRTheme.WHITE)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(line)
		rules.add_child(box)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	_cards.resize(PRConfig.SLOT_COUNT)
	_status.resize(PRConfig.SLOT_COUNT)
	for team in 2:
		var side := VBoxContainer.new()
		side.add_theme_constant_override("separation", 8)
		side.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var head := PRTheme.chip("%s TEAM" % PRConfig.team_name(team).to_upper(), PRConfig.team_color(team), 16)
		head.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		side.add_child(head)
		for role in 2:
			var slot := PRRoster.slot_for(team, role)
			var card := PanelContainer.new()
			card.custom_minimum_size = Vector2(470, 0)
			card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			side.add_child(card)
			_cards[slot] = card
		row.add_child(side)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 22)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(foot)
	_tutorial_button = Button.new()
	_tutorial_button.text = "▶  WATCH TUTORIAL   [TAB]"
	_tutorial_button.focus_mode = Control.FOCUS_NONE
	_tutorial_button.add_theme_font_override("font", PRTheme.display_font())
	_tutorial_button.add_theme_font_size_override("font_size", 16)
	var sb := PRTheme.fill(PRTheme.GOLD, PRTheme.LEAN, 18, 5)
	var hover := PRTheme.fill(PRTheme.WHITE, PRTheme.LEAN, 18, 5)
	for state in ["normal", "focus"]:
		_tutorial_button.add_theme_stylebox_override(state, sb)
	for state in ["hover", "pressed"]:
		_tutorial_button.add_theme_stylebox_override(state, hover)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_tutorial_button.add_theme_color_override(c, PRTheme.INK)
	_tutorial_button.pressed.connect(func() -> void: tutorial_requested.emit())
	_tutorial_button.visible = has_tutorial()
	foot.add_child(_tutorial_button)
	var hint := PRTheme.label("Everyone: press your Jump / Action key when ready", 14, PRTheme.MUTED)
	foot.add_child(hint)
	_timer_label = PRTheme.title("", 18, PRTheme.GOLD)
	foot.add_child(_timer_label)


func _fill_card(slot: int) -> void:
	var card := _cards[slot]
	var team := PRRoster.slot_team(slot)
	var is_runner := PRRoster.slot_role(slot) == PRConfig.ROLE_RUNNER
	var color := PRConfig.team_color(team)
	var m := roster.majors[slot]
	var info := PRMajors.info(m)
	card.add_theme_stylebox_override("panel", PRTheme.panel(color, PRTheme.NAVY, 0.9))
	PRTheme.clear(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(head)
	head.add_child(PRTheme.chip(PRBoardLink.player_tag(slot), color, 14))
	head.add_child(PRTheme.label("RUNNER" if is_runner else "BUDDY", 15, color, PRTheme.display_font()))
	head.add_child(PRTheme.label("·  %s" % input.device_name(slot), 12, PRTheme.MUTED))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(spacer)
	var status := HBoxContainer.new()
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(status)
	_status[slot] = status
	_fill_status(slot)

	box.add_child(PRTheme.title("%s  %s" % [PRMajors.icon(m), str(info["name"]).to_upper()], 20, PRTheme.WHITE))
	var power := PRTheme.label("%s: %s" % [info["runner" if is_runner else "buddy"], info["runner_text" if is_runner else "buddy_text"]], 13, PRTheme.GOLD)
	power.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(power)
	var items: Array = []
	for pair in input.controls_for(slot):
		items.append("[%s]" % pair[1])
		items.append(_short(str(pair[0])))
	box.add_child(PRTheme.row(items, 12, PRTheme.WHITE, 4))


func _fill_status(slot: int) -> void:
	var status := _status[slot]
	PRTheme.clear(status)
	if ready_flags[slot]:
		status.add_child(PRTheme.chip("READY ✓", PRTheme.GOLD, 13))
	else:
		var key := input.key_name(slot, "jump" if PRRoster.slot_role(slot) == PRConfig.ROLE_RUNNER else "action")
		status.add_child(PRTheme.row(["press", "[%s]" % key], 12, PRTheme.MUTED, 4))


## Shorter control labels for the compact card row.
static func _short(label: String) -> String:
	match label:
		"Aim / pick machine":
			return "aim"
		"Respawn (hold)":
			return "respawn"
		"Help ⇄ Hinder":
			return "⇄"
		"Power barrel":
			return "power"
	return label.to_lower()


func _refresh_timer() -> void:
	_timer_label.text = "STARTS IN %s" % PRTheme.time_text(ceilf(time_left), false)
