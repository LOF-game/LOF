extends Node
## QA/visual audit harness (dev-only, not part of the shipped game).
## Mounts every screen in an exact-size SubViewport, captures real rendered PNGs,
## exercises buttons/tabs/abilities and writes layout diagnostics (JSONL + log).
## A watchdog timer always quits the process so a CI run can never hang forever.

const AbilitiesLib := preload("res://scripts/abilities.gd")
const MAIN_MENU := preload("res://scenes/main_menu.tscn")
const SETTINGS := preload("res://scenes/ui/settings_menu.tscn")
const CUSTOM := preload("res://scenes/ui/customization_menu.tscn")
const SHOP := preload("res://scenes/ui/shop_menu.tscn")
const RESULTS := preload("res://scenes/ui/results_screen.tscn")
const LOBBY := preload("res://scenes/lobby.tscn")
const TUTORIAL := preload("res://scenes/tutorial.tscn")
const ARENA := preload("res://scenes/arena.tscn")
const QUALITY := preload("res://scenes/ui/quality_setup.tscn")
const LOADING := preload("res://scenes/ui/loading_screen.tscn")

const SECTION_KEYS := ["graphics", "audio", "voice", "controls", "gameplay", "accessibility"]
const CUSTOM_TABS := ["profile", "colors", "accessories", "abilities", "progress"]
const ABILITIES_TAB := 3

var _stage: SubViewport
var _out := ""
var _audit_file: FileAccess
var _log_file: FileAccess
var _watchdog: Timer
var _capture_count := 0
var _skip: Array = []
var _t0 := 0


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	_out = OS.get_environment("QA_OUT")
	if _out == "":
		_out = ProjectSettings.globalize_path("user://qa_out")
	DirAccess.make_dir_recursive_absolute(_out)
	_audit_file = FileAccess.open(_out.path_join("layout_audit.jsonl"), FileAccess.WRITE)
	_log_file = FileAccess.open(_out.path_join("qa_actions.log"), FileAccess.WRITE)
	var skip_env := OS.get_environment("QA_SKIP")
	if skip_env != "":
		_skip = skip_env.split(",", false)
	# Hard safety net: quit even if an await chain breaks.
	_watchdog = Timer.new()
	_watchdog.one_shot = true
	_watchdog.wait_time = 400.0
	_watchdog.timeout.connect(_on_watchdog)
	add_child(_watchdog)
	_watchdog.start()
	print("[QA] harness start out=%s skip=%s" % [_out, str(_skip)])
	await get_tree().process_frame
	await _setup_stage(Vector2i(1280, 720))
	SettingsManager.set_setting("language", "en", false)
	_log("=== PASS 1280x720 EN ===")
	if not _skipped("main"):
		await audit_main_menu("en_1280")
	if not _skipped("settings"):
		await audit_settings("en_1280")
	if not _skipped("custom"):
		await audit_customization("en_1280")
	if not _skipped("misc"):
		await audit_misc_screens("en_1280")
	if not _skipped("game"):
		await audit_gameplay_abilities("en_1280")
	if not _skipped("ar"):
		await _setup_stage(Vector2i(412, 915))
		SettingsManager.set_setting("language", "ar", false)
		_log("=== PASS 412x915 AR ===")
		await audit_main_menu("ar_412")
		await audit_settings("ar_412")
		await audit_customization("ar_412")
	if not _skipped("tablet"):
		await _setup_stage(Vector2i(800, 600))
		SettingsManager.set_setting("language", "en", false)
		_log("=== PASS 800x600 EN ===")
		await audit_settings("en_800")
		await audit_customization("en_800")
	_finalize(0)


func _skipped(section: String) -> bool:
	return _skip.has(section)


func _on_watchdog() -> void:
	print("[QA] WATCHDOG_FIRED forcing quit")
	_finalize(2)


func _finalize(code: int) -> void:
	print("[QA] finalize code=%d captures=%d elapsed_ms=%d" % [code, _capture_count, Time.get_ticks_msec() - _t0])
	if _audit_file != null:
		_audit_file.close()
	if _log_file != null:
		_log_file.close()
	get_tree().quit(code)


