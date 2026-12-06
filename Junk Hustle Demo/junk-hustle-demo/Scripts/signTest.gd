extends StaticBody3D

@export_multiline var sign_text: String = "This is a test zone! Welcome and stay awhile!"
@export var display_duration := 3.0 # How long the text stays on screen in seconds

@onready var sign_label: Label = $CanvasLayer/Control/SignLabel

var _timer := 0.0

func _ready() -> void:
	# Ensure the label starts hidden
	if sign_label:
		sign_label.visible = false
		sign_label.text = sign_text

func _process(delta: float) -> void:
	# Handle auto-hiding the text after a few seconds
	if sign_label and sign_label.visible:
		_timer -= delta
		if _timer <= 0.0:
			sign_label.visible = false

# This function is triggered when the player looks at the sign and presses E
func interact(_interactor: Node = null) -> void:
	# This prints directly to the Godot Editor console at the bottom
	print("INTERACTED WITH SIGN: ", sign_text)
	
	if sign_label:
		sign_label.text = sign_text
		sign_label.visible = true
		_timer = display_duration # Reset the timer
