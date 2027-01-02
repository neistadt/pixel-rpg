class_name Chest
extends RefCounted
## What lies in a chest and the hero taking it, thing by thing or all at once (David, Jan 2). The world stands still while it is
## open ([method Mission.holds_still]). What is left behind stays in it.

## Instead of the number of a thing, in [method use].
const ALL := 100
const LEAVE := 101

## Ids of items ([method Equipment.item]) and keys ([KeyDef]).
var things: Array[String] = []
## Words of the story for the keys in it ([method Keyring.find]).
var words: Dictionary = {}
var is_open: bool = false
## The tutorial's first chest: it stays open until it is empty (David, Jan 2).
var must_empty: bool = false


func reset() -> void:
	things.clear()
	is_open = false
	must_empty = false


func open(w: GameWorld) -> void:
	is_open = true
	must_empty = w.tips.waits_for_chest()
	w.sound("door")
	w.note("chest", "opened", things.size())


## What the player chose: the number of a thing, [constant ALL] or [constant LEAVE].
func use(w: GameWorld, choice: int) -> void:
	if not is_open:
		return
	if choice == LEAVE:
		close(w)
	elif choice == ALL:
		while not things.is_empty():
			_take(w, 0)
		close(w)
	elif choice >= 0 and choice < things.size():
		_take(w, choice)
		if things.is_empty():
			close(w)


func _take(w: GameWorld, i: int) -> void:
	var id := things[i]
	things.remove_at(i)
	# The screen shows it: no words over the hero.
	var said := w.gains.size()
	if w.gear == null or not w.gear.find(w, id):
		w.keyring.find(w, id, words)
	w.gains.resize(mini(said, w.gains.size()))
	w.sound("pickup")
	w.note("chest", "took " + id, things.size())
	w.save_wanted = true


func close(w: GameWorld) -> void:
	if must_empty and not things.is_empty():
		return
	if must_empty:
		w.tips.seen[Tips.CHEST] = true
	is_open = false
	must_empty = false
	if not things.is_empty():
		w.note("chest", "left", things.size())
