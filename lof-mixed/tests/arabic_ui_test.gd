extends Node
## Functional UI checks with an explicitly sized SubViewport; no phone device required.
const Picker := preload("res://scripts/map_picker.gd")
const Constants := preload("res://scripts/game_constants.gd")
const AbilitiesLib := preload("res://scripts/abilities.gd")
var failures := 0
var selected := -1
func _ready() -> void:
	call_deferred("run_test")
func check(ok: bool, label: String) -> void:
	if ok: print("[AR-UI] PASS ", label)
	else:
		failures += 1
		print("[AR-UI] FAIL ", label)
func on_picked(id: int) -> void:
	selected = id
func run_test() -> void:
	SettingsManager.settings["language"] = "ar"
	var vp := SubViewport.new()
	vp.size = Vector2i(480, 400)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var font = load("res://assets/fonts/main_font.ttf")
	check(font != null and font.has_char("ع".unicode_at(0)) and font.has_char("A".unicode_at(0)), "bundled font supports Arabic and Latin")
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	vp.add_child(menu)
	await get_tree().process_frame
	check(menu._root.layout_direction == Control.LAYOUT_DIRECTION_RTL, "Arabic main menu uses RTL layout")
	var top_four: Array = menu._menu_buttons.slice(0, 4)
	var tutorial_first_four: bool = top_four.any(func(b) -> bool: return b.text == GameManager.t("tutorial_title"))
	check(menu._menu_buttons[0].text == GameManager.t("play") and tutorial_first_four, "play and tutorial are prioritized")
	menu._open_customize()
	await get_tree().process_frame
	var custom = menu._overlay
	check(custom != null and custom.layout_direction == Control.LAYOUT_DIRECTION_RTL, "customization opens with RTL layout")
	check(custom._body_layout.vertical and custom._color_grid.columns == 2, "customization stacks for narrow viewport")
	await get_tree().process_frame
	var custom_panel: Control = custom.get_child(custom.get_child_count() - 1).get_child(0)
	check(custom_panel.size.x <= 480.5, "customization panel fits narrow viewport")
	# Regression: tab index 3 is Abilities (not Progress), and the default full
	# loadout still exposes a real Unequip action for a core button.
	var original_equipped: Array = SaveManager.equipped_actions.duplicate()
	SaveManager.equipped_actions.assign(AbilitiesLib.default_equipped())
	custom._custom_show_tab.call(3)
	await get_tree().process_frame
	var abilities_page := custom.find_child("CustomizePage3", true, false) as Control
	var progress_page := custom.find_child("CustomizePage4", true, false) as Control
	check(abilities_page != null and abilities_page.visible and progress_page != null and not progress_page.visible, "Abilities and Progress tabs open their own pages")
	var dash_card: Node = custom.find_child("AbilityCard_dash", true, false)
	check(dash_card != null, "core actions have ability cards")
	if dash_card != null:
		var dash_button := dash_card.find_child("ActionButton", true, false) as Button
		check(dash_button != null and dash_button.text == GameManager.t("unequip"), "equipped core action offers Unequip")
		if dash_button != null:
			dash_button.pressed.emit()
			await get_tree().process_frame
			await get_tree().process_frame
			check(not SaveManager.equipped_actions.has("dash"), "Unequip removes a core action through the UI")
			var refreshed_card: Node = custom.find_child("AbilityCard_dash", true, false)
			var refreshed_button: Button = null
			if refreshed_card != null:
				refreshed_button = refreshed_card.find_child("ActionButton", true, false) as Button
			check(refreshed_button != null and refreshed_button.text == GameManager.t("equip"), "ability card refreshes after Unequip")
	SaveManager.equipped_actions.assign(original_equipped)
	SaveManager.save_profile()
	custom._refresh_abilities_tab()
	# The Abilities tab Wiki button opens a scrollable panel introducing every
	# equippable action and core move in the active language.
	var wiki_btn := custom.find_child("AbilityWikiButton", true, false) as Button
	check(wiki_btn != null and wiki_btn.text.is_empty() and wiki_btn.accessibility_name == GameManager.t("ability_wiki_title") and wiki_btn.tooltip_text == GameManager.t("ability_wiki_title") and wiki_btn.get_theme_stylebox("normal") is StyleBoxEmpty, "ability wiki button is an icon-only unbacked localized control")
	if wiki_btn != null:
		wiki_btn.pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		var wiki := custom.find_child("AbilityWikiOverlay", true, false) as Control
		check(wiki != null and wiki.visible and wiki.layout_direction == Control.LAYOUT_DIRECTION_RTL, "ability wiki opens in RTL on narrow viewport")
		if wiki != null:
			var wiki_panel := custom.find_child("AbilityWikiPanel", true, false) as Control
			check(wiki_panel != null and wiki_panel.get_global_rect().end.x <= 480.5 and wiki_panel.get_global_rect().end.y <= 400.5, "ability wiki panel fits narrow viewport")
			var expected_ids: Array[String] = []
			for it in AbilitiesLib.ITEMS:
				expected_ids.append(str(it["id"]))
			for it in AbilitiesLib.BASE_ACTIONS:
				expected_ids.append(str(it["id"]))
			var all_listed := true
			for id in expected_ids:
				var card: Node = custom.find_child("WikiCard_" + id, true, false)
				var name_lbl: Label = card.find_child("WikiName", true, false) if card != null else null
				var desc_lbl: Label = card.find_child("WikiDesc", true, false) if card != null else null
				if card == null or name_lbl == null or name_lbl.text != GameManager.t(AbilitiesLib.key_of(id)) or desc_lbl == null or desc_lbl.text.is_empty():
					all_listed = false
			check(all_listed and expected_ids.size() == 9, "ability wiki introduces every ability and core action")
			var close_btn := wiki.find_child("CloseButton", true, false) as Button
			check(close_btn != null, "ability wiki has a close button")
			if close_btn != null:
				close_btn.pressed.emit()
				await get_tree().create_timer(0.5).timeout
			var wiki_overlay: Control = custom._wiki_overlay
			print("[DEBUG] wiki_overlay = ", wiki_overlay)
			check(wiki_overlay == null, "ability wiki closes cleanly")
	var scrolls: Array[Node] = custom.find_children("*", "ScrollContainer", true, false)
	check(not scrolls.is_empty() and scrolls[0].get_v_scroll_bar().max_value > scrolls[0].get_v_scroll_bar().page, "customization content scrolls on short viewport")
	custom._on_name_changed("")
	check(custom._error_label.text == GameManager.t("empty_name_hint"), "empty name hint translated")
	check(Constants.get_color_name(0) == GameManager.t("color_sunny"), "original colors translated")
	if OS.get_environment("UI_CAPTURE") == "1":
		await get_tree().create_timer(0.35).timeout
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("/tmp/arabic_custom.png")
	vp.size = Vector2i(1280, 720)
	await get_tree().process_frame
	await get_tree().process_frame
	check(not custom._body_layout.vertical and custom._color_grid.columns == 4, "customization adapts after resize")
	menu._close_overlay()
	await get_tree().process_frame
	menu.queue_free()
	await get_tree().process_frame
	vp.size = Vector2i(480, 400)
	var lobby = load("res://scenes/lobby.tscn").instantiate()
	vp.add_child(lobby)
	await get_tree().process_frame
	check(lobby.layout_direction == Control.LAYOUT_DIRECTION_RTL, "lobby uses RTL layout")
	check(lobby._ip_edit.text_direction == Control.TEXT_DIRECTION_LTR and lobby._port_edit.text_direction == Control.TEXT_DIRECTION_LTR, "IP address and port stay LTR")
	lobby._ip_edit.text = "bad"
	lobby._on_join_pressed()
	check(lobby._error_label.text == GameManager.t("invalid_ip"), "invalid IP shows Arabic error")
	if OS.get_environment("UI_CAPTURE") == "1":
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("/tmp/arabic_lobby.png")
	lobby.queue_free()
	await get_tree().process_frame
	# Exercise RTL card layout independently from progression ownership.
	for map_id in [5, 6, 13, 14, 15]:
		var map_key := str(Constants.MAPS[map_id]["key"])
		if not SaveManager.unlocked_maps.has(map_key):
			SaveManager.unlocked_maps.append(map_key)
	var picker = Picker.new()
	picker.setup([5, 6, 13, 14, 15], 13)
	picker.picked.connect(on_picked)
	vp.add_child(picker)
	await get_tree().process_frame
	check(picker.layout_direction == Control.LAYOUT_DIRECTION_RTL and picker._tiles.size() == 5 and picker._count_label.text == "5", "map picker is RTL and builds a card for every map")
	vp.size = Vector2i(1280, 720)
	await get_tree().process_frame
	await get_tree().process_frame
	check(picker._select_btn != null and picker._selected == 13, "map picker keeps the selected map and select action after resize")
	var card: Button = picker._tiles[5]
	card.pressed.emit()
	await get_tree().process_frame
	check(picker._selected == 5 and selected == -1, "map card selects on one tap without closing")
	picker._select_btn.pressed.emit()
	check(selected == 5, "select action confirms the chosen map")
	picker.queue_free()
	await get_tree().process_frame
	var result = load("res://scenes/ui/results_screen.tscn").instantiate()
	vp.add_child(result)
	await get_tree().process_frame
	result.show_results([{"id": 0, "rank": 1, "color": 0, "name": "لاعب", "points": 3, "total": 3}], "فائز", false)
	check(result.layout_direction == Control.LAYOUT_DIRECTION_RTL, "results screen uses RTL")
	result.queue_free()
	await get_tree().process_frame
	SettingsManager.settings["language"] = "en"
	var english_menu = load("res://scenes/main_menu.tscn").instantiate()
	vp.add_child(english_menu)
	await get_tree().process_frame
	check(english_menu._root.layout_direction == Control.LAYOUT_DIRECTION_LTR, "English menu stays LTR")
	check(Constants.get_color_name(0) == "Sunny Yellow", "English color names preserved")
	english_menu.queue_free()
	await get_tree().process_frame
	print("[AR-UI] finished with %d failure(s)" % failures)
	get_tree().quit(1 if failures else 0)
