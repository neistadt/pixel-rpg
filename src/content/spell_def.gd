class_name SpellDef
extends RefCounted
## A spell defined as data (assets/content/spells.json): what it does is in [Magic].

const KINDS: Array[String] = ["bolt", "chain", "ring", "wind", "pull", "ward"]

var id: String = ""
var display_name: String = ""
var does: String = ""
## One of [constant KINDS].
var kind: String = ""
## One of [constant WeaponDef.ELEMENTS].
var element: String = "none"
var icon_path: String = ""
## Its slice of the wheel.
var color: Color = Color.GRAY
var damage: int = 1
var knockback: float = 1.0
## A bolt's speed (world px/s), and how far it or a chain reaches.
var speed: float = 0.0
var reach: float = 0.0
## How far a ring or a bolt's burst spreads.
var radius: float = 0.0
## How many more enemies a chain jumps to, and how far each time.
var jumps: int = 0
var jump_reach: float = 0.0
## Seconds until it can be cast again, or what it costs of [constant Magic.MOST_MANA] (TUNE picks).
var cooldown: float = 1.0
var mana: float = 0.0
## Only a scroll teaches it ([Scrolls]), to a hero of that level who knows these skills ([SkillDef]).
var from_scroll: bool = false
var level: int = 1
var skills: Array[String] = []


## Returns all spells, or an empty array if any entry is invalid (see PixelAssets.last_error).
static func parse_all(text: String) -> Array[SpellDef]:
	var d: Dictionary = PixelAssets.parse_json(text)
	var result: Array[SpellDef] = []
	var entries: Array = d.get("spells", [])
	for item: Dictionary in entries:
		var s := SpellDef.new()
		s.id = str(item.get("id", ""))
		s.display_name = str(item.get("name", s.id))
		s.does = str(item.get("does", ""))
		s.kind = str(item.get("kind", ""))
		s.element = str(item.get("element", "none"))
		s.icon_path = str(item.get("icon", ""))
		s.color = Color(str(item.get("color", "#566c86")))
		s.damage = int(item.get("damage", 1))
		s.knockback = float(item.get("knockback", 1.0))
		s.speed = float(item.get("speed", 0.0))
		s.reach = float(item.get("range", 0.0))
		s.radius = float(item.get("radius", 0.0))
		s.jumps = int(item.get("jumps", 0))
		s.jump_reach = float(item.get("jumpRange", 0.0))
		s.cooldown = float(item.get("cooldown", 1.0))
		s.mana = float(item.get("mana", 0.0))
		if item.has("scroll"):
			var scroll: Dictionary = item["scroll"]
			s.from_scroll = true
			s.level = int(scroll.get("level", 1))
			s.skills.assign(scroll.get("skills", []))
		if not s._is_valid():
			PixelAssets.last_error = "Spell '%s' is invalid" % s.id
			return []
		result.append(s)
	return result


func _is_valid() -> bool:
	if id == "" or kind not in KINDS or element not in WeaponDef.ELEMENTS or damage < 1 or cooldown < 0.0 or mana < 0.0 or mana > Magic.MOST_MANA:
		return false
	match kind:
		"bolt":
			return speed > 0.0 and reach > 0.0 and radius > 0.0
		"chain":
			return reach > 0.0 and jumps >= 0 and (jumps == 0 or jump_reach > 0.0)
		"pull":
			return radius > 0.0 and reach > 0.0
		"ring", "wind":
			return radius > 0.0
	return true
