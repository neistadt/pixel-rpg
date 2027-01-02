class_name Bot
extends RefCounted
## Plays the hero with two thumbs ([HeroControls]), as a person might: it acts on what was on the
## screen a moment ago, its thumbs take time to move, it misjudges distances, misses tells and
## now and then doesn't pay attention. [BotSkill] says how much of each.

const T := GridPhysics.TILE
## Looks this often (steps); the thumb moves as often.
const LOOK_EVERY := 4
## Whoever comes this close (px) is fought.
const FIGHT_AT := 120.0
## Whoever it was just fighting is gone after as far as this.
const FOLLOW := 200.0
## Gives an enemy up after this long without hurting it (s), for that long.
const GIVE_UP := 12.0
const LEAVE_BE := 20.0
## The thumb's full reach (px of [HeroControls]).
const REACH := 40.0
## Enough to turn the hero (and the shield) without walking off.
const TURN := 8.0
## Reads a page of a talk for about this long (s), and says the first thing that comes to mind this often.
const READING := 1.6
const FIRST_ANSWER := 0.7
## An average bot tries a button it doesn't know after about this long without a fight (s).
const CURIOUS := 90.0
## Chance that a tap on ATK turns into holding it, or slides off it, while it doesn't know what that does.
const SLIP := 0.03

## What an enemy is up to that hurts soon.
enum Tell { NONE, LUNGE, SLAM, BLAST, BLOW }
## What the bot does about it.
enum Answer { NOTHING, BLOCK, STEP, DASH }


## An enemy or shot as it was on the screen, from where the hero was.
class Seen:
	extends RefCounted
	var enemy: Actors.Enemy
	var at: Vector2
	var tell: Tell = Tell.NONE
	## SLAM: where it comes down; the others: where it is.
	var danger: Vector2
	var danger_reach: float = 0.0


## One look at the screen.
class Look:
	extends RefCounted
	var step: int
	var hero: Vector2
	var seen: Array[Seen] = []


## How well it plays by now, at best like [member learning] was told.
var skill: BotSkill
var learning: BotLearning
var style: BotSkill.Style
## It fights with a bow as well: by its style, or since the hunter gave it one.
var _has_bow: bool = false
## What it put in the bag to have room for the wand.
var _for_wand: String = ""
## What it is doing, for the log: "fight", "heal", or what [member BotGuide.aim] says.
var doing: String = ""
var _view: Vector2
var _rate: float
var _rng := RandomNumberGenerator.new()
var plan: BotPlan
var _guide: BotGuide
var _looks: Array[Look] = []
var _controls := HeroControls.new()
var _thumb: Vector2 = Vector2.ZERO
var _want: Vector2 = Vector2.ZERO
var _step: int = 0
var _think_at: int = 0
var _tap_at: int = 0
var _dash_at: int = -1
var _away_until: int = 0
## Buttons to press later: [step, acts, direction].
var _later: Array[Array] = []
## Charging up to this level (0 = not).
var _charge_to: int = 0
var _charge_from: int = 0
## Animals that killed it: id -> the level it was then.
var _killed_by: Dictionary = {}
## Enemy uid -> [tell, answer, side].
var _answers: Dictionary = {}
## Enemy uid -> when the bot loses patience, and until when it lets it be; [seconds, hit points].
var _patience: Dictionary = {}
var _ignored: Dictionary = {}
var _side: float = 1.0
var _was_at: Vector2 = Vector2.INF
var _placed: int = 0
## When it taps on in a talk (0 = it only just began).
var _read_at: int = 0
var _knows_sign: bool = false
var _fight_path: PackedVector2Array = []
var _fight_path_at: int = -1000
## How far off (radians) it aims the next shot.
var _off: float = 0.0


func _init(how: BotSkill, armed: BotSkill.Style, view_tiles: Vector2, rate: int, seed_value: int, pace: BotLearning.Pace) -> void:
	learning = BotLearning.new(how, armed, pace)
	skill = learning.skill()
	style = armed
	_has_bow = armed.bow
	_view = view_tiles * T
	_rate = rate
	_rng.seed = seed_value
	plan = BotPlan.new(how.patience)
	_guide = BotGuide.new(_rng, plan, _view, how.curious, how.sights)
	_guide.passes = armed.passes
	if armed.melee:
		_guide.can_cut()


