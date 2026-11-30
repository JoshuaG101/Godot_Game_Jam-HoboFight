class_name PRRouteBot
extends RefCounted
## A scripted Runner that plays one team's course start to finish, working the
## HELP machines the way that team's Buddy would. Used by the route test, the
## full-match playthrough test and the tutorial recorder.
##
## Every method is a coroutine: `await bot.s1()`. The bot presses the team's
## real input actions, so the Runner moves exactly as a player would.

var tree: SceneTree
var runner: PRRunner
var course: PRCourse
var team := 0
## Print every move (for debugging a route).
var trace := false
## Set to stop the bot: every move returns at its next frame.
var cancelled := false
## Physics frame the current section started on (for trace timings).
var section_start := 0


func _init(p_runner: PRRunner, p_course: PRCourse) -> void:
	runner = p_runner
	course = p_course
	team = p_runner.team
	tree = p_runner.get_tree()


# --- The six sections --------------------------------------------------------------

func s1() -> void:
	await walk_to(-1.9)
	await hop_onto(-0.3, 1.2)
	lap("crate")
	await jump_to(2.8, 3.0)
	lap("ledge")
	await walk_to(5.4)
	var l1 := dev("L1") as PRLift
	await drive(l1, l1.track.length())
	lap("lift")
	await walk_to(2.5)


func s2() -> void:
	await walk_to(1.5)
	await jump_to(-1.0, 14.4)
	lap("crumble")
	await jump_to(-3.75, 15.0)
	lap("step")
	var ap1 := dev("AP1") as PRLift
	await wait_until(func() -> bool: return ap1.travel < 0.1, 900)
	await hop_onto(-6.0, 16.2)
	lap("on AP1")
	await ride(ap1, func() -> bool: return ap1.travel > ap1.track.length() - 0.05, 0.0)
	await jump_to(-2.75, 22.8)
	lap("ledge A")
	await walk_to(-1.95)
	await jump_to(2.25, 24.2)
	lap("ledge B")
	await walk_to(2.85)
	await jump_to(5.5, 25.6)


func s3() -> void:
	var rs := dev("RuneSteps") as PRSwapSteps
	await walk_to(4.5)
	# Buddy: make the blue (set 0) steps solid.
	if rs.solid_set != 0:
		rs.press(team)
	await frames(10)
	await hop_onto(1.75, 27.8)
	lap("SW1")
	# Sets: SW1 blue, SW2 + SW3 gold, SW4 blue. Once the feet clear the next
	# step, the Buddy switches sets; SW2 → SW3 is the same set.
	await rune_jump(rs, -0.75, 29.6)
	lap("SW2")
	await walk_to(-0.4)
	await hop_onto(1.75, 31.4)
	lap("SW3")
	await walk_to(1.4)
	await rune_jump(rs, -0.75, 33.2)
	lap("SW4")
	await walk_to(-1.1)
	await jump_to(-3.4, 35.0)
	await walk_to(-5.5)


func s4() -> void:
	await climb(52.0, -1.75, -1)


func s5() -> void:
	var d1 := dev("D1") as PRDrawbridge
	d1.press(team)
	await wait_until(func() -> bool: return d1.is_solid, 120)
	await walk_to(4.5)
	lap("bridge 1")
	var l2 := dev("L2") as PRLift
	await walk_to(6.0)
	await drive(l2, l2.track.length())
	lap("lift")
	await walk_to(3.5)
	var d2 := dev("D2") as PRDrawbridge
	await wait_until(func() -> bool: return d2.phase == PRDrawbridge.Phase.IN, 600)
	d2.press(team)
	await wait_until(func() -> bool: return d2.is_solid, 120)
	await walk_to(-4.0)


func s6() -> void:
	var ap2 := dev("AP2") as PRLift
	var ap3 := dev("AP3") as PRLift
	await wait_until(func() -> bool: return ap2.travel < 0.1, 900)
	await walk_to(-6.0)
	lap("on AP2")
	await ride(ap2, func() -> bool: return ap2.travel > ap2.track.length() - 0.05, 0.0)
	await jump_to(-2.25, 67.4)
	lap("ledge A")
	await walk_to(-1.4)
	await wait_until(func() -> bool: return ap3.travel < 0.1, 900)
	await hop_onto(0.5, 69.0)
	lap("on AP3")
	await ride(ap3, func() -> bool: return ap3.travel > ap3.track.length() - 0.05, 0.0)
	await jump_to(6.0, 70.8)
	lap("ledge B")
	await walk_to(5.4)
	await jump_to(1.5, 72.6)
	lap("ledge C")
	await walk_to(0.9)
	await jump_to(-2.25, 74.4)
	await frames(20)


## Runs the section that starts at the Runner's current checkpoint (1–6).
func run_section(index: int) -> void:
	section_start = Engine.get_physics_frames()
	match index:
		1:
			await s1()
		2:
			await s2()
		3:
			await s3()
		4:
			await s4()
		5:
			await s5()
		6:
			await s6()
	steer(0)
	release(&"jump")


# --- Moves -----------------------------------------------------------------------