func _setup_stage(size: Vector2i) -> void:
	if _stage != null:
		_stage.queue_free()
		await get_tree().process_frame
	_stage = SubViewport.new()
	_stage.size = size
	_stage.own_world_3d = true
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_stage)
	await _wait(0.2)


func _log(msg: String) -> void:
	var line := "[QA %dms] %s" % [Time.get_ticks_msec() - _t0, msg]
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


func _capture(shot_name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := _stage.get_texture().get_image()
	if img == null:
		_log("CAPTURE_FAIL %s (no image)" % shot_name)
		return
	var err := img.save_png(_out.path_join(shot_name + ".png"))
	_capture_count += 1
	_log("CAPTURE %s %dx%d err=%d" % [shot_name, img.get_width(), img.get_height(), err])


# ------------------------- layout audit -------------------------
func _audit(tag: String, root: Node) -> void:
	if root == null:
		_log("AUDIT_SKIP %s (null root)" % tag)
		return
	var vw := float(_stage.size.x)
	var vh := float(_stage.size.y)
	var entries: Array = []
	_collect_controls(root, entries, false)
	var issues: Array = []
	var button_count := 0
	for e in entries:
		var c: Control = e["node"]
		if not c.is_visible_in_tree():
			continue
		var r: Rect2 = c.get_global_rect()
		var in_scroll: bool = e["in_scroll"]
		var clip_v: Variant = c.get("clip_text")
		var overrun_v: Variant = c.get("text_overrun_behavior")
		var item := {
			"tag": tag,
			"name": str(c.name),
			"class": c.get_class(),
			"text": _text_of(c),
			"x": snappedf(r.position.x, 0.1),
			"y": snappedf(r.position.y, 0.1),
			"w": snappedf(r.size.x, 0.1),
			"h": snappedf(r.size.y, 0.1),
			"in_scroll": in_scroll,
			"clip_text": clip_v == true,
			"overrun": int(overrun_v) if overrun_v != null else 0,
		}
		if _audit_file != null:
			_audit_file.store_line(JSON.stringify(item))
		if c is Button:
			var b := c as Button
			button_count += 1
			# Doubled text: native Button paint still visible under CenteredLabel.
			var native_font := b.get_theme_color("font_color")
			var native_outline := b.get_theme_color("font_outline_color")
			var outline_size := b.get_theme_constant("outline_size")
			if b.has_meta("cc_label") and not b.text.is_empty() and native_font.a > 0.01:
				issues.append({"type": "DOUBLE_TEXT_NATIVE", "name": str(c.name), "text": _text_of(c), "rect": _r(r)})
			if b.has_meta("cc_label") and not b.text.is_empty() and outline_size > 0 and native_outline.a > 0.01:
				issues.append({"type": "DOUBLE_TEXT_OUTLINE", "name": str(c.name), "text": _text_of(c), "outline": outline_size, "rect": _r(r)})
			var f := b.get_theme_font("font")
			var fs := b.get_theme_font_size("font_size")
			if f != null and not b.text.is_empty():
				var tw := f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var icon_w := 0.0
				if b.icon != null:
					icon_w = float(mini(b.get_theme_constant("icon_max_width"), b.get_theme_constant("icon_max_height"))) + 10.0
				# Ellipsis is an intentional fallback, not proof that the native
				# invisible text is overflowing. The separate collapsed-label check
				# below still catches a CenteredLabel that lost all its width.
				var intentionally_clipped := b.clip_text and b.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING
				if not intentionally_clipped and tw + icon_w > r.size.x - 8.0:
					issues.append({"type": "BUTTON_TEXT_OVERFLOW", "name": str(c.name), "text": _text_of(c), "text_w": snappedf(tw, 1.0), "rect": _r(r)})
			if not in_scroll and (r.position.x < -2.0 or r.position.y < -2.0 or r.end.x > vw + 2.0 or r.end.y > vh + 2.0):
				issues.append({"type": "OFFSCREEN_BUTTON", "name": str(c.name), "text": _text_of(c), "rect": _r(r), "viewport": [vw, vh]})
		elif c is Label:
			var l := c as Label
			# A visible text label with a 1 px rect is a layout failure even when
			# its Button also has ellipsis enabled. This regression previously
			# made every centered button label disappear.
			if l.size.x <= 1.0 and not l.text.is_empty():
				issues.append({"type": "LABEL_COLLAPSED", "name": str(c.name), "text": _text_of(c), "rect": _r(r)})
			var lf := l.get_theme_font("font")
			var lfs := l.get_theme_font_size("font_size")
			if lf != null and not l.text.is_empty():
				var ltw := lf.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x
				# Autowrap deliberately uses multiple lines; measuring the whole
				# string as one line produces false positives for ResetExplanation
				# and PlayTitle even when the rendered label fits its rect.
				if l.autowrap_mode == TextServer.AUTOWRAP_OFF and ltw > r.size.x + 4.0 and l.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING and not in_scroll:
					issues.append({"type": "LABEL_TEXT_SPILL", "name": str(c.name), "text": _text_of(c), "text_w": snappedf(ltw, 1.0), "rect": _r(r)})
	if _audit_file != null:
		_audit_file.flush()
	# Overlapping sibling buttons (outside scroll containers).
	for e in entries:
		var parent := e["parent"] as Control
		if parent == null or e["in_scroll"] == true:
			continue
		var kids: Array = []
		for k in parent.get_children():
			if k is Button and (k as Button).is_visible_in_tree():
				kids.append(k as Button)
		for i in kids.size():
			for j in range(i + 1, kids.size()):
				var a: Rect2 = kids[i].get_global_rect()
				var b: Rect2 = kids[j].get_global_rect()
				var inter := a.intersection(b)
				if inter.get_area() <= 0.0:
					continue
				var small := minf(a.get_area(), b.get_area())
				if small > 0.0 and inter.get_area() / small > 0.2:
					issues.append({"type": "BUTTON_OVERLAP", "a": _text_of(kids[i]), "b": _text_of(kids[j]), "a_rect": _r(a), "b_rect": _r(b)})
	if issues.is_empty():
		_log("AUDIT %s controls=%d buttons=%d issues=0" % [tag, entries.size(), button_count])
	else:
		_log("AUDIT %s controls=%d buttons=%d issues=%d" % [tag, entries.size(), button_count, issues.size()])
		for iss in issues:
			_log("  ISSUE %s" % JSON.stringify(iss))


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
	var nested := in_scroll
	if node is Control:
		var c := node as Control
		nested = in_scroll or (c is ScrollContainer)
		out.append({"node": c, "parent": node.get_parent(), "in_scroll": nested})
	for child in node.get_children():
		_collect_controls(child, out, nested)


func _find_buttons(root: Node) -> Array:
	var out: Array = []
	_walk_buttons(root, out)
	return out


func _walk_buttons(node: Node, out: Array) -> void:
	if node is Button:
		var b := node as Button
		if b.is_visible_in_tree():
			out.append(b)
	for child in node.get_children():
		_walk_buttons(child, out)


func _scroll_containers(root: Node, to_end: bool) -> void:
	if root == null:
		return
	if root is ScrollContainer and (root as Control).is_visible_in_tree():
		var sc := root as ScrollContainer
		var bar := sc.get_v_scroll_bar()
		sc.scroll_vertical = int(bar.max_value) if to_end else 0
	for ch in root.get_children():
		_scroll_containers(ch, to_end)


func _find_node_by_name(root: Node, target: String) -> Node:
	if root == null:
		return null
	if root.name == target:
		return root
	for ch in root.get_children():
		var found := _find_node_by_name(ch, target)
		if found != null:
			return found
	return null


# ------------------------- main menu -------------------------
func audit_main_menu(prefix: String) -> void:
	await _clear_stage()
	var menu := _mount(MAIN_MENU.instantiate())
	await _wait(1.5)
	await _capture("%s_01_main_menu" % prefix)
	_audit("%s_main_menu" % prefix, menu)
	var by_key: Dictionary = menu.get("_menu_buttons_by_key")
	for k in ["how_to_play", "rewards", "credits", "play"]:
		if not by_key.has(k):
			_log("MENU_MISSING_KEY %s" % k)
			continue
		var btn: Button = by_key[k]
		_log("MENU_CLICK %s" % k)
		btn.pressed.emit()
		await _wait(0.55)
		await _capture("%s_menu_%s" % [prefix, k])
		_audit("%s_menu_%s" % [prefix, k], menu)
		if menu.has_method("_close_overlay"):
			menu.call("_close_overlay")
		await _wait(0.2)
	_log("MAIN_MENU_DONE %s" % prefix)


# ------------------------- settings -------------------------
func audit_settings(prefix: String) -> void:
	await _clear_stage()
	var s := _mount(SETTINGS.instantiate())
	await _wait(1.0)
	await _capture("%s_02_settings_%s" % [prefix, SECTION_KEYS[0]])
	_audit("%s_settings_%s" % [prefix, SECTION_KEYS[0]], s)
	for i in SECTION_KEYS.size():
		var key: String = SECTION_KEYS[i]
		# Press the real navigation tab button for this category.
		var nav := _nav_button_for(s, i)
		if nav != null:
			_log("SETTINGS_NAV_CLICK %s %s" % [key, nav.text])
			nav.pressed.emit()
		elif s.has_method("_jump_to_section"):
			s.call("_jump_to_section", i)
		await _wait(0.45)
		await _capture("%s_02_settings_%s" % [prefix, key])
		_audit("%s_settings_%s" % [prefix, key], s)
		# Exercise every other visible button on this page (toggles, presets,
		# steppers, mic test, map picker...). Nav/language/back are excluded.
		for b in _find_buttons(s):
			if not is_instance_valid(b) or b.disabled:
				continue
			if b.has_meta("section_icon"):
				continue
			if b.text == "English" or b.text == "العربية":
				continue
			if str(b.name) == "SettingsBack":
				continue
			_log("  SETTINGS_CLICK[%s] text=%s name=%s" % [key, b.text, str(b.name)])
			b.pressed.emit()
			await _wait(0.12)
			if s.get("_confirm") is Control and s.has_method("_cancel_reset"):
				s.call("_cancel_reset")
			if s.get("_mic_overlay") is Control:
				(s.get("_mic_overlay") as Control).queue_free()
				s.set("_mic_overlay", null)
			if s.get("_map_picker") is Control:
				(s.get("_map_picker") as Control).queue_free()
				s.set("_map_picker", null)
		await _capture("%s_02_settings_%s_after" % [prefix, key])
		# Scroll to the bottom to prove off-screen content is still reachable.
		_scroll_containers(s, true)
		await _wait(0.25)
		await _capture("%s_02_settings_%s_scrolled" % [prefix, key])
		_scroll_containers(s, false)
		await _wait(0.15)
	# Reset confirmation dialog.
	if s.has_method("_ask_reset"):
		s.call("_ask_reset")
		await _wait(0.3)
		await _capture("%s_02_settings_reset_confirm" % prefix)
		_audit("%s_settings_reset_confirm" % prefix, s)
		if s.has_method("_cancel_reset"):
			s.call("_cancel_reset")
	_log("SETTINGS_DONE %s" % prefix)


func _nav_button_for(root: Node, index: int) -> Button:
	var navs: Array = []
	for b in _find_buttons(root):
		if b.has_meta("section_icon"):
			navs.append(b)
	if index < 0 or index >= navs.size():
		return null
	return navs[index] as Button


# ------------------------- customization + abilities -------------------------
func audit_customization(prefix: String) -> void:
	await _clear_stage()
	var c := _mount(CUSTOM.instantiate())
	await _wait(1.2)
	var show_tab: Callable = c.get("_custom_show_tab")
	for i in CUSTOM_TABS.size():
		if show_tab.is_valid():
			show_tab.call(i)
		await _wait(0.45)
		await _capture("%s_03_custom_%s" % [prefix, CUSTOM_TABS[i]])
		_audit("%s_custom_%s" % [prefix, CUSTOM_TABS[i]], c)
		# Capture the bottom as well: phone layouts put the name field, colour
		# grids and accessory actions below the preview in the outer scroll.
		_scroll_containers(c, true)
		await _wait(0.2)
		await _capture("%s_03_custom_%s_scrolled" % [prefix, CUSTOM_TABS[i]])
		_audit("%s_custom_%s_scrolled" % [prefix, CUSTOM_TABS[i]], c)
		_scroll_containers(c, false)
		await _wait(0.15)
	# Deep test of the superpowers (abilities) tab.
	if show_tab.is_valid():
		show_tab.call(ABILITIES_TAB)
	await _wait(0.4)
	var page := _find_node_by_name(c, "CustomizePage%d" % ABILITIES_TAB)
	_log("ABILITIES_PAGE %s" % str(page))
	_log("ABILITIES_INIT owned=%s equipped=%s slots=%s" % [str(SaveManager.owned_abilities), str(SaveManager.equipped_actions), str(SaveManager.action_slot_map())])
	await _capture("%s_03_abilities_initial" % prefix)
	_audit("%s_abilities_initial" % prefix, c)
	_dump_ability_cards(page, "initial")
	var t_equip: String = GameManager.t("equip")
	var t_unequip: String = GameManager.t("unequip")
	var t_unlock: String = GameManager.t("unlock")
	_log("ABILITY_LABELS equip=%s unequip=%s unlock=%s" % [t_equip, t_unequip, t_unlock])
	# 1) Unlock every locked ability through its card button.
	for step in 8:
		var b := _find_ability_button(page, t_unlock)
		if b == null:
			break
		_log("ABILITY_CLICK unlock step=%d disabled=%s" % [step, str(b.disabled)])
		if b.disabled:
			break
		b.pressed.emit()
		await _wait(0.3)
	await _wait(0.3)
	await _capture("%s_03_abilities_unlocked" % prefix)
	_audit("%s_abilities_unlocked" % prefix, c)
	_log("ABILITIES_AFTER_UNLOCK owned=%s equipped=%s" % [str(SaveManager.owned_abilities), str(SaveManager.equipped_actions)])
	_dump_ability_cards(page, "unlocked")
	# 2) Free two slots through the UI. The tab now lists the core actions too,
	# so this exercises the real Unequip path instead of a SaveManager workaround.
	var freed := false
	for step in 2:
		var b := _find_ability_button(page, t_unequip)
		if b == null:
			break
		freed = true
		_log("ABILITY_CLICK unequip step=%d" % step)
		b.pressed.emit()
		await _wait(0.3)
	if not freed:
		_log("ABILITY_NO_UNEQUIP_BUTTON equipped=%s" % str(SaveManager.equipped_actions))
		# Workaround used only to keep testing: free slots via SaveManager.
		for base_id in ["dash", "grab"]:
			var res: String = SaveManager.unequip_action(base_id)
			_log("ABILITY_WORKAROUND_UNEQUIP_BASE %s -> %s" % [base_id, res])
		var grid := _ability_grid(page)
		if grid != null and c.has_method("_refresh_abilities_tab"):
			c.call("_refresh_abilities_tab", grid)
		await _wait(0.3)
	await _capture("%s_03_abilities_unequipped" % prefix)
	_log("ABILITIES_AFTER_UNEQUIP equipped=%s slots=%s" % [str(SaveManager.equipped_actions), str(SaveManager.action_slot_map())])
	_dump_ability_cards(page, "unequipped")
	# 3) Equip superpowers through the card buttons up to MAX_EQUIPPED.
	for step in 6:
		var b := _find_ability_button(page, t_equip)
		if b == null:
			_log("ABILITY_EQUIP_NONE_LEFT step=%d" % step)
			break
		_log("ABILITY_CLICK equip step=%d disabled=%s equipped=%s" % [step, str(b.disabled), str(SaveManager.equipped_actions)])
		if b.disabled:
			_log("ABILITY_EQUIP_BLOCKED_FULL equipped=%s" % str(SaveManager.equipped_actions))
			break
		b.pressed.emit()
		await _wait(0.3)
	await _wait(0.3)
	await _capture("%s_03_abilities_equipped" % prefix)
	_audit("%s_abilities_equipped" % prefix, c)
	_log("ABILITIES_EQUIPPED equipped=%s slots=%s" % [str(SaveManager.equipped_actions), str(SaveManager.action_slot_map())])
	_dump_ability_cards(page, "equipped")
	# 4) Unequip one equipped superpower through the UI, then re-equip it.
	var ub := _find_ability_button(page, t_unequip)
	if ub != null:
		_log("ABILITY_CLICK unequip_final text=%s" % ub.text)
		ub.pressed.emit()
		await _wait(0.3)
		await _capture("%s_03_abilities_unequipped_one" % prefix)
		_log("ABILITIES_AFTER_ONE_UNEQUIP equipped=%s" % str(SaveManager.equipped_actions))
		var eb := _find_ability_button(page, t_equip)
		if eb != null and not eb.disabled:
			_log("ABILITY_CLICK re_equip")
			eb.pressed.emit()
			await _wait(0.3)
	await _capture("%s_03_abilities_final" % prefix)
	_log("ABILITIES_FINAL equipped=%s slots=%s" % [str(SaveManager.equipped_actions), str(SaveManager.action_slot_map())])
	_dump_ability_cards(page, "final")
	_scroll_containers(c, true)
	await _wait(0.25)
	await _capture("%s_03_abilities_scrolled" % prefix)
	_audit("%s_abilities_scrolled" % prefix, c)
	_scroll_containers(c, false)
	_log("CUSTOMIZATION_DONE %s" % prefix)


func _ability_grid(root: Node) -> GridContainer:
	if root == null or not root.is_visible_in_tree():
		return null
	if root is GridContainer:
		return root as GridContainer
	for ch in root.get_children():
		var g := _ability_grid(ch)
		if g != null:
			return g
	return null


func _ability_action_buttons(root: Node) -> Array:
	var out: Array = []
	if root == null:
		return out
	_walk_ability_cards(root, out)
	return out


func _walk_ability_cards(node: Node, out: Array) -> void:
	if node == null or not node.is_visible_in_tree():
		return
	# Cards are named explicitly in both the powers and core-action grids.
	# Walking by name also covers nested grids without mistaking a grid itself
	# for a card or omitting the base actions.
	if str(node.name).begins_with("AbilityCard_"):
		var card_button := _first_button(node)
		if card_button != null:
			out.append({"card": node, "button": card_button})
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


func _find_ability_button(root: Node, text: String) -> Button:
	for e in _ability_action_buttons(root):
		var b: Button = e["button"]
		if b.text == text:
			return b
	return null


func _dump_ability_cards(root: Node, label: String) -> void:
	var entries := _ability_action_buttons(root)
	_log("ABILITY_CARDS %s count=%d" % [label, entries.size()])
	for i in entries.size():
		var e: Dictionary = entries[i]
		var card: Node = e["card"]
		var b: Button = e["button"]
		var texts: Array = []
		_collect_label_texts(card, texts)
		_log("  CARD %d action='%s' disabled=%s labels=%s" % [i, b.text, str(b.disabled), str(texts)])


func _collect_label_texts(node: Node, out: Array) -> void:
	if node is Label:
		out.append((node as Label).text)
	for ch in node.get_children():
		_collect_label_texts(ch, out)


# ------------------------- other screens -------------------------
func audit_misc_screens(prefix: String) -> void:
	var cases := [
		["shop", SHOP],
		["results", RESULTS],
		["lobby", LOBBY],
		["tutorial", TUTORIAL],
		["quality", QUALITY],
		["loading", LOADING],
	]
	for entry in cases:
		await _clear_stage()
		var nm := str(entry[0])
		var packed: PackedScene = entry[1]
		var node := _mount(packed.instantiate())
		await _wait(1.0)
		if nm == "results" and node.has_method("show_results"):
			node.call("show_results", _sample_results(), "SURVIVORS WIN!", false)
			await _wait(0.4)
		await _capture("%s_04_%s" % [prefix, nm])
		_audit("%s_%s" % [prefix, nm], node)
		if nm == "lobby":
			# The IP/port row is intentionally below the first viewport on a
			# short panel. Capture the real scrolled state rather than treating
			# that partial row as either a defect or proof of reachability.
			_scroll_containers(node, true)
			await _wait(0.25)
			await _capture("%s_04_%s_scrolled" % [prefix, nm])
			_audit("%s_%s_scrolled" % [prefix, nm], node)
			_scroll_containers(node, false)
			await _wait(0.15)
		if nm == "results":
			var tab := _find_node_by_name(node, "ResultsTab1")
			if tab is Button:
				(tab as Button).pressed.emit()
				await _wait(0.4)
				await _capture("%s_04_results_leaderboard" % prefix)
				_audit("%s_results_leaderboard" % prefix, node)
		if nm == "results" and node.has_method("_open_rewards"):
			node.call("_open_rewards")
			await _wait(0.4)
			await _capture("%s_04_results_rewards" % prefix)
			_audit("%s_results_rewards" % prefix, node)
		_log("MISC_DONE %s" % nm)


func _sample_results() -> Array:
	var names := ["Player32", "Bot 1", "Bot 3", "Bot 5", "Bot 2", "Bot 4", "A Really Long Name", "Bot 6"]
	var out: Array = []
	for i in names.size():
		out.append({
			"id": 1 + i,
			"name": names[i],
			"color": i,
			"rank": 1,
			"points": 3,
			"falls": 0,
			"total": 12 * i,
			"bot": i > 0,
			"stats": {"attacks": 6, "hits": 3, "kos": i},
			"team": 0,
			"tag": "",
		})
	return out


# ------------------------- gameplay + abilities -------------------------
func audit_gameplay_abilities(prefix: String) -> void:
	await _clear_stage()
	GameManager.practice_mode = false
	var cfg: Dictionary = GameManager.default_cfg()
	cfg["bots"] = 3
	cfg["mode"] = 0
	cfg["map"] = 0
	cfg["round_time"] = 90
	cfg["bot_teams"] = GameManager.make_bot_teams(cfg)
	GameManager.solo_cfg = cfg
	var arena := _mount(ARENA.instantiate())
	await _wait(4.0)
	await _capture("%s_05_arena_hud" % prefix)
	_audit("%s_arena_hud" % prefix, arena)
	var rm: Variant = arena.get("round_manager")
	var hud: Variant = arena.get("hud")
	var player: Variant = null
	if rm != null:
		player = rm.get("local_player")
	_log("GAME_ROOM rm=%s player=%s" % [str(rm), str(player)])
	# 1) Real touch-input path for every equipped action slot.
	var tc: Variant = null
	if hud != null:
		tc = hud.get("touch_controls")
	if tc != null:
		tc.call("set_enabled", true)
		# action_slot_map() returns action_id -> physical slot name.
		var slot_map: Dictionary = SaveManager.action_slot_map()
		_log("TOUCH_SLOTS action->slot %s" % str(slot_map))
		for action_key in slot_map.keys():
			var action_id := str(action_key)
			var slot := str(slot_map[action_key])
			if not AbilitiesLib.SLOT_NAMES.has(slot):
				continue
			var center: Vector2 = tc.call("_control_center", slot)
			_log("TOUCH_TRIGGER slot=%s action=%s center=%s" % [slot, action_id, str(center)])
			tc.call("_touch_began", 40 + slot.length(), center)
			await _wait(0.4)
			await _capture("%s_05_touch_%s" % [prefix, action_id])
			tc.call("_touch_ended", 40 + slot.length())
			await _wait(0.2)
	else:
		_log("TOUCH_CONTROLS_MISSING")
	# 2) Invoke every superpower through the player ability function, whether or
	# not it is currently equipped (four slots cannot hold all five).
	if player != null and player.has_method("_try_ability"):
		for it in AbilitiesLib.ITEMS:
			var ability_id := str(it["id"])
			_log("ABILITY_TRY %s equipped=%s" % [ability_id, str(SaveManager.is_action_equipped(ability_id))])
			player.call("_try_ability", ability_id, ability_id != "fly")
			await _wait(1.0)
			await _capture("%s_05_ability_%s" % [prefix, ability_id])
			_log("ABILITY_CD %s %s" % [ability_id, str(player.get("_ability_cd"))])
		_audit("%s_arena_after_abilities" % prefix, arena)
	else:
		_log("PLAYER_ABILITY_METHOD_MISSING")
	# 3) Pause menu + audio submenu.
	if hud != null and hud.has_method("_toggle_pause"):
		hud.call("_toggle_pause", true)
		await _wait(0.4)
		await _capture("%s_05_pause_menu" % prefix)
		_audit("%s_pause_menu" % prefix, arena)
		if hud.has_method("_toggle_audio_menu"):
			hud.call("_toggle_audio_menu")
			await _wait(0.3)
			await _capture("%s_05_pause_audio" % prefix)
			_audit("%s_pause_audio" % prefix, arena)
	_log("GAMEPLAY_DONE %s" % prefix)