## The thumbs for the next step.
func decide(w: GameWorld) -> HeroControls:
	_step += 1
	_controls.acts = 0
	if w.mission.holds_still():
		_talk(w)
		return _controls
	_read_at = 0
	plan.at(w, 1.0 / _rate)
	var hero := Vector2(w.player.x, w.player.y)
	if _was_at != Vector2.INF and hero.distance_to(_was_at) > 60.0:
		# Carried off (stairs, a new start): what it saw means nothing now.
		_looks.clear()
		_guide.lose_way()
	_was_at = hero
	if doing == "fight":
		learning.fought += 1.0 / _rate
	if _step % _steps(1.0) == 0:
		skill = learning.skill()
		_dress(w)
	if _step % LOOK_EVERY == 0:
		_look(w)
		if _rng.randf() < skill.lapses / 60.0 * LOOK_EVERY / _rate:
			_away_until = _step + _steps(skill.lapse_time)
	if _step >= _think_at and _step >= _away_until:
		_think_at = _step + _steps(skill.think * _rng.randf_range(0.8, 1.2))
		_think(w)
	if _step % LOOK_EVERY == 0:
		_thumb = _thumb.move_toward(_want, REACH * skill.thumb_speed * LOOK_EVERY / _rate)
		_controls.thumb = Vector2i(_thumb.round())
	_press_buttons(w)
	return _controls


## Starts with the practice of someone who has come to [param level].
func start_at(level: int) -> void:
	learning.start_at(level, _rng)
	skill = learning.skill()


## Learns from what just happened. True if it found out about something new.
func learn(w: GameWorld, r: PlayLog.Row) -> bool:
	match r.kind:
		"hit":
			# It landed though it was aimed elsewhere.
			if not _looks.is_empty() and not _looks[-1].seen.is_empty() and w.tuning().auto_aim:
				var near := Vector2.INF
				for s: Seen in _looks[-1].seen:
					if s.at.length() < near.length():
						near = s.at
				if absf(rad_to_deg(w.player.aim.angle_to(near))) > 15.0:
					return learning.saw(BotLearning.AUTO_AIM, r.t, _rng)
		"died":
			_killed_by[r.what.get_slice(" ", 0)] = w.leveling.level
		"block":
			return learning.saw(BotLearning.SHIELD, r.t, _rng)
		"dash":
			return learning.saw(BotLearning.DASH, r.t, _rng)
		"tip":
			w.tips.read(w)
			if w.tips.book == null or w.tips.book.by_id(r.what) == null:
				return false
			# It is shown how, like everybody, if it looks (David, Dec 23: some tap it away).
			if learning.skips(r.what, _rng):
				w.note(Tips.SKIPPED, r.what)
				return false
			var shown := str(BotLearning.TIPS.get(r.what, ""))
			return shown != "" and learning.told(shown, r.t)
		"gift":
			if r.what == "bow":
				# The hunter says to take it in hand.
				_has_bow = true
				learning.meet_bow()
				return learning.told(BotLearning.SWAP, r.t)
		"swap":
			return learning.saw(BotLearning.SWAP, r.t, _rng)
		"attack":
			if r.what.begins_with("charged") or (r.what.begins_with("shot") and r.what != "shot 0"):
				return learning.saw(BotLearning.CHARGE, r.t, _rng)
		"hurt":
			# In a panic the thumb taps about.
			if not learning.knows(BotLearning.DASH) and _dash_at < 0 and _rng.randf() < 0.1:
				_dash_at = _step + _steps(0.2)
	return false


func _steps(seconds: float) -> int:
	return maxi(1, roundi(seconds * _rate))


# ------------------------------------------------------------------ seeing

func _look(w: GameWorld) -> void:
	var l := Look.new()
	l.step = _step
	l.hero = Vector2(w.player.x, w.player.y)
	for e: Actors.Enemy in w.enemies:
		var at := Vector2(e.x, e.y) - l.hero
		if absf(at.x) > _view.x or absf(at.y) > _view.y or e.attached() or Wildlife.is_hidden(e) or not w.in_sight(e.x, e.y):
			continue
		# Whoever sits in a narrow way has to go, once there is something to do it with.
		var blocks := e.def.immovable and e.post >= 0 and not w.weapon.unarmed
		if (Wildlife.harmless(e) and not blocks) or e.held:
			continue
		var s := Seen.new()
		s.enemy = e
		s.at = at
		_read_tell(e, s, l.hero)
		l.seen.append(s)
	_looks.append(l)
	var old := _step - _steps(skill.reaction)
	while _looks.size() > 1 and _looks[1].step <= old:
		_looks.pop_front()


static func _read_tell(e: Actors.Enemy, s: Seen, hero: Vector2) -> void:
	s.danger = s.at
	if e.fusing():
		s.tell = Tell.BLAST
		s.danger_reach = e.def.explode.blast_radius + 14.0
	elif e.leap_state != Actors.Enemy.LeapState.READY:
		s.tell = Tell.SLAM
		s.danger = e.leap_to - hero if e.airborne() else Vector2.ZERO
		s.danger_reach = e.radius + 5.0 + e.def.leap.land_radius + 8.0
	elif e.fist_state != Actors.Enemy.FistState.READY:
		s.tell = Tell.BLOW
		s.danger_reach = e.radius + e.def.fist.reach + e.def.fist.size + 8.0
	elif e.shaking > 0.0:
		s.tell = Tell.BLOW
		s.danger_reach = e.radius + 40.0
	elif e.state == Actors.Enemy.State.WINDUP or e.state == Actors.Enemy.State.DASH:
		var strike := e.def.wild.strike if e.def.wild != null else null
		if strike != null and (strike.kind == WildDef.Attack.SWIPE or strike.kind == WildDef.Attack.KICK):
			s.tell = Tell.BLOW
			s.danger_reach = e.radius + strike.reach + 12.0
		else:
			s.tell = Tell.LUNGE
			s.danger_reach = 110.0


