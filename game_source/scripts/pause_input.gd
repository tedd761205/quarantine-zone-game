extends Node

var game_manager: Node

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key_code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key_code in [KEY_ESCAPE, KEY_P]:
		if is_instance_valid(game_manager) and game_manager.has_method("toggle_pause"):
			game_manager.call("toggle_pause")
		get_viewport().set_input_as_handled()
