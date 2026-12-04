extends Area3D

# Each pickup displays the color of the action card it awards.
const CARD_TYPES: Array[String] = ["+2", "+4", "SKIP", "REVERSE", "WILD", "SHIELD"]
const CARD_COLORS: Array[Color] = [Color("e94e54"), Color("efae38"), Color("398ed1"), Color("38a87b"), Color("a46be0"), Color("5274bd")]
var card_type: String = ""

func configure_card() -> void:
	if card_type.is_empty():
		card_type = CARD_TYPES.pick_random()
	var material := StandardMaterial3D.new()
	material.albedo_color = CARD_COLORS[CARD_TYPES.find(card_type)]
	material.emission_enabled = true
	material.emission = material.albedo_color
	material.emission_energy_multiplier = 0.35
	$CardMesh.material_override = material



# Called when the node enters the card is added to the scene.
func _ready() -> void:
	configure_card()
	# Connect the collision detection signal.
	body_entered.connect(_on_body_entered)


# Called when a physics body enters the card's area.
func _on_body_entered(body: Node3D) -> void:
	#check if the object is a player.
	if body is CharacterBody3D and body.has_method("collect_card") and not body.collection_phase_finished and body.alive:
		
		# Increase the player's card counter.
		body.collect_card(card_type)
		# Display a message for testing purpose.
		print("Player collected a card!")
		
		# Remove the collected card from the scene.
		queue_free()