# ------------------------------------------------------------------ deciding

func _think(w: GameWorld) -> void:
	_place_points(w)
	if w.swim.active or w.ledge_hop >= 0.0:
		_steer(_guide.way(w))
		return
	var l := _looks[0] if not _looks.is_empty() else null
	var foes := _foes(w, l)
	# Where they were on the screen, from where the hero is now.
	var moved := l.hero - Vector2(w.player.x, w.player.y) if l != null else Vector2.ZERO
	if _dodge(w, foes, moved):
		doing = "fight"
		return
	if _shake_off(w):
		doing = "fight"
		return
	var shot := _shot_coming(w)
	if shot != Vector2.ZERO:
		doing = "fight"
		_want = shot
		return
	var heart := _pickup(w, foes.is_empty())
	if heart != Vector2.ZERO:
		doing = "heal"
		_let_go(w)
		_steer(heart)
		return
	if foes.is_empty() and _break_pot(w):
		doing = "heal"
		return
	if not foes.is_empty():
		doing = "fight"
		_fight(w, foes[0], foes, moved)
		return
	if _is_with_neighbor(w) or _is_shooting_pack(w) or _is_freeing_cart(w) or _is_with_pet(w) or _is_trying_new(w):
		return
	doing = _guide.aim
	_let_go(w)
	if _has_bow and style.melee and not learning.knows(BotLearning.SWAP) and _rng.randf() < skill.think * skill.learns / CURIOUS:
		# Nothing going on: what does that button do?
		_controls.acts |= HeroControls.SWAP
	var way := _around_warnings(w, _guide.way(w), l, moved)
	_steer(way)
	doing = _guide.aim
	if style.melee and _branches_ahead(w, way):
		if w.weapon.ranged and _later.is_empty() and w.player.cooldown <= 0.0:
			_controls.acts |= HeroControls.SWAP
		_tap_attack(w)


## Reads on, and picks an answer. Takes all there is in a chest.
func _talk(w: GameWorld) -> void:
	doing = "talk"
	_later.clear()
	_charge_to = 0
	_thumb = Vector2.ZERO
	_want = Vector2.ZERO
	_controls.thumb = Vector2i.ZERO
	if _read_at == 0:
		_read_at = _step + _steps(READING)
	if _step < _read_at:
		return
	_read_at = _step + _steps(READING * _rng.randf_range(0.7, 1.3))
	_controls.acts = HeroControls.TALK
	_controls.stat = 0
	if w.mission.chest != null:
		_controls.stat = Chest.ALL
		return
	var n := w.mission.talk.ids.size()
	if n > 1 and w.mission.talk.is_last() and _rng.randf() > FIRST_ANSWER:
		_controls.stat = _rng.randi_range(1, n - 1)
	if style.passes and w.mission.talk.ids.has("not_now"):
		_controls.stat = w.mission.talk.ids.find("not_now")
	if n > 0 and _is_searching(w) and w.mission.talk.who not in ["hunter", "carter"]:
		# Heard it all.
		_controls.stat = n - 1


## Was it asked to look for the pet, now or earlier?
static func _is_searching(w: GameWorld) -> bool:
	return w.mission.quest.stage in ["search", "done"]


## Speaks to a neighbor with something to say, reads the sign, or stands there to block what is thrown.
func _is_with_neighbor(w: GameWorld) -> bool:
	if w.mission.lesson:
		var to := w.mission.person_at(w) - Vector2(w.player.x, w.player.y)
		doing = "lesson"
		_let_go(w)
		_want = to.normalized() * TURN if absf(w.player.aim.angle_to(to)) > 0.3 else Vector2.ZERO
		return true
	var near := w.mission.near(w)
	if near in ["", "folk"] or style.passes and near == "person" and w.mission.quest.stage == "asked" or near == "child" and w.mission.child.step == MissionChild.Step.HOME or near == "person" and not w.mission.has_news(w) or near == "hunter" and not w.mission.has_news_from(w, "hunter") or near == "carter" and not w.mission.carter_offers(w) and (not w.mission.has_news_from(w, "carter") or w.mission.cart.is_asked(w) and not w.mission.cart.is_done) or near == "sign" and _knows_sign:
		return false
	_knows_sign = _knows_sign or near == "sign"
	_let_go(w)
	_controls.acts |= HeroControls.PRESS
	return true


