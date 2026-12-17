extends Node
## Switches between the title screen and the game. Android back: game -> title -> quit.
## Run with `-- --smoke` to skip the title and let the game play itself (CI).

var _current: Node = null


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--smoke"):
		_start_game(true)
	else:
		_show_title()


func _show_title() -> void:
	var title := TitleView.new()
	title.start_requested.connect(func() -> void: _start_game(false))
	_swap(title)


func _start_game(smoke: bool) -> void:
	var game := GameView.new()
	game.smoke = smoke
	_swap(game)


func _swap(next: Node) -> void:
	if _current != null:
		_current.queue_free()
	_current = next
	add_child(next)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _current is GameView:
			_show_title()
		else:
			get_tree().quit()
