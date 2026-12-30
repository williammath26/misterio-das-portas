extends Node3D

var title := "Porta"
var locked := false
var action := Callable() # se definida, a porta leva a outro lugar
var is_open := false
var open_angle := -1.6

func toggle() -> void:
	if locked or (action.is_valid() and is_open):
		return
	is_open = not is_open
	var tween := create_tween()
	tween.tween_property(self, "rotation:y", open_angle if is_open else 0.0, 1.0).set_trans(Tween.TRANS_SINE)
	if action.is_valid():
		tween.tween_callback(action)

func close_now() -> void:
	is_open = false
	rotation.y = 0.0

func prompt_text() -> String:
	if locked:
		return title + " (trancada)"
	if action.is_valid():
		return "[E] " + title
	return ("[E] Fechar " if is_open else "[E] Abrir ") + title