## The hunter waits for a shot at the pack: takes the bow in hand and shoots.
func _is_shooting_pack(w: GameWorld) -> bool:
	var camp := w.mission.hunter
	if not camp.waits or camp.is_down or not camp.is_here(w):
		return false
	doing = "lesson"
	_let_go(w)
	_want = Vector2.ZERO
	if w.player.cooldown > 0.0 or not _later.is_empty() or _step < _tap_at:
		return true
	if not w.weapon.ranged:
		if not w.gear.has_bow():
			return false
		_controls.acts |= HeroControls.SWAP
		_tap_at = _step + _steps(0.6)
		return true
	var to := camp.pack_at(w) - Vector2(w.player.x, w.player.y)
	if camp.target(w) == Vector2.INF:
		_steer(to.normalized())
	elif w.arrows_left > 0:
		_shoot(w, to, to.length())
	return true


## Melts the ice on the carter's cart, having said so.
func _is_freeing_cart(w: GameWorld) -> bool:
	var cart := w.mission.cart
	if not cart.is_asked(w) or cart.is_done or cart.at(w).distance_to(Vector2(w.player.x, w.player.y)) > CartStop.HEARS:
		return false
	doing = "lesson"
	_let_go(w)
	if cart.ice.target(w) != Vector2.INF:
		_melt(w)
	elif cart.ice.is_there(w):
		return false
	else:
		# What the carter has to say about it.
		_want = Vector2.ZERO
		_steer(Vector2.ZERO)
		_back_to_own(w)
	return true


## Nothing going on, and a bow, a staff or a wand that they have never used: what does it do?
func _is_trying_new(w: GameWorld) -> bool:
	if w.gear == null or w.swim.active:
		return false
	var for_magic := w.gear.has_magic() and not w.magic.book.is_empty() and not w.skills.used.has("magic")
	var for_bow := w.gear.owns_bow() and w.arrows_left > 0 and not w.skills.used.has("bow")
	if not for_magic:
		_back_to_own(w)
	if not for_magic and not for_bow:
		return false
	doing = "lesson"
	_let_go(w)
	_steer(Vector2.ZERO)
	if for_magic:
		_melt(w)
	elif _step >= _tap_at and _later.is_empty() and w.player.cooldown <= 0.0:
		_tap_at = _step + _steps(0.6)
		if w.weapon.ranged:
			_controls.acts |= HeroControls.PRESS
			_later.append([_step + _steps(0.07), HeroControls.RELEASE, Vector2.ZERO])
		elif w.gear.has_bow():
			_controls.acts |= HeroControls.SWAP
		else:
			# It stays beside what they fight with.
			for id: String in w.gear.bag():
				if w.gear.item(id) is WeaponDef and (w.gear.item(id) as WeaponDef).ranged:
					w.gear.wear(w, id, true, w.gear.place_of(w.gear.magic_weapon().id) if w.gear.magic_weapon() != null else "")
					break
	return true


## The fight goes on with what it knows.
func _back_to_own(w: GameWorld) -> void:
	if _for_wand != "":
		w.gear.wear(w, _for_wand, true, w.gear.place_of(w.gear.magic_weapon().id) if w.gear.magic_weapon() != null else "")
		_for_wand = ""


## Goes through the door of the den, lets the pet run into the shield, waits until it is a friend, and
## goes out again.
func _is_with_pet(w: GameWorld) -> bool:
	var home := w.map.home
	if home == null or w.mission.story.is_empty() or not _is_searching(w):
		return false
	var r := w.mission.rescue
	var hero := Vector2(w.player.x, w.player.y)
	var door := (Vector2(home.den.doorstep().position - w.map.origin) + Vector2(1.0, 0.5)) * T
	var inside := w._in_fort == home.den
	if not inside and (r.step not in [Rescue.Step.OPENED, Rescue.Step.UNLOCKED] or hero.distance_to(door) > T * 3.0):
		return false
	doing = "pet"
	_let_go(w)
	if r.ice.is_there(w):
		_melt(w)
		return true
	_back_to_own(w)
	var to := Vector2(r.x, r.y) - hero
	# In and out in one line with the door.
	var aside := Vector2(signf(door.x - hero.x), 0.0) if absf(hero.x - door.x) > 4.0 and absf(hero.y - door.y) > T else Vector2.ZERO
	if r.is_friend():
		_steer(aside if aside != Vector2.ZERO else Vector2(clampf((door.x - hero.x) / T, -1.0, 1.0), -1.0).normalized())
	elif hero.y < door.y + T * 5.0:
		_steer(aside if aside != Vector2.ZERO else Vector2(clampf((door.x - hero.x) / T, -1.0, 1.0), 1.0).normalized())
	else:
		_want = to.normalized() * TURN if absf(w.player.aim.angle_to(to)) > 0.3 else Vector2.ZERO
	return true


