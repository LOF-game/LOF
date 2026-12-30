extends Node
## QA/visual audit harness (dev-only, not part of the shipped game).
## Mounts every screen in exact-size SubViewports, captures real rendered PNGs,
## exercises every button/tab/ability and writes a layout diagnostics report.

const AbilitiesLib := preload("res://scripts/abilities.gd")
const MAIN_MENU := preload("res://scenes/main_menu.tscn")
const SETTINGS := preload("res://scenes/ui/settings_menu.tscn")
const CUSTOM := preload("res://scenes/ui/customization_menu.tscn")
const SHOP := preload("res://scenes/ui/shop_menu.tscn")
const RESULTS := preload("res://scenes/ui/results_screen.tscn")
const REWARDS := preload("res://scenes/ui/rewards_menu.tscn")
const LOBBY := preload("res://scenes/lobby.tscn")
const TUTORIAL := preload("res://scenes/tutorial.tscn")
const ARENA := preload("res://scenes/arena.tscn")
const QUALITY := preload("res://scenes/ui/quality_setup.tscn")
const LOADING := preload("res://scenes/ui/loading_screen.tscn")

var _stage: SubViewport
var _out := ""
var _audit_file: FileAccess
var _log_file: FileAccess
var _capture_count := 0


func _ready() -> void:
	_out = OS.get_environment("QA_OUT")
	if _out == "":
		_out = ProjectSettings.globalize_path("user://qa_out")
	DirAccess.make_dir_recursive_absolute(_out)
	_audit_file = FileAccess.open(_out.path_join("layout_audit.jsonl"), FileAccess.WRITE)
	_log_file = FileAccess.open(_out.path_join("qa_actions.log"), FileAccess.WRITE)
	await get_tree().process_frame
	await _setup_stage(Vector2i(1280, 720))
	SettingsManager.set_setting("language", "en", false)
	_log("=== START 1280x720 EN ===")
	await audit_main_menu("en_1280")
	await audit_settings("en_1280")
	await audit_customization("en_1280")
	await audit_misc_screens("en_1280")
	await audit_gameplay_abilities("en_1280")
	# Arabic + compact phone pass
	await _setup_stage(Vector2i(412, 915))
	SettingsManager.set_setting("language", "ar", false)
	_log("=== START 412x915 AR ===")
	await audit_main_menu("ar_412")
	await audit_settings("ar_412")
	await audit_customization("ar_412")
	# English tablet pass
	await _setup_stage(Vector2i(800, 600))
	SettingsManager.set_setting("language", "en", false)
	_log("=== START 800x600 EN ===")
	await audit_settings("en_800")
	await audit_customization("en_800")
	_audit_file.close()
	_log_file.close()
	print("QA_AUDIT_DONE captures=%d" % _capture_count)
	get_tree().quit(0)


func _setup_stage(size: Vector2i) -> void:
	if _stage != null:
		_stage.queue_free()
		await get_tree().process_frame
	_stage = SubViewport.new()
	_stage.size = size
	_stage.own_world_3d = true
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_stage)
	await _wait(0.15)


func _log(msg: String) -> void:
	var line := "[QA] %s" % msg
	print(line)
	if _log_file != null:
		_log_file.store_line(line)
		_log_file.flush()


func _mount(node: Node) -> Node:
	_stage.add_child(node)
	return node


func _clear_stage() -> void:
	for c in _stage.get_children():
		c.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true).timeout


func _capture(name: String, root: Node) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := _stage.get_texture().get_image()
	if img == null:
		_log("CAPTURE_FAIL %s (no image)" % name)
		return
	var err := img.save_png(_out.path_join(name + ".png"))
	_capture_count += 1
	_log("CAPTURE %s %dx%d err=%d" % [name, img.get_width(), img.get_height(), err])


