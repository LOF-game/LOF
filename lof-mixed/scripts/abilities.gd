extends RefCounted
## Equippable touch actions and special abilities.
## Pure catalog data (no nodes): the Abilities tab, SaveManager and the
## touch HUD all read the same ids, keys, icons and tuning from here.

const GameConstants := preload("res://scripts/game_constants.gd")

const MAX_EQUIPPED := 4
const TEST_FREE := true
## Physical touch-control slots. The four circular positions never move; the
## player swaps which action owns each position.
const SLOT_NAMES: Array[String] = ["jump", "punch", "grab", "dash"]

const BASE_ACTIONS := [
	{"id": "jump", "key": "jump", "icon": "jump", "slot": "jump", "color": Color(0.12, 0.88, 0.92), "price": 0},
	{"id": "punch", "key": "punch", "icon": "punch", "slot": "punch", "color": Color(1.0, 0.27, 0.56), "price": 0},
	{"id": "grab", "key": "grab", "icon": "grab", "slot": "grab", "color": Color(1.0, 0.76, 0.18), "price": 0},
	{"id": "dash", "key": "dash", "icon": "dash", "slot": "dash", "color": Color(1.0, 0.68, 0.12), "price": 0},
]

## Shop order and metadata. Prices are intentionally 0 while TEST_FREE is on;
## paid unlocks remain wired through SaveManager.buy_ability for launch.
const ITEMS := [
	{
		"id": "ground_hit",
		"key": "ability_ground_hit",
		"desc_key": "ability_ground_hit_desc",
		"icon": "target",
		"color": Color(1.0, 0.34, 0.18),
		"price": 0,
		"cooldown": GameConstants.GROUND_HIT_COOLDOWN,
		"hold": false,
	},
	{
		"id": "fly",
		"key": "ability_fly",
		"desc_key": "ability_fly_desc",
		"icon": "cloud",
		"color": Color(0.35, 0.85, 1.0),
		"price": 0,
		"cooldown": GameConstants.FLY_COOLDOWN,
		"hold": true,
	},
	{
		"id": "barrier",
		"key": "ability_barrier",
		"desc_key": "ability_barrier_desc",
		"icon": "shield",
		"color": Color(0.42, 0.92, 0.72),
		"price": 0,
		"cooldown": GameConstants.BARRIER_COOLDOWN,
		"hold": false,
	},
	{
		"id": "vortex",
		"key": "ability_vortex",
		"desc_key": "ability_vortex_desc",
		"icon": "refresh",
		"color": Color(0.75, 0.45, 1.0),
		"price": 0,
		"cooldown": GameConstants.VORTEX_COOLDOWN,
		"hold": false,
	},
	{
		"id": "surge",
		"key": "ability_surge",
		"desc_key": "ability_surge_desc",
		"icon": "zap",
		"color": Color(1.0, 0.86, 0.25),
		"price": 0,
		"cooldown": GameConstants.SURGE_COOLDOWN,
		"hold": false,
	},
]


static func ids() -> Array:
	var out: Array = []
	for it in ITEMS:
		out.append(str(it["id"]))
	return out


static func base_ids() -> Array:
	var out: Array = []
	for it in BASE_ACTIONS:
		out.append(str(it["id"]))
	return out


static func action_ids() -> Array:
	var out: Array = base_ids()
	for id in ids():
		if not out.has(id):
			out.append(id)
	return out


static func default_equipped() -> Array:
	return base_ids()


static func is_base(id: String) -> bool:
	return base_ids().has(id)


static func is_ability(id: String) -> bool:
	return ids().has(id)


static func is_valid_action(id: String) -> bool:
	return is_base(id) or is_ability(id)


static func is_valid(id: String) -> bool:
	return is_ability(id)


static func _item(id: String) -> Dictionary:
	for it in ITEMS:
		if str(it["id"]) == id:
			return it
	return {}


static func _base_item(id: String) -> Dictionary:
	for it in BASE_ACTIONS:
		if str(it["id"]) == id:
			return it
	return {}


static func price_of(id: String) -> int:
	if is_base(id):
		return 0
	if TEST_FREE:
		return 0
	var it := _item(id)
	return int(it.get("price", 0)) if not it.is_empty() else 0


static func key_of(id: String) -> String:
	if is_base(id):
		return str(_base_item(id).get("key", id))
	var it := _item(id)
	return str(it.get("key", "ability_unknown")) if not it.is_empty() else "ability_unknown"


static func desc_key_of(id: String) -> String:
	var it := _item(id)
	return str(it.get("desc_key", "")) if not it.is_empty() else ""


static func icon_of(id: String) -> String:
	if is_base(id):
		return str(_base_item(id).get("icon", id))
	var it := _item(id)
	return str(it.get("icon", "star")) if not it.is_empty() else "star"


static func color_of(id: String) -> Color:
	if is_base(id):
		return _base_item(id).get("color", Color(1, 1, 1)) as Color
	var it := _item(id)
	if it.is_empty():
		return Color(1, 1, 1)
	return it.get("color", Color(1, 1, 1)) as Color


static func cooldown_of(id: String) -> float:
	var it := _item(id)
	return float(it.get("cooldown", 1.0)) if not it.is_empty() else 0.0


static func hold_of(id: String) -> bool:
	var it := _item(id)
	return bool(it.get("hold", false)) if not it.is_empty() else false


## Base actions prefer their original physical slot; abilities take the lowest
## free slot in list order so unaffected buttons never move on a swap.
static func resolve_slots(actions: Array) -> Dictionary:
	var slots := {}
	var used := {}
	for id_value in actions:
		var id := str(id_value)
		if not is_valid_action(id) or slots.has(id):
			continue
		var preferred := ""
		if is_base(id):
			preferred = str(_base_item(id).get("slot", ""))
		if preferred != "" and SLOT_NAMES.has(preferred) and not used.has(preferred):
			slots[id] = preferred
			used[preferred] = true
	for id_value in actions:
		var id := str(id_value)
		if not is_valid_action(id) or slots.has(id):
			continue
		for slot in SLOT_NAMES:
			if not used.has(slot):
				slots[id] = slot
				used[slot] = true
				break
	return slots