## Ice on the gate: takes the wand in hand, out of the bag if it is there, and casts at it.
func _melt(w: GameWorld) -> void:
	_want = Vector2.ZERO
	if w.player.cooldown > 0.0 or not _later.is_empty() or _step < _tap_at:
		return
	_tap_at = _step + _steps(0.6)
	if w.weapon.magic:
		_controls.acts |= HeroControls.PRESS | HeroControls.CAST | HeroControls.RELEASE
		_controls.stat = maxi(0, w.magic.book.find(w.magic.find(w.magic.on_tap(w.weapon))))
	elif w.gear.magic_weapon() != null:
		_controls.acts |= HeroControls.SWAP
	elif w.gear.magic_in_bag() != "":
		# What it fights with stays.
		for place: String in Equipment.WEAPON_PLACES:
			var id := w.gear.worn(place)
			if _for_wand == "" and id != "" and (w.gear.item(id) as WeaponDef).ranged == style.melee:
				_for_wand = id
				w.gear.wear(w, w.gear.magic_in_bag(), true, place)
	else:
		_want = Vector2(0.0, TURN)
		_tap_attack(w)


## Puts on armor from the bag that is better than what they wear (a player does it in the inventory).
func _dress(w: GameWorld) -> void:
	var id := w.gear.armor_in_bag() if w.gear != null else ""
	if id != "" and (w.gear.item(id) as ArmorDef).defense > w.gear.defense_at(w.gear.place_of(id)):
		w.gear.wear(w, id, true)


## Hurt, with a pot in view: there may be a heart in it.
func _break_pot(w: GameWorld) -> bool:
	if w.player.hp >= w.player.max_hp or not style.melee or w.weapon.ranged:
		return false
	var hero := Vector2(w.player.x, w.player.y)
	var best := Vector2.ZERO
	for tile: Vector2i in w.map.pots:
		var to := (Vector2(tile - w.map.origin) + Vector2(0.5, 0.5)) * GridPhysics.TILE - hero
		if w.pots.is_broken(tile) or absf(to.x) > _view.x or absf(to.y) > _view.y or (best != Vector2.ZERO and to.length() >= best.length()):
			continue
		if to.length() < 18.0 or BotGuide.clear(w.map, hero, hero + to - to.normalized() * 18.0):
			best = to
	if best == Vector2.ZERO:
		return false
	_let_go(w)
	_steer(best.normalized())
	if best.length() < 22.0:
		_tap_attack(w)
	return true


## Do broken branches lie right in front of the hero?
static func _branches_ahead(w: GameWorld, way: Vector2) -> bool:
	for far: float in [10.0, 18.0]:
		var c := BotGuide.cell_of(Vector2(w.player.x, w.player.y) + way * far)
		if way != Vector2.ZERO and w.map.branches_at(c.x, c.y):
			return true
	return false


## Does it leave this animal alone, as long as it only warns? Yes when badly hurt, or when one like it
## killed it and it isn't any stronger since.
func heeds(w: GameWorld, e: Actors.Enemy) -> bool:
	if e.mood != Actors.Enemy.Mood.WARN or not Wildlife.has_ranges(w, e):
		return false
	return w.player.hp * 2 <= w.player.max_hp or w.leveling.level <= int(_killed_by.get(e.def.id, 0))


## [param way], but around the animals whose warning it heeds.
func _around_warnings(w: GameWorld, way: Vector2, l: Look, moved: Vector2) -> Vector2:
	if l == null:
		return way
	for s: Seen in l.seen:
		var at := s.at + moved
		if s.enemy.hp <= 0 or not heeds(w, s.enemy) or at.length() > s.enemy.def.wild.sees:
			continue
		var to := at.normalized()
		if at.length() < s.enemy.def.wild.attacks * 1.4:
			return _free_way(w, -to)
		if way.dot(to) > 0.0:
			var past := way - to * way.dot(to)
			return _free_way(w, past.normalized() if past.length() > 0.2 else to.orthogonal() * _side)
	return way


## The enemies to care about, the nearest first.
func _foes(w: GameWorld, l: Look) -> Array[Seen]:
	var out: Array[Seen] = []
	if l == null:
		return out
	for s: Seen in l.seen:
		var e := s.enemy
		if e.hp <= 0 and not e.fusing():
			continue
		if heeds(w, e):
			continue
		if e.def.boss and e.guarding and (not w._aggro(e) or e.sitting() and not e.woken):
			continue
		var p: Array = _patience.get(e.uid, [])
		var far := FOLLOW if not p.is_empty() and w.time - float(p[2]) < 3.0 else FIGHT_AT
		if not e.def.boss and s.at.length() > far + e.radius:
			continue
		if w.time < float(_ignored.get(e.uid, -1.0)) and s.tell == Tell.NONE:
			continue
		out.append(s)
	out.sort_custom(func(a: Seen, b: Seen) -> bool: return a.at.length() - a.enemy.radius < b.at.length() - b.enemy.radius)
	return out