## Dump structured layout metrics for every visible control.
func _audit(tag: String, root: Node) -> void:
	if root == null or not (root is Control):
		return
	var vw := float(_stage.size.x)
	var vh := float(_stage.size.y)
	var entries: Array = []
	_collect_controls(root, entries, false)
	var issues: Array = []
	var buttons: Array = []
	for e in entries:
		var c: Control = e["node"]
		if not c.is_visible_in_tree():
			continue
		var r: Rect2 = c.get_global_rect()
		var item := {
			"tag": tag,
			"name": c.name,
			"class": c.get_class(),
			"text": _text_of(c),
			"x": snappedf(r.position.x, 0.1),
			"y": snappedf(r.position.y, 0.1),
			"w": snappedf(r.size.x, 0.1),
			"h": snappedf(r.size.y, 0.1),
			"in_scroll": bool(e["in_scroll"]),
			"clip_text": bool(c.clip_text),
			"overrun": int(c.text_overrun_behavior),
		}
		if c is Button:
			var b := c as Button
			buttons.append(item)
			# Native text painted while a centred child Label shows the same text
			var native_font := b.get_theme_color("font_color")
			var native_outline := b.get_theme_color("font_outline_color")
			var outline_size := b.get_theme_constant("outline_size")
			if b.has_meta("cc_label") and not b.text.is_empty() and native_font.a > 0.01:
				issues.append({"type": "DOUBLE_TEXT_NATIVE", "name": str(c.name), "text": _text_of(c), "rect": _r(r)})
			if b.has_meta("cc_label") and not b.text.is_empty() and outline_size > 0 and native_outline.a > 0.01:
				issues.append({"type": "DOUBLE_TEXT_OUTLINE", "name": str(c.name), "text": _text_of(c), "outline": outline_size, "rect": _r(r)})
			if not b.text.is_empty() and not b.has_meta("cc_label") and b.icon != null and b.text_direction != Control.TEXT_DIRECTION_RTL and b.alignment == HORIZONTAL_ALIGNMENT_CENTER:
				pass
			# Text width estimate for overflow detection
			var f := b.get_theme_font("font")
			var fs := b.get_theme_font_size("font_size")
			if f != null and not b.text.is_empty():
				var tw := f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var icon_w := 0.0
				if b.icon != null:
					icon_w = float(mini(b.get_theme_constant("icon_max_width"), b.get_theme_constant("icon_max_height"))) + 10.0
				if tw + icon_w > r.size.x - 8.0:
					issues.append({"type": "BUTTON_TEXT_OVERFLOW", "name": str(c.name), "text": _text_of(c), "text_w": snappedf(tw, 1.0), "rect": _r(r)})
			# Offscreen button check (ignore scrollable interiors unless the scroll itself is offscreen)
			if not bool(e["in_scroll"]) and (r.position.x < -2.0 or r.position.y < -2.0 or r.end.x > vw + 2.0 or r.end.y > vh + 2.0):
				issues.append({"type": "OFFSCREEN_BUTTON", "name": str(c.name), "text": _text_of(c), "rect": _r(r), "viewport": [vw, vh]})
		elif c is Label:
			var l := c as Label
			var f := l.get_theme_font("font")
			var fs := l.get_theme_font_size("font_size")
			if f != null and not l.text.is_empty():
				var tw := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				if tw > r.size.x + 4.0 and l.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING and not bool(e["in_scroll"]):
					issues.append({"type": "LABEL_TEXT_SPILL", "name": str(c.name), "text": _text_of(c), "text_w": snappedf(tw, 1.0), "rect": _r(r)})
		_audit_file.store_line(JSON.stringify(item))
	# Sibling overlaps among visible buttons (outside scrollers)
	for e in entries:
		var parent: Control = e["parent"] as Control
		if parent == null or bool(e["in_scroll"]):
			continue
		var kids: Array = []
		for k in parent.get_children():
			if k is Button and (k as Button).is_visible_in_tree():
				kids.append(k as Button)
		if kids.size() < 2:
			continue
		for i in kids.size():
			for j in range(i + 1, kids.size()):
				var a: Rect2 = kids[i].get_global_rect()
				var b: Rect2 = kids[j].get_global_rect()
				var inter := a.intersection(b)
				if inter.get_area() > 0.0:
					var small := mini(a.get_area(), b.get_area())
					if small > 0.0 and inter.get_area() / small > 0.2:
						issues.append({"type": "BUTTON_OVERLAP", "a": _text_of(kids[i]), "b": _text_of(kids[j]), "a_rect": _r(a), "b_rect": _r(b)})
	_audit_file.flush()
	if issues.size() > 0:
		_log("AUDIT %s controls=%d buttons=%d issues=%d" % [tag, entries.size(), buttons.size(), issues.size()])
		for iss in issues:
			_log("  ISSUE %s" % JSON.stringify(iss))
	else:
		_log("AUDIT %s controls=%d buttons=%d issues=0" % [tag, entries.size(), buttons.size()])


func _r(r: Rect2) -> Array:
	return [snappedf(r.position.x, 1.0), snappedf(r.position.y, 1.0), snappedf(r.size.x, 1.0), snappedf(r.size.y, 1.0)]


func _text_of(c: Control) -> String:
	if c is Button:
		return (c as Button).text
	if c is Label:
		return (c as Label).text
	if c is LineEdit:
		return (c as LineEdit).text
	return ""


