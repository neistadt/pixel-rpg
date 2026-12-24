class_name LiveBot
extends RunPlayer
## A bot that plays a new game here and now, in the game as it is on this device, instead of a
## recording ([GameView] treats both alike). It has a world of its own that is never stored, so the
## player's games stay as they are. It plays until it has beaten a boss, or whoever watches has seen
## enough.

## Goes on this long after the boss (s).
const AFTER_BOSS := 5.0
## Fights with what there is to be found: only swords, so far.
const STYLE := "sword"
## What the bot is doing ([member Bot.doing]), for whoever watches.
const DOING: Dictionary = {
	"wander": "EXPLORING", "water": "FOLLOWING THE WATER", "look": "HAVING A LOOK", "entrance": "GOING INTO A DUNGEON", "explore": "EXPLORING THE DUNGEON", "stairs": "TAKING THE STAIRS",
	"boss": "GOING TO THE BOSS", "leave": "LEAVING THE DUNGEON", "return": "GOING BACK TO THE DUNGEON", "grind": "GETTING STRONGER",
	"mission": "ON A MISSION", "talk": "TALKING", "lesson": "LEARNING TO BLOCK", "pet": "CALMING A PET",
	"fight": "FIGHTING", "heal": "GETTING A HEART",
}

var _skill: BotSkill
var _bots: BotSkill.Book
var _bot: Bot = null
var _time: float = 0.0
var _won_at: float = -1.0
## When it last found something out.
var _news_at: float = -100.0


func _init(skill: BotSkill, bots: BotSkill.Book, seed_value: int) -> void:
	var about := RunRecording.new()
	about.info = {"kind": BotRun.JOURNEY, "skill": skill.id}
	about.world_seed = seed_value
	about.look = BotRun.look_for(seed_value)
	# As everybody starts. The bots differ in how well they play, not in what they bring.
	about.gear = Equipment.NOTHING
	super(about)
	_skill = skill
	_bots = bots
	_going_to = -1


## The same kind of bot, for another game.
func another() -> LiveBot:
	return LiveBot.new(_skill, _bots, randi_range(1, 999999))


## It plays with the rules' step of this device (steps a second).
func begin(w: GameWorld, rate: int) -> void:
	run.step_rate = rate
	w.play_log.on = true
	_bot = Bot.new(_skill, _bots.style(STYLE), _bots.view, rate, run.world_seed, _bots.pace)


func is_live() -> bool:
	return true


func done() -> bool:
	return _won_at >= 0.0 and _time >= _won_at + AFTER_BOSS


func before_step(w: GameWorld, _ranged_now: bool, swap: Callable) -> void:
	_waited = waiting(w)
	if _waited:
		return
	controls = _bot.decide(w)
	if controls.acts & HeroControls.PRESS:
		pressing = true
	if controls.acts & HeroControls.RELEASE:
		pressing = false
	controls.apply(w, swap)


func after_step(w: GameWorld) -> void:
	if _waited:
		return
	step += 1
	_time = float(step) / run.step_rate
	for r: PlayLog.Row in w.play_log.rows:
		if _bot.learn(w, r):
			_news_at = _time
		if r.kind == "died":
			_bot.plan.lost(w)
	# Nobody reads them later.
	w.play_log.rows.clear()
	if _won_at < 0.0 and not w.beaten.is_empty():
		_won_at = _time


func jump(_w: GameWorld, _to: int) -> void:
	pass


func jump_to_next_mark(_w: GameWorld) -> void:
	pass


## "3:12   LOOKING AROUND"
func progress() -> String:
	var now := "BOSS BEATEN" if _won_at >= 0.0 else str(DOING.get(_bot.doing if _bot != null else "", ""))
	var news := ""
	if _bot != null and _bot.learning.newest != "" and _time - _news_at < BotLearning.SAY_FOR:
		news = BotLearning.news(_bot.learning.newest)
	return "%s   %s%s" % [ReplayBar.clock(_time), now, news]