## Answers the tells it notices, once each. True if that is what the thumbs do now.
func _dodge(w: GameWorld, foes: Array[Seen], moved: Vector2) -> bool:
	var live: Dictionary = {}
	var acted := false
	for s: Seen in foes:
		if s.tell == Tell.NONE:
			continue
		var uid := s.enemy.uid
		var known: Array = _answers.get(uid, [])
		if known.is_empty() or int(known[0]) != s.tell:
			known = [s.tell, _pick_answer(w, s), 1.0 if _rng.randf() < 0.5 else -1.0]
		live[uid] = known
		if acted or int(known[1]) == Answer.NOTHING:
			continue
		var from := s.danger + moved
		if s.tell == Tell.SLAM and s.danger == Vector2.ZERO:
			from = s.at + moved
			if from.length() > s.enemy.def.leap.jump_range:
				continue
		elif from.length() > s.danger_reach:
			continue
		acted = true
		_drop_charge()
		if int(known[1]) == Answer.BLOCK:
			_want = from.normalized() * TURN
			continue
		var out := -from.normalized() if from.length() > 0.5 else Vector2.from_angle(_rng.randf() * TAU)
		if s.tell == Tell.LUNGE or (s.tell == Tell.SLAM and s.danger == Vector2.ZERO):
			# Out of its line.
			out = out.rotated(PI * 0.5 * float(known[2]))
		out = _free_way(w, out)
		_steer(out)
		if int(known[1]) == Answer.DASH and w.player.dash_cooldown <= 0.0 and not w.too_tired_to_dash() and _dash_at < 0:
			# Turns there first, then taps twice.
			_dash_at = _step + _steps(0.12)
	_answers = live
	return acted


func _pick_answer(w: GameWorld, s: Seen) -> Answer:
	if _rng.randf() > skill.notices:
		return Answer.NOTHING
	var can_block := w.has_shield() and learning.knows(BotLearning.SHIELD) and not w.stamina.tired and w.stamina.value > 25.0
	if can_block and (s.tell == Tell.LUNGE or (s.tell == Tell.BLOW and s.enemy.shaking <= 0.0)) and _rng.randf() < skill.blocks:
		return Answer.BLOCK
	return Answer.DASH if _rng.randf() < skill.dashes and not w.too_tired_to_dash() else Answer.STEP


## Two or more clingers: a dash tears them off.
func _shake_off(w: GameWorld) -> bool:
	var n := Clingers.count(w)
	if n == 0:
		return false
	if n >= 2 and w.player.dash_cooldown <= 0.0 and not w.too_tired_to_dash() and _dash_at < 0 and learning.knows(BotLearning.DASH) and _rng.randf() < skill.knows:
		_steer(_free_way(w, w.player.aim))
		_dash_at = _step + _steps(0.05)
		return true
	if w.weapon.ranged and style.melee and _later.is_empty() and learning.knows(BotLearning.SWAP):
		_controls.acts |= HeroControls.SWAP
	_tap_attack(w)
	return false


## A shot on its way: turn the shield to it, or step aside. The thumb for that, or zero.
func _shot_coming(w: GameWorld) -> Vector2:
	for b: Actors.Shot in w.shots:
		if b.harmless:
			continue
		# Not before it had time to be noticed.
		if b.age < skill.reaction:
			continue
		var to := Vector2(b.x - w.player.x, b.y - w.player.y)
		if to.length() > 90.0 or absf(rad_to_deg(b.dir.angle_to(-to))) > 25.0:
			continue
		# The same for the whole flight.
		var roll := fposmod(b.range_left + b.speed * b.age, 1.0) if w.has_shield() else 1.0
		if w.has_shield() and learning.knows(BotLearning.SHIELD) and not w.stamina.tired and roll < skill.notices:
			_drop_charge()
			return to.normalized() * TURN
		if skill.notices > 0.5:
			return _free_way(w, b.dir.rotated(PI * 0.5 * _side)) * REACH
	return Vector2.ZERO


## The way to something on the floor worth picking up, or zero.
func _pickup(w: GameWorld, calm: bool) -> Vector2:
	var hurt := w.player.hp < w.player.max_hp
	var low := w.player.hp * 2 <= w.player.max_hp
	var best := Vector2.ZERO
	var best_d := INF
	for k: Actors.Pickup in w.pickups:
		var wanted := (k.def.heal > 0 and hurt and (calm or low)) or (k.def.arrows > 0 and calm and _has_bow and w.arrows_left < w.quiver_size()) or (k.def.weapon != "" and w.weapon.unarmed)
		var to := Vector2(k.x - w.player.x, k.y - w.player.y)
		if not wanted or absf(to.x) > _view.x or absf(to.y) > _view.y or to.length() >= best_d:
			continue
		if not BotGuide.clear(w.map, Vector2(w.player.x, w.player.y), Vector2(k.x, k.y)):
			continue
		best = to.normalized()
		best_d = to.length()
	return best


## Spends the points of new levels, once nobody is near.
func _place_points(w: GameWorld) -> void:
	if _learn(w):
		return
	if style.points.is_empty() or w.stats.left(w.leveling.level, w.tuning()) <= 0 or not _looks.is_empty() and not _looks[-1].seen.is_empty():
		return
	_controls.acts |= HeroControls.POINT
	_controls.stat = HeroStats.IDS.find(style.points[_placed % style.points.size()])
	_placed += 1