func _collect_controls(node: Node, out: Array, in_scroll: bool) -> void:
	if node is Control:
		var c := node as Control
		var nested_scroll := in_scroll or (c is ScrollContainer)
		out.append({"node": c, "parent": node.get_parent(), "in_scroll": nested_scroll})
	for child in node.get_children():
		_collect_controls(child, out, in_scroll or (node is Control and (node as Control).clip_contents and (node is ScrollContainer)))


func _find_buttons(root: Node, text_filter: String = "") -> Array:
	var out: Array = []
	_walk_buttons(root, out, text_filter)
	return out


func _walk_buttons(node: Node, out: Array, text_filter: String) -> void:
	if node is Button:
		var b := node as Button
		if b.is_visible_in_tree() and (text_filter == "" or text_filter.to_lower() in b.text.to_lower() or text_filter.to_lower() in str(b.name).to_lower()):
			out.append(b)
	for child in node.get_children():
		_walk_buttons(child, out, text_filter)


func _press_all(root: Node, tag: String, max_count := 40) -> void:
	var btns := _find_buttons(root)
	var n := mini(btns.size(), max_count)
	_log("PRESS_ALL %s buttons=%d pressing=%d" % [tag, btns.size(), n])
	for i in n:
		var b: Button = btns[i]
		if not is_instance_valid(b):
			continue
		var label_text := b.text if not b.text.is_empty() else str(b.name)
		if b.disabled:
			_log("  SKIP disabled %s" % label_text)
			continue
		_log("  CLICK %s (%s)" % [label_text, str(b.name)])
		b.pressed.emit()
		await _wait(0.08)


# ---------------- Main menu ----------------
func audit_main_menu(prefix: String) -> void:
	await _clear_stage()
	var menu := _mount(MAIN_MENU.instantiate())
	await _wait(1.5)
	await _capture("%s_01_main_menu" % prefix, menu)
	_audit("%s_main_menu" % prefix, menu)
	# Exercise every main-menu overlay without leaving the screen
	var keys := ["how_to_play", "rewards", "credits", "play"]
	var by_key: Dictionary = menu.get("_menu_buttons_by_key")
	for k in keys:
		if not by_key.has(k):
			continue
		var btn: Button = by_key[k]
		_log("MENU_CLICK %s" % k)
		btn.pressed.emit()
		await _wait(0.55)
		await _capture("%s_menu_%s" % [prefix, k.replace(" ", "_")], menu)
		_audit("%s_menu_%s" % [prefix, k.replace(" ", "_")], menu)
		if menu.has_method("_close_overlay"):
			menu.call("_close_overlay")
		await _wait(0.2)


# ---------------- Settings ----------------
func audit_settings(prefix: String) -> void:
	await _clear_stage()
	var s := _mount(SETTINGS.instantiate())
	await _wait(0.9)
	await _capture("%s_02_settings_graphics" % prefix, s)
	_audit("%s_settings_graphics" % prefix, s)
	var cats := ["graphics", "audio", "voice", "controls", "gameplay", "accessibility"]
	for i in cats.size():
		if s.has_method("_jump_to_section"):
			s.call("_jump_to_section", i)
			await _wait(0.45)
			await _capture("%s_settings_%s" % [prefix, cats[i]], s)
			_audit("%s_settings_%s" % [prefix, cats[i]], s)
			# Exercise every visible button on this page (presets, toggles, mic, map picker...)
			var btns := _find_buttons(s)
			for b in btns:
				if not is_instance_valid(b) or b.disabled:
					continue
				var nm := str(b.name)
				if nm.begins_with("SettingsBack") or b.text == "English" or b.text == "العربية":
					continue
				_log("  SETTINGS_CLICK[%s] %s (%s)" % [cats[i], b.text, nm])
				b.pressed.emit()
				await _wait(0.1)
				# Close any confirmation / picker overlay so the page stays usable
				if s.get("_confirm") is Control:
					if s.has_method("_cancel_reset"):
						s.call("_cancel_reset")
				if s.get("_mic_overlay") is Control:
					(s.get("_mic_overlay") as Control).queue_free()
					s.set("_mic_overlay", null)
				if s.get("_map_picker") is Control:
					(s.get("_map_picker") as Control).queue_free()
					s.set("_map_picker", null)
			await _capture("%s_settings_%s_after" % [prefix, cats[i]], s)
	# Reset confirmation dialog
	if s.has_method("_ask_reset"):
		s.call("_ask_reset")
		await _wait(0.3)
		await _capture("%s_settings_reset_confirm" % prefix, s)
		_audit("%s_settings_reset_confirm" % prefix, s)
		if s.has_method("_cancel_reset"):
			s.call("_cancel_reset")


