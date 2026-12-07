extends Control

@export_file("*.tscn") var game_scene_path: String = "res://Scenes/playableAreas/Gamedemo.tscn"

@onready var play_button: Button = %PlayButton
@onready var settings_button: Button = %SettingsButton
@onready var quit_button: Button = %QuitButton
@onready var options_panel: Control = $OptionsPanel


func _ready() -> void:
	if options_panel:
		options_panel.visible = false

	play_button.pressed.connect(_on_play_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

	# Helps keyboard and gamepad navigation start on Play
	play_button.grab_focus()


func _on_play_pressed() -> void:
	get_tree().change_scene_to_file(game_scene_path)


func _on_settings_pressed() -> void:
	if options_panel:
		options_panel.visible = not options_panel.visible


func _on_quit_pressed() -> void:
	get_tree().quit()