## Learns the next skill of its list, once it has the points for it. True if it did.
func _learn(w: GameWorld) -> bool:
	if w.skills.book == null or not _looks.is_empty() and not _looks[-1].seen.is_empty():
		return false
	var next := next_skill(w, style)
	if next == "":
		return false
	_controls.acts |= HeroControls.LEARN
	_controls.stat = w.skills.book.ids().find(next)
	return true


## What a bot of [param style_of] learns next, or "" if it hasn't the points or is through.
static func next_skill(w: GameWorld, style_of: BotSkill.Style) -> String:
	var times: Dictionary = {}
	for id: String in style_of.learns:
		times[id] = int(times.get(id, 0)) + 1
		if w.skills.rank(id) >= int(times[id]):
			continue
		var d := w.skills.book.find(id)
		return id if d != null and w.skills.can_learn(d, w.leveling.level, w.tuning()) else ""
	return ""


# ------------------------------------------------------------------ fighting

func _fight(w: GameWorld, s: Seen, foes: Array[Seen], moved: Vector2) -> void:
	var e := s.enemy
	var at := s.at + moved
	if _lost_patience(w, e):
		return
	var here := Vector2(w.player.x, w.player.y)
	var far := at.length() - e.radius
	var armored := e.def.armor != null and not e.fusing() and _knows(w, e)
	_choose_weapon(w, far, armored)
	if not BotGuide.clear(w.map, here, here + at.normalized() * maxf(0.0, at.length() - e.radius - 6.0)):
		# Something in between: around it.
		if _step - _fight_path_at > _steps(0.7):
			_fight_path_at = _step
			_fight_path = BotGuide.search(w.map, BotGuide.cell_of(here), BotGuide.cell_of(here + at), 3000)
			if _fight_path.is_empty():
				_ignored[e.uid] = w.time + LEAVE_BE
		_let_go(w)
		_steer(BotGuide.path_way(w.map, here, _fight_path))
		return
	if w.weapon.ranged:
		_shoot(w, at, far)
		return
	var guess := _rng.randfn(0.0, skill.distance_error)
	var reach := w.tuning().attack_range * w.weapon.reach
	var touch := w.player.radius
	# Just inside the sword's reach, and out of touch.
	var stand := touch + (reach - touch) * 0.72
	if armored and Movement.in_arc(e.face, -at, e.def.armor.arc_degrees):
		# Around to its back.
		_let_go(w)
		var turn := signf(e.face.angle_to(-at))
		_side = turn if turn != 0.0 else _side
		var ring := (-at).normalized().rotated(_side * 0.9) * (e.radius + reach + 4.0)
		_steer(_free_way(w, (at + ring).normalized()))
		return
	if _charge_to > 0:
		_charging(w, at, far, reach)
		return
	var tough := e.hp + e.shell_hp >= 4 or foes.size() >= 3
	if tough and far > reach + 14.0 and far < 90.0 and not w.stamina.tired and w.stamina.value > 60.0 and w.charge_levels() > 0 and _step >= _tap_at and _rng.randf() < skill.charges * 0.4:
		_charge_to = _rng.randi_range(1, w.charge_levels())
		_charge_from = _step
		_controls.acts |= HeroControls.PRESS
		return
	if (e.def.immovable or e.def.mass >= 6.0) and _knows(w, e):
		# Too heavy to be knocked back: in, a blow, and out again; and out of its way for longer to
		# catch some breath.
		var winded := w.stamina.tired or w.stamina.value < 35.0
		if winded or _step < _tap_at - _steps(0.2):
			stand = reach + (30.0 if winded else 10.0)
	if far + guess <= reach:
		_tap_attack(w)
	if far + guess > stand + 3.0:
		_steer(at.normalized())
	elif far + guess < stand - 5.0:
		_steer(_free_way(w, -at.normalized()))
	else:
		# Holds its ground, facing it.
		_want = at.normalized() * TURN


## Does it know that this one has to be hit from behind? The same answer for the same enemy,
## until enough blows have bounced off.
func _knows(w: GameWorld, e: Actors.Enemy) -> bool:
	var p: Array = _patience.get(e.uid, [])
	return fposmod(e.uid * 0.618, 1.0) < skill.knows or (not p.is_empty() and float(p[0]) - w.time < GIVE_UP * 0.65)


## Holding ATK: walks up to it and lets go in reach.
func _charging(w: GameWorld, at: Vector2, far: float, reach: float) -> void:
	var level := w.charge_level()
	var held := float(_step - _charge_from) / _rate
	if not w.player.holding and held > 0.2:
		_charge_to = 0
		return
	if (level >= _charge_to and far <= reach * 1.2) or held > w.charge_step() * _charge_to + 1.5:
		_controls.acts |= HeroControls.RELEASE
		_charge_to = 0
		_tap_at = _step + _steps(skill.tap)
		return
	if level < _charge_to and far < reach + 10.0:
		_steer(_free_way(w, -at.normalized()))
	else:
		_steer(at.normalized())