# ---------------- Customization & Abilities ----------------
func audit_customization(prefix: String) -> void:
	await _clear_stage()
	var c := _mount(CUSTOM.instantiate())
	await _wait(1.2)
	await _capture("%s_03_custom_profile" % prefix, c)
	_audit("%s_custom_profile" % prefix, c)
	var tabs := ["profile", "colors", "accessories", "abilities", "progress"]
	var show_tab: Callable = c.get("_custom_show_tab")
	for i in tabs.size():
		show_tab.call(i)
		await _wait(0.45)
		await _capture("%s_custom_%s" % [prefix, tabs[i]], c)
		_audit("%s_custom_%s" % [prefix, tabs[i]], c)

	# Focus on abilities (superpowers): exercise unlock/equip/unequip for each card
	show_tab.call(3)
	await _wait(0.4)
	_log("ABILITIES_INIT owned=%s equipped=%s slots=%s" % [str(SaveManager.owned_abilities), str(SaveManager.equipped_actions), str(SaveManager.action_slot_map())])
	var grid := _find_node_by_name(c, "CustomizePage4")
	_dump_buttons(grid, "abilities_initial")
	# Unlock all 5 abilities by clicking their action buttons repeatedly
	for step in 6:
		var action_buttons := _ability_action_buttons(grid)
		if action_buttons.is_empty():
			break
		var clicked := false
		for entry in action_buttons:
			var b: Button = entry["button"]
			if b.text == "Unlock" or b.text == "إلغاء القفل" or b.text.to_lower().contains("unlock"):
				_log("ABILITY_UNLOCK_CLICK %s" % str(entry["card_name"]))
				b.pressed.emit()
				clicked = true
				await _wait(0.25)
				break
		if not clicked:
			break
	await _wait(0.3)
	await _capture("%s_abilities_all_unlocked" % prefix, c)
	_audit("%s_abilities_all_unlocked" % prefix, c)
	_log("ABILITIES_AFTER_UNLOCK owned=%s equipped=%s slots=%s" % [str(SaveManager.owned_abilities), str(SaveManager.equipped_actions), str(SaveManager.action_slot_map())])
	_dump_buttons(grid, "abilities_after_unlock")

	# Unequip everything (one base action) then equip abilities one by one to test MAX_EQUIPPED=4
	var unequip := _find_button_by_text_exact(grid, "Unequip")
	if unequip != null:
		_log("ABILITY_UNEQUIP_CLICK %s" % unequip.get_parent().get_parent().name)
		unequip.pressed.emit()
		await _wait(0.3)
		await _capture("%s_abilities_after_one_unequip" % prefix, c)
		_log("ABILITIES_AFTER_UNEQUIP equipped=%s buttons=%s" % [str(SaveManager.equipped_actions), str(_button_texts(grid))])
	# Click "Equip" for each available ability up to 5 times
	for step in 5:
		var eq := _find_button_by_text_exact(grid, "Equip")
		if eq == null:
			eq = _find_button_by_text_exact(grid, "تجهيز")
		if eq == null:
			break
		_log("ABILITY_EQUIP_CLICK step=%d equipped=%s" % [step, str(SaveManager.equipped_actions)])
		eq.pressed.emit()
		await _wait(0.25)
	await _wait(0.3)
	await _capture("%s_abilities_equipped_max" % prefix, c)
	_audit("%s_abilities_equipped_max" % prefix, c)
	_log("ABILITIES_FINAL equipped=%s slots=%s buttons=%s" % [str(SaveManager.equipped_actions), str(SaveManager.action_slot_map()), str(_button_texts(grid))])


func _find_node_by_name(root: Node, target: String) -> Node:
	if root.name == target:
		return root
	for ch in root.get_children():
		var found := _find_node_by_name(ch, target)
		if found != null:
			return found
	return null


func _button_texts(root: Node) -> Array:
	var out: Array = []
	for e in _ability_action_buttons(root):
		out.append("%s:%s" % [str(e["card_name"]), e["button"].text])
	return out


func _dump_buttons(root: Node, label: String) -> void:
	if root == null:
		return
	_log("ABILITY_BUTTONS %s %s" % [label, str(_button_texts(root))])


func _ability_action_buttons(root: Node) -> Array:
	var out: Array = []
	if root == null:
		return out
	# GridContainer is inside CustomizePage4
	_walk_ability_cards(root, out)
	return out