func x() -> float:
	return runner.global_position.x - course.global_position.x


func dev(node_name: String) -> Node:
	return course.get_node("Devices/" + node_name)


func lap(what: String) -> void:
	if trace:
		print("    %-9s %5.2f s  at (%.2f, %.2f)  cp %d" % [what, (Engine.get_physics_frames() - section_start) / 60.0, x(), runner.global_position.y, runner.checkpoint_index])


func press(a: StringName) -> void:
	Input.action_press(PRInput.runner_action(team, String(a)))


func release(a: StringName) -> void:
	Input.action_release(PRInput.runner_action(team, String(a)))


func steer(dir: int) -> void:
	if dir < 0:
		release(&"right")
		press(&"left")
	elif dir > 0:
		release(&"left")
		press(&"right")
	else:
		release(&"left")
		release(&"right")


func frames(n: int) -> void:
	for i in n:
		if cancelled:
			return
		await tree.physics_frame


func wait_until(cond: Callable, max_frames: int) -> void:
	for i in max_frames:
		if cancelled or cond.call():
			return
		await tree.physics_frame


func walk_to(target_x: float, max_frames := 400) -> void:
	for i in max_frames:
		await tree.physics_frame
		if cancelled:
			break
		var dx := target_x - x()
		if absf(dx) < 0.15:
			break
		# Ease off near the target so the bot doesn't overshoot.
		steer(int(signf(dx)) if absf(dx) > 0.6 or absf(runner.velocity.x) < 3.0 else 0)
	steer(0)
	await frames(12)


## Jump straight up, steer over the target once the feet clear its top, land.
func hop_onto(center_x: float, top_y: float) -> void:
	press(&"jump")
	var airborne := false
	for i in 150:
		await tree.physics_frame
		if cancelled:
			break
		if runner.global_position.y > top_y + 0.05:
			var dx := center_x - x()
			steer(int(signf(dx)) if absf(dx) > 0.25 else 0)
		if not runner.is_on_floor():
			airborne = true
		elif airborne and runner.velocity.y <= 0.0:
			break
	release(&"jump")
	steer(0)
	await frames(10)


## A running jump: steer toward the target from the start, stop over it.
func jump_to(center_x: float, top_y: float) -> void:
	press(&"jump")
	var airborne := false
	for i in 150:
		await tree.physics_frame
		if cancelled:
			break
		var dx := center_x - x()
		var over := runner.global_position.y > top_y + 0.05
		steer(int(signf(dx)) if absf(dx) > 0.3 or not over else 0)
		if not runner.is_on_floor():
			airborne = true
		elif airborne and runner.velocity.y <= 0.0:
			break
	release(&"jump")
	steer(0)
	await frames(10)


## A jump between Rune Steps: the Buddy switches sets once the feet clear the
## next step's top, then the bot steers onto it.
func rune_jump(rs: PRSwapSteps, center_x: float, top_y: float) -> void:
	press(&"jump")
	var switched := false
	var airborne := false
	for i in 150:
		await tree.physics_frame
		if cancelled:
			break
		var y := runner.global_position.y
		if not switched and y > top_y + 0.1:
			rs.press(team)
			switched = true
		var dx := center_x - x()
		var over := y > top_y + 0.05
		steer(int(signf(dx)) if absf(dx) > 0.3 or not over else 0)
		if not runner.is_on_floor():
			airborne = true
		elif airborne and switched and runner.velocity.y <= 0.0:
			break
	release(&"jump")
	steer(0)
	await frames(10)


## Hold a Lift (as its Buddy would) until it has travelled `to`.
func drive(lift: PRLift, to: float) -> void:
	for i in 600:
		lift.hold(team)
		await tree.physics_frame
		if cancelled:
			break
		if lift.travel >= to - 0.01:
			break
	await frames(15)


## Stay on a moving platform (near its centre + offset) until cond is true.
func ride(lift: PRLift, cond: Callable, offset: float) -> void:
	for i in 900:
		await tree.physics_frame
		if cancelled:
			break
		var px := lift.get_platform_body().global_position.x - course.global_position.x + offset
		var dx := px - x()
		steer(int(signf(dx)) if absf(dx) > 0.2 else 0)
		if cond.call():
			break
	steer(0)
	await frames(5)


## Alternating wall-jump climb. first_dir is the first wall to jump at (+1 =
## right). The bot steers away from the wall it just used; once a jump clears
## exit_y it carries the Runner onto the exit ledge.
func climb(exit_y: float, exit_x: float, first_dir: int) -> void:
	steer(first_dir)
	press(&"jump")
	await frames(8)
	release(&"jump")
	for i in 1500:
		await tree.physics_frame
		if cancelled:
			break
		var y := runner.global_position.y
		if runner.is_on_floor() and y >= exit_y - 0.2:
			break
		var last: int = runner._last_wall_side
		steer(last if last != 0 else first_dir)
		var wall := runner._probe_wall()
		if runner.is_on_floor() or (wall != 0 and wall != last):
			press(&"jump")
			await tree.physics_frame
			release(&"jump")
	await walk_to(exit_x)