## Keeps its distance and shoots: steers (or, with a steady hand, swipes) toward it to aim.
func _shoot(w: GameWorld, at: Vector2, far: float) -> void:
	var range_px := w.shot_range()
	if far < 45.0:
		_steer(_free_way(w, -at.normalized().rotated(_side * 0.4)))
	elif far > range_px * 0.75:
		_steer(at.normalized())
	else:
		_want = at.normalized().rotated(_off) * TURN
	if _step < _tap_at or not _later.is_empty() or far > range_px * 0.95:
		return
	var draw := 0.09
	if far > 60.0 and _rng.randf() < skill.charges and not w.stamina.tired:
		draw = w.charge_step() + 0.08
	elif _slips(BotLearning.CHARGE):
		draw = w.charge_step() + 0.15
	var aim := at.normalized().rotated(deg_to_rad(_rng.randfn(0.0, skill.aim_error)))
	_controls.acts |= HeroControls.PRESS
	var loose := _step + _steps(draw)
	if _slips(BotLearning.SWIPE) or _rng.randf() < learning.used_to(BotLearning.SWIPE):
		_later.append([loose - _steps(0.04), HeroControls.SWIPE, aim])
	_later.append([loose, HeroControls.RELEASE, Vector2.ZERO])
	# Without knowing that shots find their target it takes its time to aim, and still misses more.
	var trusts := learning.used_to(BotLearning.AUTO_AIM)
	_tap_at = loose + _steps(skill.tap * _rng.randf_range(0.9, 1.4) * (1.5 - 0.5 * trusts))
	_off = deg_to_rad(_rng.randfn(0.0, skill.aim_error) * (2.0 - trusts))


## Does its thumb do by accident what it doesn't know yet?
func _slips(feature: String) -> bool:
	return not learning.knows(feature) and _rng.randf() < SLIP


func _choose_weapon(w: GameWorld, far: float, armored: bool) -> void:
	var bow := w.weapon.ranged
	var want := bow
	if not _has_bow or w.arrows_left <= 0 or (armored and style.melee):
		want = false
	elif not style.melee or style.id == "bow":
		want = true
	elif far > 75.0:
		want = true
	elif far < 40.0:
		want = false
	if want != bow and not learning.knows(BotLearning.SWAP) and style.melee:
		return
	if want != bow and _later.is_empty() and w.player.cooldown <= 0.0:
		_drop_charge()
		_controls.acts |= HeroControls.SWAP


func _tap_attack(w: GameWorld) -> void:
	if _step < _tap_at or not _later.is_empty() or w.weapon.ranged:
		return
	_controls.acts |= HeroControls.PRESS
	var hold := 0.07
	if _slips(BotLearning.CHARGE):
		hold = w.charge_step() + 0.15
	_later.append([_step + _steps(hold), HeroControls.RELEASE, Vector2.ZERO])
	_tap_at = _step + _steps(skill.tap * _rng.randf_range(0.85, 1.35))


## True once it has been at this enemy for long without hurting it.
func _lost_patience(w: GameWorld, e: Actors.Enemy) -> bool:
	var hp := float(e.hp + e.shell_hp) - e.chip
	var p: Array = _patience.get(e.uid, [])
	if p.is_empty() or float(p[1]) > hp or w.time - float(p[2]) > 3.0:
		p = [w.time + GIVE_UP, hp, w.time]
	p[2] = w.time
	_patience[e.uid] = p
	if w.time < float(p[0]) or e.def.boss:
		return false
	_ignored[e.uid] = w.time + LEAVE_BE
	_patience.erase(e.uid)
	return true


# ------------------------------------------------------------------ thumbs

func _steer(way: Vector2) -> void:
	_want = way * REACH


## [param way], or the nearest to it with room to go.
func _free_way(w: GameWorld, way: Vector2) -> Vector2:
	var here := Vector2(w.player.x, w.player.y)
	for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9, 2.6, -2.6]:
		var d := way.rotated(turn * _side)
		if BotGuide.clear(w.map, here, here + d * 26.0):
			return d
	return way


## Stops charging: lets go at once.
func _drop_charge() -> void:
	if _charge_to > 0:
		_controls.acts |= HeroControls.RELEASE
		_charge_to = 0


func _let_go(w: GameWorld) -> void:
	if w.player.holding and _later.is_empty():
		_controls.acts |= HeroControls.RELEASE
	_charge_to = 0


func _press_buttons(w: GameWorld) -> void:
	if _dash_at >= 0 and _step >= _dash_at:
		_dash_at = -1
		_controls.acts |= HeroControls.DOUBLE_TAP
	while not _later.is_empty() and _step >= int(_later[0][0]):
		var a: Array = _later.pop_front()
		_controls.acts |= int(a[1])
		if int(a[1]) == HeroControls.SWIPE:
			_controls.swipe(a[2])
			learning.saw(BotLearning.SWIPE, w.time, _rng)