func _walk_ability_cards(node: Node, out: Array) -> void:
	if node is GridContainer:
		for card in node.get_children():
			var b := _first_button(card)
			if b != null:
				out.append({"card_name": str(card.name), "button": b})
		return
	for ch in node.get_children():
		_walk_ability_cards(ch, out)


func _first_button(node: Node) -> Button:
	if node is Button:
		return node as Button
	for ch in node.get_children():
		var b := _first_button(ch)
		if b != null:
			return b
	return null


func _find_button_by_text_exact(root: Node, text: String) -> Button:
	for e in _ability_action_buttons(root):
		if e["button"].text == text:
			return e["button"]
	return null


# ---------------- Misc screens ----------------
func audit_misc_screens(prefix: String) -> void:
	var cases := [
		["shop", SHOP], ["results", RESULTS], ["rewards", MAIN_MENU],
		["lobby", LOBBY], ["tutorial", TUTORIAL], ["quality", QUALITY], ["loading", LOADING],
	]
	for case in cases:
		await _clear_stage()
		var nm := str(case[0])
		var packed: PackedScene = case[1]
		var node := _mount(packed.instantiate())
		await _wait(0.9)
		if nm == "results":
			node.call("show_results", _sample_results(), "SURVIVORS WIN!", false)
			await _wait(0.4)
		elif nm == "rewards":
			node.call("_open_rewards")
			await _wait(0.5)
			node = node.get("_overlay")
		await _capture("%s_04_%s" % [prefix, nm], node)
		_audit("%s_%s" % [prefix, nm], node)
		if nm == "results":
			if node.has_method("_open_rewards"):
				node.call("_open_rewards")
				await _wait(0.4)
				await _capture("%s_04_results_rewards" % prefix, node)
				_audit("%s_results_rewards" % prefix, node)


func _sample_results(teams := false) -> Array:
	var names := ["Player32", "Bot 1", "Bot 3", "Bot 5", "Bot 2", "Bot 4", "A Really Long Name", "Bot 6"]
	var out: Array = []
	for i in names.size():
		var team := i % 2
		out.append({
			"id": 1 + i, "name": names[i], "color": i,
			"rank": (1 if (not teams or team == 0) else 2),
			"points": (3 if not teams else (3 if team == 0 else 0)),
			"falls": 0, "total": 12 * i, "bot": i > 0,
			"stats": {"attacks": 6, "hits": 3, "kos": i}, "team": team,
			"tag": ("BLUE" if team == 0 else "RED") if teams else "",
		})
	return out


# ---------------- Gameplay + abilities in-match ----------------
func audit_gameplay_abilities(prefix: String) -> void:
	await _clear_stage()
	GameManager.practice_mode = false
	var cfg := GameManager.default_cfg()
	cfg["bots"] = 3
	cfg["mode"] = 0
	cfg["map"] = 0
	cfg["round_time"] = 90
	cfg["bot_teams"] = GameManager.make_bot_teams(cfg)
	GameManager.solo_cfg = cfg
	var arena := _mount(ARENA.instantiate())
	await _wait(3.5)
	await _capture("%s_05_arena_hud" % prefix, arena)
	_audit("%s_arena_hud" % prefix, arena)
	var hud := arena.get("hud")
	if hud != null:
		var tc := hud.get("touch_controls")
		if tc != null:
			_log("TOUCH_SLOTS %s" % str(tc.get("_slot_actions")))
			# Trigger every equipped action through the real touch path
			for slot in AbilitiesLib.SLOT_NAMES:
				var action_id := str(tc.get("_slot_actions").get(slot, ""))
				if action_id == "":
					continue
				var center: Vector2 = tc.call("_control_center", slot)
				_log("TOUCH_TRIGGER slot=%s action=%s center=%s" % [slot, action_id, str(center)])
				tc.call("_touch_began", 40 + slot.length(), center)
				await _wait(0.45)
				await _capture("%s_05_ability_%s" % [prefix, action_id], arena)
				tc.call("_touch_ended", 40 + slot.length())
				await _wait(0.2)
			_audit("%s_arena_after_abilities" % prefix, arena)
		if hud.has_method("_toggle_pause"):
			hud.call("_toggle_pause", true)
			await _wait(0.4)
			await _capture("%s_05_pause_menu" % prefix, arena)
			_audit("%s_pause_menu" % prefix, arena)
			if hud.has_method("_toggle_audio_menu"):
				hud.call("_toggle_audio_menu")
				await _wait(0.3)
				await _capture("%s_05_pause_audio" % prefix, arena)
				_audit("%s_pause_audio" % prefix, arena)
