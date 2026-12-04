extends Label

# Emitted when the collection phase finishes naturally.
signal time_up

@export var starting_time: int = 30
var time_left: int
var is_running: bool = true

func _ready() -> void:
	time_left = starting_time
	update_timer_display()
	# The match controller starts the timer after the instructions screen.

func update_timer_display() -> void:
	text = "Time: " + str(time_left)

func start_countdown() -> void:
	while time_left > 0 and is_running:
		await get_tree().create_timer(1.0).timeout
		if not is_running or not is_inside_tree():
			return
		time_left -= 1
		update_timer_display()
	if time_left == 0 and is_running:
		is_running = false
		print("TIME UP! Starting UNO Phase.")
		time_up.emit()

func stop_countdown() -> void:
	is_running = false
