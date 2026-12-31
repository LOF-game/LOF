extends Control
## Character customisation: live 3D preview, 8 original colour presets,
## name entry with validation, save / reset. Saved locally via SaveManager and
## pushed to the lobby if we are currently connected.

signal closed

const Cartoon := preload("res://scripts/cartoon_ui.gd")
const UIKit := preload("res://scripts/ui_kit.gd")
const MobileUX := preload("res://scripts/mobile_ux.gd")
const GameConstants := preload("res://scripts/game_constants.gd")
const Scenery := preload("res://scripts/scenery.gd")
const VisualsScript := preload("res://scripts/character/contender_visuals.gd")
const AccessoriesLib := preload("res://scripts/accessories.gd")
const AbilitiesLib := preload("res://scripts/abilities.gd")
const CoinBadge := preload("res://scripts/coin_badge.gd")
const Tokens := preload("res://scripts/ui_tokens.gd")
const SHIELD_SHADER := preload("res://assets/shaders/shield_bubble.gdshader")

const MIN_PANEL_SIZE := Vector2(760, 540)

var _name_edit: LineEdit
var _color_grid: GridContainer
var _color_name: Label
var _detail_grid: GridContainer
var _detail_name: Label
var _selected_detail := -1
var _preview_char: Node3D
var _selected_color := 0
var _error_label: Label
var _body_layout: BoxContainer
var _body_scroll: ScrollContainer
var _preview_frame: PanelContainer
var _preview_container: SubViewportContainer
var _header_title: Label
var _header_back: Button
var _wallet_badge
var _name_cost_label: Label
var _acc_grid: GridContainer
var _acc_info: Label
var _acc_action: Button
var _acc_selected := ""              # item shown in the preview ("" = no accessory)
var _acc_equipped_ids: Array = []    # up to two accessories worn at once
var _preview_cam: Camera3D = null    # auto-framed preview camera
var _preview_world: Node3D = null    # preview world root (for bounds)
var _preview_dragging := false       # true while the player drags the preview
var _spin_resume := 0.0              # countdown before auto-spin resumes after a drag
var _right_scroll: ScrollContainer   # scroll container for the right panel (accessed from deferred callbacks)
var _ability_loadout: VBoxContainer
var _custom_show_tab: Callable
var _preview_small := false
var _custom_color_btn: Button
var _color_picker_btn: ColorPickerButton
var _actions_row: BoxContainer = null
var _save_action: Button = null
var _reset_action: Button = null
var _preview_fx_root: Node3D = null
var _preview_showcase_token := 0
var _preview_showcase_active := false
var _preview_showcase_tween: Tween = null
var _wiki_overlay: Control = null


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_RTL if GameManager.is_rtl() else Control.LAYOUT_DIRECTION_LTR
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_selected_color = SaveManager.color_index
	_selected_detail = SaveManager.detail_color_index
	_acc_equipped_ids = SaveManager.equipped_ids()
	_acc_selected = str(_acc_equipped_ids[0]) if _acc_equipped_ids.size() > 0 else ""
	_build()
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()


func _build() -> void:
	UIKit.dim_background(self)
	var panel := Cartoon.panel(Cartoon.COLOR_PANEL, 22, 12)
	# Painted corner pins: keep the header and the pinned Save/Reset row off
	# the top and bottom decorations. Reduced top padding so the header sits
	# closer to the panel edge (matching the settings panel treatment).
	Cartoon.set_panel_margins(panel, 42, 34, 76, 34)
	var view := get_viewport().get_visible_rect().size
	if view.x >= 800.0 and view.y >= 560.0:
		panel.custom_minimum_size = MIN_PANEL_SIZE
	var box := UIKit.vbox(6)
	panel.add_child(box)

	var header := UIKit.hbox(8)
	# Stable LTR header: actions (wallet, return arrow) keep their corner in
	# both languages; the title label manages its own RTL direction.
	header.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_header_title = Cartoon.title(GameManager.t("customize"), 38)
	header.add_child(_header_title)
	header.add_child(UIKit.spacer())
	# Currency intentionally lives only in customisation. The framed wallet
	# badge is readable at a glance without leaking economy chrome into menus.
	_wallet_badge = CoinBadge.new(SaveManager.coins, 24, true)
	_wallet_badge.name = "CustomizationWallet"
	header.add_child(_wallet_badge)
	_header_back = Cartoon.back_button(_close)
	header.add_child(_header_back)
	box.add_child(header)

	# Body split: [ character preview ] [ options that scroll on their own ].
	# On a phone / short screen the WHOLE body becomes a single scroll area so
	# no option can be cut off below the panel edge.
	var body_scroll := preload("res://scripts/touch_scroll_container.gd").new()
	body_scroll.name = "BodyScroll"
	_body_scroll = body_scroll
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.resized.connect(_fit_body_height)
	box.add_child(body_scroll)

	var body := BoxContainer.new()
	_body_layout = body
	body.vertical = get_viewport().get_visible_rect().size.x < 900.0
	body.add_theme_constant_override("separation", 10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.add_child(body)
	UIKit.pad_scroll(body_scroll, 14)
	# Save/Reset stay pinned to the bottom of the widget as a compact pair on
	# the end edge: a full-width row drowned the character preview.
	var actions := BoxContainer.new()
	actions.name = "CustomizeActions"
	actions.add_theme_constant_override("separation", 12)
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var save_button := Cartoon.button(GameManager.t("save"), _save, Cartoon.STYLE_PRIMARY, Vector2(0, 52), "save")
	save_button.add_theme_font_size_override("font_size", 24)
	var reset_button := Cartoon.button(GameManager.t("reset_default"), _reset, Cartoon.STYLE_NORMAL, Vector2(0, 52), "reset")
	reset_button.add_theme_font_size_override("font_size", 22)
	actions.add_child(save_button)
	actions.add_child(reset_button)
	box.add_child(actions)
	_actions_row = actions
	_save_action = save_button
	_reset_action = reset_button
	_apply_actions_layout(view.x)

	# ---- Left: 3D preview in its own world
	var preview_frame := Cartoon.panel(Color(1, 1, 1, 0.08), 12, 6)
	_preview_frame = preview_frame
	# The preview column is deliberately large: the player must SEE the character.
	# 40% of the width on a wide screen, full width and tall on a phone.
	preview_frame.custom_minimum_size = Vector2(360, 0) if not body.vertical else Vector2(0, 360)
	preview_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_frame.size_flags_stretch_ratio = 1.0
	var container := SubViewportContainer.new()
	_preview_container = container
	container.stretch = true
	container.gui_input.connect(_on_preview_gui_input)
	container.custom_minimum_size = Vector2(360, 0) if not body.vertical else Vector2(0, 360)
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	preview_frame.add_child(container)
	body.add_child(preview_frame)
	_build_preview_world(viewport)

	# ---- Right: controls (its own scroll, so the preview keeps its size)
	_right_scroll = preload("res://scripts/touch_scroll_container.gd").new()
	_right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_right_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_scroll.size_flags_stretch_ratio = 1.25
	_right_scroll.custom_minimum_size = Vector2(0, 300)
	body.add_child(_right_scroll)
	var right := UIKit.vbox(6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_scroll.add_child(right)
	UIKit.pad_scroll(_right_scroll, 14)

	# The right side is now a tabbed panel: each tab owns the rows that used to
	# be stacked in one long column. Use a responsive grid instead of a horizontal
	# scroll strip: every tab remains visible and reachable on a narrow phone.
	var tab_row := GridContainer.new()
	tab_row.name = "CustomizeTabs"
	tab_row.columns = 3 if view.x < 700.0 else 5
	tab_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_row.add_theme_constant_override("h_separation", 6)
	tab_row.add_theme_constant_override("v_separation", 6)
	right.add_child(tab_row)
	var pages: Array[Control] = []
	for i in 5:
		var page := UIKit.vbox(6)
		page.name = "CustomizePage%d" % i
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.visible = i == 0
		# Top margin so tab contents don't butt against the tab strip.
		page.add_theme_constant_override("margin_top", Tokens.SPACE_S)
		right.add_child(page)
		pages.append(page)

	var profile_page: VBoxContainer = pages[0]
	var colors_page: VBoxContainer = pages[1]
	var acc_page: VBoxContainer = pages[2]
	# Keep the page order identical to tab_keys. The old order had Progress and
	# Abilities swapped, so the highlighted tab opened the other page.
	var abilities_page: VBoxContainer = pages[3]
	var progress_page: VBoxContainer = pages[4]

	var tab_keys := ["custom_tab_profile", "custom_tab_colors", "custom_tab_accessories", "custom_tab_abilities", "custom_tab_progress"]
	var show_tab := func(index: int) -> void:
		_preview_small = index == 2 or index == 3
		_apply_preview_size()
		for i in pages.size():
			pages[i].visible = i == index
		for i in tab_row.get_child_count():
			var b := tab_row.get_child(i) as Button
			if b == null:
				continue
			_apply_custom_tab_style(b, i == index, 16)
		if index != 3:
			_stop_preview_showcase()
			_close_ability_wiki()
	_custom_show_tab = show_tab
	for i in tab_keys.size():
		var tab := Cartoon.flat_button(GameManager.t(tab_keys[i]), show_tab.bind(i), Cartoon.ROLE_GHOST, Vector2(0, 36))
		tab.name = "CustomizeTab%d" % i
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Painted image tabs: active uses the yellow button art, inactive tabs
		# use the gray button art supplied in assets/ui/menu.
		_apply_custom_tab_style(tab, i == 0, 16)
		tab_row.add_child(tab)

	profile_page.add_child(Cartoon.icon_label(GameManager.t("your_name"), "edit", 17, Cartoon.WHITE, HORIZONTAL_ALIGNMENT_LEFT))
	_name_edit = LineEdit.new()
	_name_edit.theme = Cartoon.theme()
	# Player names are Latin identifiers, even when the surrounding menu is
	# RTL. Forcing the field to LTR prevents the saved name being clipped or
	# rendered outside its visible rect in Arabic mode.
	_name_edit.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_name_edit.text_direction = Control.TEXT_DIRECTION_LTR
	_name_edit.text = SaveManager.player_name
	_name_edit.max_length = SaveManager.MAX_NAME_LENGTH
	_name_edit.placeholder_text = "Player"
	# Taller touch target for mobile virtual keyboard
	_name_edit.custom_minimum_size = Vector2(0, 58)
	_name_edit.add_theme_font_size_override("font_size", 21 if GameManager.is_rtl() else 20)
	_name_edit.text_changed.connect(_on_name_changed)
	# Adjust layout when virtual keyboard appears
	_name_edit.focus_entered.connect(func() -> void:
		if SettingsManager.is_mobile():
			call_deferred("_deferred_adjust_keyboard")
	)
	_name_edit.focus_exited.connect(func() -> void:
		if SettingsManager.is_mobile():
			call_deferred("_deferred_restore_scroll_margin")
	)
	profile_page.add_child(_name_edit)
	_name_cost_label = Cartoon.wrapped_label("", 13, Color(1, 1, 1, 0.75))
	profile_page.add_child(_name_cost_label)
	_error_label = Cartoon.label("", 14, Color(1, 0.6, 0.6), HORIZONTAL_ALIGNMENT_LEFT)
	profile_page.add_child(_error_label)

	colors_page.add_child(Cartoon.icon_label(GameManager.t("choose_color"), "opacity", 17, Cartoon.WHITE, HORIZONTAL_ALIGNMENT_LEFT))
	_color_grid = GridContainer.new()
	_color_grid.columns = 4 if get_viewport().get_visible_rect().size.x >= 520.0 else 2
	_color_grid.add_theme_constant_override("h_separation", 8)
	_color_grid.add_theme_constant_override("v_separation", 8)
	colors_page.add_child(_color_grid)
	_color_name = Cartoon.label(GameConstants.get_color_name(_selected_color), 17, GameConstants.get_color(_selected_color), HORIZONTAL_ALIGNMENT_LEFT)
	_legible_color_name(_color_name)
	colors_page.add_child(_color_name)
	_refresh_swatches()

	colors_page.add_child(Cartoon.icon_label(GameManager.t("detail_color"), "customize", 17, Cartoon.WHITE, HORIZONTAL_ALIGNMENT_LEFT))
	_detail_grid = GridContainer.new()
	_detail_grid.columns = 4 if get_viewport().get_visible_rect().size.x >= 520.0 else 2
	_detail_grid.add_theme_constant_override("h_separation", 8)
	_detail_grid.add_theme_constant_override("v_separation", 8)
	colors_page.add_child(_detail_grid)
	_detail_name = Cartoon.label(_detail_color_name(_selected_detail), 17, _detail_value(), HORIZONTAL_ALIGNMENT_LEFT)
	_legible_color_name(_detail_name)
	colors_page.add_child(_detail_name)
	_refresh_detail_swatches()
	colors_page.add_child(Cartoon.icon_label(GameManager.t("custom_color"), "opacity", 17, Cartoon.WHITE, HORIZONTAL_ALIGNMENT_LEFT))
	_custom_color_btn = Cartoon.button(GameManager.t("custom_color_unlock") % SaveManager.CUSTOM_COLOR_COST, _on_custom_color_unlock, Cartoon.STYLE_PRIMARY, Vector2(0, 48), "coin")
	colors_page.add_child(_custom_color_btn)
	_color_picker_btn = ColorPickerButton.new()
	_color_picker_btn.name = "CustomColorPicker"
	_color_picker_btn.color = SaveManager.custom_detail_color
	_color_picker_btn.custom_minimum_size = Vector2(0, 48)
	_color_picker_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_color_picker_btn.tooltip_text = GameManager.t("custom_color_hint")
	_color_picker_btn.accessibility_name = GameManager.t("custom_color_hint")
	_color_picker_btn.color_changed.connect(_on_custom_color_changed)
	colors_page.add_child(_color_picker_btn)
	_refresh_custom_color_ui()

	acc_page.add_child(Cartoon.icon_label(GameManager.t("accessories"), "crown", 17, Cartoon.WHITE, HORIZONTAL_ALIGNMENT_LEFT))
	_acc_grid = GridContainer.new()
	_acc_grid.columns = 4 if get_viewport().get_visible_rect().size.x >= 520.0 else 3
	_acc_grid.add_theme_constant_override("h_separation", 6)
	_acc_grid.add_theme_constant_override("v_separation", 6)
	acc_page.add_child(_acc_grid)
	_acc_info = Cartoon.wrapped_label("", 13, Cartoon.YELLOW)
	acc_page.add_child(_acc_info)
	_acc_action = Cartoon.button("", _on_acc_action, Cartoon.STYLE_PRIMARY, Vector2(240, 50))
	acc_page.add_child(_acc_action)
	_refresh_shop()

	progress_page.add_child(Cartoon.icon_label(GameManager.t("progress_title"), "trophy", 17, Cartoon.COLOR_PRIMARY, HORIZONTAL_ALIGNMENT_LEFT))
	var matches_text: String = GameManager.t("challenge_matches") % mini(SaveManager.matches_played, SaveManager.MATCH_COLOR_TARGET)
	if SaveManager.is_color_unlocked(SaveManager.MATCH_COLOR):
		matches_text += "  ✓ " + GameManager.t("challenge_unlocked")
	var wins_text: String = GameManager.t("challenge_win") % mini(SaveManager.rounds_won, 1)
	if SaveManager.is_color_unlocked(SaveManager.WIN_COLOR):
		wins_text += "  ✓ " + GameManager.t("challenge_unlocked")
	progress_page.add_child(Cartoon.wrapped_label(matches_text, 14))
	progress_page.add_child(Cartoon.wrapped_label(wins_text, 14))
	progress_page.add_child(Cartoon.wrapped_label(GameManager.t("progress_excludes_practice"), 13, Color(1, 1, 1, 0.7)))

	# ---- Abilities tab: equip up to 4 action buttons (joystick stays fixed).
	# The loadout editor includes the four core actions as well as superpowers;
	# otherwise a default full loadout leaves no UI way to free a slot.
	var abilities_header := UIKit.hbox(8)
	var abilities_label := Cartoon.icon_label(GameManager.t("abilities"), "target", 17, Cartoon.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	abilities_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	abilities_header.add_child(abilities_label)
	# Icon-only book trigger: no pill or painted background, just the glyph.
	var wiki_btn := Cartoon.flat_button("", _open_ability_wiki, Cartoon.ROLE_GHOST, Vector2(56, 56))
	wiki_btn.name = "AbilityWikiButton"
	wiki_btn.tooltip_text = GameManager.t("ability_wiki_title")
	wiki_btn.accessibility_name = GameManager.t("ability_wiki_title")
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		wiki_btn.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var wiki_glyph_layer := CenterContainer.new()
	wiki_glyph_layer.name = "AbilityWikiGlyph"
	wiki_glyph_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wiki_glyph_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wiki_glyph_layer.add_child(Cartoon.icon_rect("book", 30, Cartoon.WHITE))
	wiki_btn.add_child(wiki_glyph_layer)
	wiki_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	wiki_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	abilities_header.add_child(wiki_btn)
	abilities_page.add_child(abilities_header)
	_ability_loadout = UIKit.vbox(8)
	_ability_loadout.name = "AbilityLoadout"
	_ability_loadout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	abilities_page.add_child(_ability_loadout)
	_refresh_abilities_tab(_ability_loadout)



	# Save/Reset were moved to the widget footer above: keeping them outside
	# the scrolling pages makes them reachable from the long Colors tab too.

	add_child(UIKit.fullscreen_panel(panel))
	UIKit.add_fade_in(panel)


## Abilities tab: rebuild the complete loadout editor. Base actions are shown
## too, so a full default loadout never locks the player out of equipping a power.
func _refresh_abilities_tab(_unused: Control = null) -> void:
	# During _build() the panel is not attached yet, but this node itself is
	# already in the tree. Build the cards now rather than waiting for a tab switch.
	if not is_instance_valid(_ability_loadout):
		return
	# Remove now as well as queue_free. Queued children otherwise contribute
	# their old minimum sizes to this layout pass and briefly duplicate cards.
	for child in _ability_loadout.get_children():
		_ability_loadout.remove_child(child)
		child.queue_free()
	var equipped: Array[String] = SaveManager.equipped_actions
	var owned: Array[String] = SaveManager.owned_abilities
	var slot_map: Dictionary = SaveManager.action_slot_map()
	var wide := get_viewport().get_visible_rect().size.x >= 1000.0
	var title := Cartoon.label(GameManager.t("equipped_actions"), 14, Tokens.YELLOW, HORIZONTAL_ALIGNMENT_LEFT)
	title.name = "EquippedActionsTitle"
	_ability_loadout.add_child(title)
	var slots := GridContainer.new()
	slots.name = "EquippedActionSlots"
	slots.columns = 4 if wide else 2
	slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots.add_theme_constant_override("h_separation", 8)
	slots.add_theme_constant_override("v_separation", 8)
	_ability_loadout.add_child(slots)
	for slot_index in range(AbilitiesLib.MAX_EQUIPPED):
		var action_id: String = equipped[slot_index] if slot_index < equipped.size() else ""
		var slot_text := str(slot_index + 1) + ": "
		slot_text += GameManager.t(AbilitiesLib.key_of(action_id)) if action_id != "" else GameManager.t("empty_slot")
		var slot_label := Cartoon.label(slot_text, 13, Tokens.CREAM if action_id != "" else Color(1, 1, 1, 0.55))
		slot_label.name = "EquippedSlot%d" % slot_index
		slot_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		slot_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slots.add_child(slot_label)
	var powers_title := Cartoon.label(GameManager.t("superpowers"), 14, Tokens.YELLOW, HORIZONTAL_ALIGNMENT_LEFT)
	powers_title.name = "SuperpowersTitle"
	_ability_loadout.add_child(powers_title)
	var grid := GridContainer.new()
	grid.name = "AbilityGrid"
	grid.columns = 2 if wide else 1
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_ability_loadout.add_child(grid)
	# Keep powers first to preserve the established shop order, then expose all
	# four core actions in a separate, equally editable section.
	for it in AbilitiesLib.ITEMS:
		_add_ability_card(grid, str(it["id"]), equipped, owned, slot_map, wide)
	var core_title := Cartoon.label(GameManager.t("core_actions"), 14, Tokens.YELLOW, HORIZONTAL_ALIGNMENT_LEFT)
	core_title.name = "CoreActionsTitle"
	_ability_loadout.add_child(core_title)
	var core_grid := GridContainer.new()
	core_grid.name = "CoreActionGrid"
	core_grid.columns = 2 if wide else 1
	core_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	core_grid.add_theme_constant_override("h_separation", 10)
	core_grid.add_theme_constant_override("v_separation", 10)
	_ability_loadout.add_child(core_grid)
	for action_def in AbilitiesLib.BASE_ACTIONS:
		_add_ability_card(core_grid, str(action_def["id"]), equipped, owned, slot_map, wide)


func _add_ability_card(grid: GridContainer, id: String, equipped: Array[String], owned: Array[String], slot_map: Dictionary, wide: bool) -> void:
	var is_base := AbilitiesLib.is_base(id)
	var is_owned := is_base or owned.has(id)
	var is_equipped := equipped.has(id)
	var slot: String = str(slot_map.get(id, ""))
	var can_buy: bool = is_base or AbilitiesLib.TEST_FREE or SaveManager.coins >= AbilitiesLib.price_of(id)
	var card := Cartoon.panel(Color(0.16, 0.14, 0.24, 0.9), Tokens.RADIUS_CARD, Tokens.SPACE_S, Tokens.PURPLE_DARK, 1, 0)
	card.name = "AbilityCard_" + id
	card.custom_minimum_size = Vector2(0, 72 if wide else 96)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cbox := UIKit.hbox(8)
	cbox.add_theme_constant_override("margin_left", Tokens.SPACE_S)
	cbox.add_theme_constant_override("margin_right", Tokens.SPACE_S)
	cbox.add_theme_constant_override("margin_top", Tokens.SPACE_XS)
	cbox.add_theme_constant_override("margin_bottom", Tokens.SPACE_XS)
	card.add_child(cbox)
	var glyph := Cartoon.icon_rect(AbilitiesLib.icon_of(id), 28 if wide else 34, AbilitiesLib.color_of(id))
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cbox.add_child(glyph)
	var text_col := UIKit.vbox(2)
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cbox.add_child(text_col)
	var name_lbl := Cartoon.label(GameManager.t(AbilitiesLib.key_of(id)), 15 if wide else 16)
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_child(name_lbl)
	var badge_txt := ""
	if is_equipped:
		badge_txt = GameManager.t("ability_owned") + (" [" + slot + "]" if slot != "" else "")
	elif is_base:
		badge_txt = GameManager.t("always_available")
	elif is_owned:
		badge_txt = GameManager.t("ability_owned")
	elif len(equipped) >= AbilitiesLib.MAX_EQUIPPED:
		badge_txt = GameManager.t("loadout_full")
	else:
		badge_txt = GameManager.t("ability_free") if AbilitiesLib.TEST_FREE else str(AbilitiesLib.price_of(id)) + " coins"
	var badge := Cartoon.label(badge_txt, 12, Tokens.YELLOW if is_equipped else Tokens.LILAC)
	badge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_child(badge)
	var action := Cartoon.button("", Callable(), Cartoon.STYLE_PRIMARY, Vector2(120 if wide else 116, 40))
	action.name = "ActionButton"
	action.size_flags_horizontal = Control.SIZE_SHRINK_END
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	action.clip_text = true
	action.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# These are compact card actions, not full-width menu buttons. A 26 px font
	# makes Equip/Unequip ellipsized even when the slot itself is reachable.
	action.add_theme_font_size_override("font_size", 16)
	if is_equipped:
		action.text = GameManager.t("unequip")
	elif is_owned:
		action.text = GameManager.t("equip")
		action.disabled = len(equipped) >= AbilitiesLib.MAX_EQUIPPED
		action.tooltip_text = GameManager.t("loadout_full") if action.disabled else ""
	else:
		action.text = GameManager.t("unlock")
		action.disabled = not can_buy
	# The card action starts with empty text, so button() cannot install its
	# single visible label yet. Install it now that Equip/Unequip/Unlock is set.
	Cartoon._install_centered_content(action, "", false, GameManager.is_rtl())
	action.pressed.connect(func():
		var r: String = ""
		var equipped_now := false
		if is_equipped:
			r = SaveManager.unequip_action(id)
		elif is_owned:
			r = SaveManager.equip_action(id)
			equipped_now = r == "equipped"
		else:
			r = SaveManager.buy_ability(id)
		# unequip_action() returns "removed"; include every successful transition
		# so badges, slots and disabled states never remain stale.
		if r in ["", "equipped", "unequipped", "removed", "owned", "full"]:
			_refresh_abilities_tab()
			if equipped_now:
				# Let the player see the ability in action on the preview model.
				_play_ability_preview(id)
	)
	cbox.add_child(action)
	grid.add_child(card)


## Ability Wiki overlay: a scrollable reference sheet opened from the
## Abilities tab. It lists every equippable action/superpower with its icon,
## localized description and control/cooldown hint.
func _open_ability_wiki() -> void:
	if is_instance_valid(_wiki_overlay):
		return
	_wiki_overlay = Control.new()
	_wiki_overlay.name = "AbilityWikiOverlay"
	_wiki_overlay.layout_direction = Control.LAYOUT_DIRECTION_RTL if GameManager.is_rtl() else Control.LAYOUT_DIRECTION_LTR
	_wiki_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wiki_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_wiki_overlay)
	UIKit.dim_background(_wiki_overlay, Color(0.03, 0.01, 0.08, 0.72))
	var compact := get_viewport().get_visible_rect().size.x < 620.0
	var panel := Cartoon.teach_panel(110.0 if compact else 150.0)
	panel.name = "AbilityWikiPanel"
	var slot := panel.get_node_or_null("TeachMargin") as MarginContainer
	if slot != null and compact:
		slot.add_theme_constant_override("margin_left", 26)
		slot.add_theme_constant_override("margin_right", 26)
		slot.add_theme_constant_override("margin_bottom", 24)
	var root := UIKit.vbox(8)
	var header := UIKit.hbox(8)
	header.layout_direction = Control.LAYOUT_DIRECTION_LTR
	header.add_child(UIKit.spacer())
	var close_btn := Cartoon.back_button(_close_ability_wiki, "close")
	header.add_child(close_btn)
	root.add_child(header)
	var scroll := preload("res://scripts/touch_scroll_container.gd").new()
	scroll.name = "AbilityWikiScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var body := UIKit.vbox(8)
	body.name = "AbilityWikiBody"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	body.add_child(Cartoon.wrapped_label(
		GameManager.t("ability_wiki_intro"),
		15 if compact else 17,
		Tokens.INK_SOFT
	))
	body.add_child(Cartoon.icon_label(GameManager.t("superpowers"), "target", 17 if compact else 19, Tokens.PURPLE_DARK, HORIZONTAL_ALIGNMENT_LEFT))
	for it in AbilitiesLib.ITEMS:
		var id := str(it["id"])
		var cd := AbilitiesLib.cooldown_of(id)
		var cd_text := str(int(round(cd))) if is_equal_approx(cd, roundf(cd)) else "%.1f" % cd
		var meta_key := "wiki_meta_hold_cd" if AbilitiesLib.hold_of(id) else "wiki_meta_tap_cd"
		body.add_child(_wiki_card(id, AbilitiesLib.desc_key_of(id), GameManager.t(meta_key) % cd_text))
	body.add_child(Cartoon.icon_label(GameManager.t("core_actions"), "gamepad", 17 if compact else 19, Tokens.PURPLE_DARK, HORIZONTAL_ALIGNMENT_LEFT))
	var core_desc := {
		"jump": "core_jump_desc",
		"punch": "core_punch_desc",
		"grab": "core_grab_desc",
		"dash": "core_dash_desc",
	}
	for action_def in AbilitiesLib.BASE_ACTIONS:
		var id := str(action_def["id"])
		var meta_key := "wiki_meta_tap_hold" if id in ["punch", "grab"] else "wiki_meta_tap"
		body.add_child(_wiki_card(id, str(core_desc.get(id, "")), GameManager.t(meta_key)))
	if slot != null:
		slot.add_child(root)
	else:
		panel.add_child(root)
	# Place the title inside the painted ribbon banner at the top of the
	# teaching panel, independent of the body margins and scroll content.
	# Ribbon is 20% taller and title is 20% larger per polish pass.
	var ribbon_title := Cartoon.title(GameManager.t("ability_wiki_title"), 31 if compact else 41)
	ribbon_title.name = "AbilityWikiTitle"
	ribbon_title.add_theme_color_override("font_color", Tokens.PURPLE_DARK)
	ribbon_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ribbon_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ribbon_title.anchor_left = 0.0
	ribbon_title.anchor_right = 1.0
	ribbon_title.anchor_top = 0.011
	ribbon_title.anchor_bottom = 0.239
	ribbon_title.offset_left = 0.0
	ribbon_title.offset_top = 0.0
	ribbon_title.offset_right = 0.0
	ribbon_title.offset_bottom = 0.0
	ribbon_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(ribbon_title)
	_wiki_overlay.add_child(UIKit.fullscreen_panel(panel))
	UIKit.add_fade_in(_wiki_overlay)


func _close_ability_wiki() -> void:
	if not is_instance_valid(_wiki_overlay):
		_wiki_overlay = null
		return
	var overlay := _wiki_overlay
	_wiki_overlay = null
	UIKit.dismiss_overlay(overlay)


func _wiki_card(id: String, desc_key: String, meta: String) -> PanelContainer:
	var card := Cartoon.panel(Color(1, 1, 1, 0.66), 14, 9, Tokens.PURPLE.darkened(0.2), 2, 0)
	card.name = "WikiCard_" + id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := UIKit.hbox(10)
	card.add_child(row)
	var icon_bg: Color = AbilitiesLib.color_of(id).darkened(0.08)
	var badge := PanelContainer.new()
	badge.name = "WikiIcon"
	badge.custom_minimum_size = Vector2(38, 38)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override("panel", Cartoon.stylebox(icon_bg, 12, Tokens.PURPLE_DARK, 2, 4))
	var glyph := Cartoon.icon_rect(AbilitiesLib.icon_of(id), 24, Color.WHITE)
	badge.add_child(glyph)
	row.add_child(badge)
	var col := UIKit.vbox(2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var name_lbl := Cartoon.label(GameManager.t(AbilitiesLib.key_of(id)), 17, Tokens.PURPLE_DARK, HORIZONTAL_ALIGNMENT_LEFT)
	name_lbl.name = "WikiName"
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(name_lbl)
	if desc_key != "":
		var desc_lbl := Cartoon.wrapped_label(GameManager.t(desc_key), 14, Tokens.INK)
		desc_lbl.name = "WikiDesc"
		col.add_child(desc_lbl)
	if meta != "":
		var meta_lbl := Cartoon.wrapped_label(meta, 12, Tokens.INK_SOFT)
		meta_lbl.name = "WikiMeta"
		col.add_child(meta_lbl)
	return card


## Save/Reset sit as a compact pair on the end edge (Save right-adjacent),
## and stack full-width only when the panel itself is too narrow for them:
## fixed widths pushed past a 480 px phone viewport.
func _apply_actions_layout(width: float) -> void:
	if _actions_row == null or _save_action == null or _reset_action == null:
		return
	var narrow := width < 640.0
	_actions_row.vertical = narrow
	if narrow:
		for action in [_save_action, _reset_action]:
			action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			action.custom_minimum_size = Vector2(0, 50)
		_save_action.add_theme_font_size_override("font_size", 20)
		_reset_action.add_theme_font_size_override("font_size", 16)
	else:
		for action in [_save_action, _reset_action]:
			action.size_flags_horizontal = Control.SIZE_SHRINK_END
			action.custom_minimum_size = Vector2(0, 52)
		_save_action.custom_minimum_size = Vector2(210, 52)
		_reset_action.custom_minimum_size = Vector2(300, 52)
		_save_action.add_theme_font_size_override("font_size", 22)
		_reset_action.add_theme_font_size_override("font_size", 18)
	Cartoon._sync_centered_content(_save_action)
	Cartoon._sync_centered_content(_reset_action)


func _on_viewport_resized() -> void:
	if _body_layout == null or _color_grid == null:
		return
	var width := get_viewport().get_visible_rect().size.x
	var compact := width < 1100.0
	_apply_actions_layout(width)
	_header_title.add_theme_font_size_override("font_size", 24 if width < 520.0 else 38)
	# The back affordance is a square icon chip: a wide pill only wasted header
	# room next to the wallet badge.
	_header_back.custom_minimum_size = Vector2(56, 56)
	_body_layout.vertical = compact
	_color_grid.columns = 2 if width < 520.0 else 4
	if _detail_grid != null:
		_detail_grid.columns = 2 if width < 520.0 else 4
	if _acc_grid != null:
		_acc_grid.columns = 3 if width < 520.0 else 4
	# Three columns on phones, five on wider panels; no horizontal scrolling.
	var tab_grid := find_child("CustomizeTabs", true, false) as GridContainer
	if tab_grid != null:
		tab_grid.columns = 3 if width < 700.0 else 5
	_apply_preview_size()
	_fit_body_height()
	if is_instance_valid(_ability_loadout):
		_refresh_abilities_tab()
	_refresh_custom_color_ui()
	_frame_preview_camera()


# The split body fills the frame on wide screens. In stacked (compact) mode the
# options panel must NOT keep its own scroll: the outer BodyScroll scrolls the
# whole page, otherwise Save/Reset are trapped inside a clipped inner scroll.
## Accessories tab needs the grid, not a huge preview: shrink the preview
## frame there and restore the full size on every other tab.
func _apply_preview_size() -> void:
	if _preview_frame == null or _preview_container == null or _body_layout == null:
		return
	var compact := _body_layout.vertical
	if compact:
		# A tall preview consumed the whole 600 px-high body and hid the tab
		# strip until the user scrolled. Keep the character visible, but leave
		# room for tabs and the first controls at every supported height.
		var view_h := get_viewport().get_visible_rect().size.y
		var full_h := 240.0
		if view_h < 520.0:
			full_h = 110.0
		elif view_h < 650.0:
			full_h = 140.0
		elif view_h < 760.0:
			full_h = 180.0
		var preview_h := maxf(90.0, full_h * 0.65) if _preview_small else full_h
		var stacked := Vector2(0, preview_h)
		_preview_frame.custom_minimum_size = stacked
		_preview_container.custom_minimum_size = stacked
	elif _preview_small:
		var small := Vector2(240, 0)
		_preview_frame.custom_minimum_size = small
		_preview_container.custom_minimum_size = small
	else:
		# The character is the point of this screen: give the preview column
		# more of the panel and shrink the options column beside it.
		var full := Vector2(360, 0)
		_preview_frame.custom_minimum_size = full
		_preview_container.custom_minimum_size = full


func _fit_body_height() -> void:
	if _body_layout == null or not is_instance_valid(_body_layout):
		return
	var compact := _body_layout.vertical
	var frame_height := _body_scroll.size.y if _body_scroll != null else 0.0
	_body_layout.custom_minimum_size.y = 0.0 if compact else maxf(frame_height, 0.0)
	if _right_scroll != null:
		if compact:
			_right_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			_right_scroll.custom_minimum_size.y = 0.0
		else:
			_right_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
			_right_scroll.custom_minimum_size.y = 300.0


func _build_preview_world(viewport: SubViewport) -> void:
	var world := Node3D.new()
	viewport.add_child(world)

	# --- Auto-framed camera ---------------------------------------------------
	# The preview world measures the real character bounds after the model is
	# built (_frame_preview_camera) and then places the camera so the whole body
	# including hat / antenna always fits with a comfortable margin.
	var cam := Camera3D.new()
	cam.name = "PreviewCamera"
	cam.fov = 38.0
	cam.near = 0.05
	cam.far = 60.0
	cam.position = Vector3(0, 1.22, 5.6)
	world.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0, 1.12, 0), Vector3.UP)
	cam.current = true
	_preview_cam = cam
	_preview_world = world

	# Three point lighting: warm key, cool fill, bright rim so the silhouette
	# (and the hat) always separates from the background.
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, 32, 0)
	key.light_energy = 0.86
	key.light_color = Color(1.0, 0.97, 0.9)
	world.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-12, -125, 0)
	fill.light_energy = 0.30
	fill.light_color = Color(0.72, 0.84, 1.0)
	world.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-62, 190, 0)
	rim.light_energy = 0.30
	rim.light_color = Color(1.0, 0.95, 0.75)
	world.add_child(rim)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.12, 0.30, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.82, 1.0)
	env.ambient_light_energy = 0.60
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = Scenery.COMFORT_EXPOSURE
	env.adjustment_enabled = true
	env.adjustment_brightness = Scenery.COMFORT_BRIGHTNESS
	env.adjustment_contrast = Scenery.COMFORT_CONTRAST
	env.adjustment_saturation = Scenery.COMFORT_SATURATION
	env_node.environment = env
	world.add_child(env_node)

	# Soft two-tone platform under the character (matches the arena art style).
	var disc := Scenery.mesh_instance(Scenery.cylinder(1.15, 1.25, 0.22, 40),
		Scenery.mat(Color(1.0, 0.66, 0.22), 0.62), Vector3(0, -0.11, 0))
	world.add_child(disc)
	var disc_edge := Scenery.mesh_instance(Scenery.cylinder(1.28, 1.32, 0.10, 40),
		Scenery.mat(Color(0.42, 0.20, 0.66), 0.7), Vector3(0, -0.26, 0))
	world.add_child(disc_edge)

	_preview_char = Node3D.new()
	_preview_char.set_script(VisualsScript)
	_preview_char.demo_mode = true
	_preview_char.demo_spin = true
	world.add_child(_preview_char)
	_preview_char.rotation.y = PI      # the character faces -Z, turn it toward the preview camera
	_preview_char.build(GameConstants.get_color(_selected_color), _detail_value())
	_preview_char.set_hat(_preview_hat_value())
	# NOTE: never scale the character here. _frame_preview_camera() measures the
	# real bounds, so a scaled-down model would make the camera sit far too close.
	_preview_char.scale = Vector3.ONE
	# Ability showcase effects live under their own root (outside the character
	# bounds used for camera framing) and rotate with the character to face the
	# camera, so local -Z points toward the viewer just like the model.
	_preview_fx_root = Node3D.new()
	_preview_fx_root.name = "PreviewFxRoot"
	_preview_fx_root.rotation.y = PI
	world.add_child(_preview_fx_root)
	_frame_preview_camera()


func _refresh_swatches() -> void:
	for c in _color_grid.get_children():
		c.queue_free()
	for i in GameConstants.color_count():
		var swatch := _color_swatch(GameConstants.get_color(i), i == _selected_color, func() -> void: _select_color(i), 52.0)
		swatch.name = "Color%d" % i
		if not SaveManager.is_color_unlocked(i):
			_lock_swatch(swatch)
			swatch.tooltip_text = GameManager.t("challenge_matches") % mini(SaveManager.matches_played, SaveManager.MATCH_COLOR_TARGET) if i == SaveManager.MATCH_COLOR else GameManager.t("challenge_win") % mini(SaveManager.rounds_won, 1)
		_color_grid.add_child(swatch)


## Colour names are painted in the selected hue, which can be nearly invisible
## on the purple sheet (bright red, mint). A dark ink outline keeps every name
## readable without losing the coloured label.
func _legible_color_name(label: Label) -> void:
	label.add_theme_color_override("font_outline_color", Cartoon.INK)
	label.add_theme_constant_override("outline_size", 5)


func _select_color(index: int) -> void:
	if not SaveManager.is_color_unlocked(index):
		return
	_selected_color = index
	_color_name.text = GameConstants.get_color_name(index)
	_color_name.add_theme_color_override("font_color", GameConstants.get_color(index))
	if _preview_char != null:
		_preview_char.set_color(GameConstants.get_color(index))
	_refresh_swatches()
	# Persist immediately: the picked colour must reach the next match, the
	# lobby and the next session even when the player leaves without Save.
	SaveManager.color_index = index
	SaveManager.save_profile()
	NetworkManager.update_local_info()


## Screws, gaps and seams colour: swatch 0 keeps the classic metal, the rest are
## the body colour presets (stored index = swatch - 1).
func _refresh_detail_swatches() -> void:
	for c in _detail_grid.get_children():
		c.queue_free()
	for i in GameConstants.detail_color_count():
		var stored := i - 1
		var col := _detail_value_for(stored)
		var swatch := _color_swatch(col, stored == _selected_detail, func() -> void: _select_detail(stored), 52.0)
		swatch.name = "Detail%d" % i
		if stored >= 0 and not SaveManager.is_color_unlocked(stored):
			_lock_swatch(swatch)
		_detail_grid.add_child(swatch)
	# Free-form custom colour slot (needs the 1000-coin picker unlock).
	var custom_swatch := _color_swatch(SaveManager.custom_detail_color, _selected_detail == GameConstants.CUSTOM_DETAIL_INDEX, func() -> void: _select_custom_detail(SaveManager.custom_detail_color), 52.0)
	custom_swatch.name = "DetailCustom"
	custom_swatch.tooltip_text = GameManager.t("custom_color")
	if not SaveManager.custom_color_unlocked:
		_lock_swatch(custom_swatch)
	_detail_grid.add_child(custom_swatch)


func _select_detail(index: int) -> void:
	if not GameConstants.is_detail_color_valid(index):
		return
	if index >= 0 and not SaveManager.is_color_unlocked(index):
		return
	_selected_detail = index
	_detail_name.text = _detail_color_name(index)
	_detail_name.add_theme_color_override("font_color", _detail_value_for(index))
	if _preview_char != null:
		_preview_char.set_detail_color(_detail_value_for(index))
	_refresh_detail_swatches()
	# Persist immediately, same as the body colour: no Save button needed for
	# the screws/gaps/accent colour to stick.
	SaveManager.detail_color_index = index
	SaveManager.save_profile()
	NetworkManager.update_local_info()


func _detail_value_for(index: int) -> Color:
	return SaveManager.custom_detail_color if index == GameConstants.CUSTOM_DETAIL_INDEX else GameConstants.get_detail_color(index)


func _detail_value() -> Color:
	return _detail_value_for(_selected_detail)


func _refresh_custom_color_ui() -> void:
	if _custom_color_btn != null:
		_custom_color_btn.visible = not SaveManager.custom_color_unlocked
		_custom_color_btn.text = GameManager.t("custom_color_unlock") % SaveManager.CUSTOM_COLOR_COST
		var unlock_font := 16 if get_viewport().get_visible_rect().size.x < 700.0 else 18
		_custom_color_btn.add_theme_font_size_override("font_size", unlock_font)
		Cartoon._sync_centered_content(_custom_color_btn)
	if _color_picker_btn != null:
		_color_picker_btn.visible = SaveManager.custom_color_unlocked
		_color_picker_btn.color = SaveManager.custom_detail_color


func _on_custom_color_unlock() -> void:
	var err := SaveManager.buy_custom_color()
	if err == "need_coins":
		GameManager.toast(GameManager.t("need_coins"))
		_refresh_coins()
		return
	_selected_detail = GameConstants.CUSTOM_DETAIL_INDEX
	_detail_name.text = _detail_color_name(_selected_detail)
	_detail_name.add_theme_color_override("font_color", SaveManager.custom_detail_color)
	if _preview_char != null:
		_preview_char.set_detail_color(SaveManager.custom_detail_color)
	NetworkManager.update_local_info()
	_refresh_custom_color_ui()
	_refresh_detail_swatches()
	_refresh_coins()
	GameManager.toast(GameManager.t("saved"))


func _select_custom_detail(c: Color) -> void:
	if not SaveManager.custom_color_unlocked:
		return
	_selected_detail = GameConstants.CUSTOM_DETAIL_INDEX
	_detail_name.text = _detail_color_name(_selected_detail)
	_detail_name.add_theme_color_override("font_color", SaveManager.custom_detail_color)
	if _preview_char != null:
		_preview_char.set_detail_color(SaveManager.custom_detail_color)
	_refresh_detail_swatches()


func _on_custom_color_changed(c: Color) -> void:
	if not SaveManager.custom_color_unlocked:
		return
	_selected_detail = GameConstants.CUSTOM_DETAIL_INDEX
	_detail_name.text = _detail_color_name(_selected_detail)
	_detail_name.add_theme_color_override("font_color", c)
	if _preview_char != null:
		_preview_char.set_detail_color(c)
	SaveManager.set_custom_detail_color(c)
	NetworkManager.update_local_info()
	_refresh_detail_swatches()


func _detail_color_name(index: int) -> String:
	return GameManager.t("detail_metal") if index < 0 else (GameManager.t("custom_color") if index == GameConstants.CUSTOM_DETAIL_INDEX else GameConstants.get_color_name(index))


func _on_name_changed(new_text: String) -> void:
	if new_text.strip_edges().is_empty():
		_error_label.text = GameManager.t("empty_name_hint")
	else:
		_error_label.text = ""


func _refresh_coins() -> void:
	_refresh_custom_color_ui()
	if _wallet_badge != null and is_instance_valid(_wallet_badge):
		_wallet_badge.set_value(SaveManager.coins)
	var cost := SaveManager.name_change_cost()
	_name_cost_label.text = GameManager.t("name_first_free") if cost == 0 else GameManager.t("name_cost") % cost


func _refresh_shop() -> void:
	_refresh_coins()
	for c in _acc_grid.get_children():
		c.queue_free()
	# The collection is a picture wall: every entry shows the hat itself, with
	# a small price / owned / equipped badge instead of a long text row. The
	# grid is capped so the tiles stay square on a wide panel.
	_acc_grid.columns = 4 if get_viewport().get_visible_rect().size.x >= 520.0 else 3
	var none_tile := Cartoon.accessory_tile(
		"hat_none",
		GameManager.t("acc_none"),
		"",
		"",
		_acc_selected == "",
		_acc_equipped_ids.is_empty(),
		func() -> void: _select_acc("")
	)
	none_tile.name = "Acc_none"
	_acc_grid.add_child(none_tile)
	for it in AccessoriesLib.ITEMS:
		var id := str(it["id"])
		var owned := SaveManager.owned_hats.has(id)
		var equipped := _acc_equipped_ids.has(id)
		var badge_icon := "crown" if equipped else ("check" if owned else "coin")
		var badge_text := "" if owned else str(int(it["price"]))
		var b := Cartoon.accessory_tile(
			"hat_" + id,
			GameManager.t(str(it["key"])),
			badge_icon,
			badge_text,
			_acc_selected == id,
			owned,
			func() -> void: _select_acc(id)
		)
		b.name = "Acc_" + id
		_acc_grid.add_child(b)
	_refresh_acc_action()


func _refresh_acc_action() -> void:
	if _acc_selected == "":
		_acc_info.text = _equipped_summary()
		_acc_action.visible = not _acc_equipped_ids.is_empty()
		_acc_action.text = GameManager.t("acc_unequip")
		Cartoon.set_icon(_acc_action, "close")
		return
	_acc_action.visible = true
	if SaveManager.owned_hats.has(_acc_selected):
		_acc_info.text = GameManager.t(AccessoriesLib.key_of(_acc_selected))
		if _acc_equipped_ids.has(_acc_selected):
			_acc_action.text = GameManager.t("acc_equipped")
		elif _acc_equipped_ids.size() >= 2:
			# Both accessory slots are taken: say so instead of silently failing.
			_acc_action.text = GameManager.t("acc_slot_full")
		else:
			_acc_action.text = GameManager.t("acc_equip")
		Cartoon.set_icon(_acc_action, "check")
	else:
		var price := AccessoriesLib.price_of(_acc_selected)
		_acc_info.text = "%s - %d %s" % [GameManager.t(AccessoriesLib.key_of(_acc_selected)), price, GameManager.t("coins")]
		_acc_action.text = GameManager.t("acc_buy") % price
		Cartoon.set_icon(_acc_action, "coin")


## Names of everything currently worn, shown while browsing the "None" option.
func _equipped_summary() -> String:
	if _acc_equipped_ids.is_empty():
		return ""
	var names: Array = []
	for id in _acc_equipped_ids:
		names.append(GameManager.t(AccessoriesLib.key_of(str(id))))
	return "%s: %s" % [GameManager.t("acc_equipped"), ", ".join(names)]


## The preview wears the full equipped set while browsing what is already on,
## or the selected piece alone when trying something new.
func _preview_hat_value() -> String:
	if _acc_selected != "" and _acc_equipped_ids.has(_acc_selected):
		return SaveManager.equipped_hat
	return _acc_selected


func _select_acc(id: String) -> void:
	_acc_selected = id
	if _preview_char != null:
		_preview_char.set_hat(_preview_hat_value())
		_frame_preview_camera()
	_refresh_shop()


func _on_acc_action() -> void:
	if _acc_selected == "":
		_acc_equipped_ids = []
		SaveManager.equip_hat("")
	elif SaveManager.owned_hats.has(_acc_selected):
		var result := SaveManager.toggle_hat(_acc_selected)
		if result == "full":
			GameManager.toast(GameManager.t("acc_slot_full"))
		_acc_equipped_ids = SaveManager.equipped_ids()
	else:
		var err := SaveManager.buy_hat(_acc_selected)
		if err == "need_coins":
			GameManager.toast(GameManager.t("need_coins"))
		elif err == "":
			var result := SaveManager.toggle_hat(_acc_selected)
			if result == "full":
				GameManager.toast(GameManager.t("acc_slot_full"))
			_acc_equipped_ids = SaveManager.equipped_ids()
			GameManager.toast(GameManager.t("acc_bought"))
	NetworkManager.update_local_info()
	_refresh_shop()
	if _preview_char != null:
		_preview_char.set_hat(_preview_hat_value())
		_frame_preview_camera()


func _save() -> void:
	var err := SaveManager.set_profile(_name_edit.text, _selected_color, _selected_detail)
	if err == "need_coins":
		_error_label.text = GameManager.t("need_coins_name") % SaveManager.NAME_CHANGE_COST
		_name_edit.text = SaveManager.player_name
		_refresh_coins()
		return
	_name_edit.text = SaveManager.player_name
	NetworkManager.update_local_info()
	GameManager.toast(GameManager.t("saved"))
	_close()


func _reset() -> void:
	_close_ability_wiki()
	_stop_preview_showcase()
	SaveManager.reset_defaults()
	_selected_color = SaveManager.color_index
	_selected_detail = SaveManager.detail_color_index
	_name_edit.text = SaveManager.player_name
	_acc_equipped_ids = SaveManager.equipped_ids()
	_select_acc("")
	_select_color(_selected_color)
	_select_detail(_selected_detail)
	NetworkManager.update_local_info()
	GameManager.toast(GameManager.t("saved"))


func _close() -> void:
	_close_ability_wiki()
	_stop_preview_showcase(false)
	closed.emit()


# --- Local UI builder (formerly in UIKit) ---

## Locked colours show a padlock instead of a tiny "LOCKED" word (readable in any language).
func _lock_swatch(swatch: Button) -> void:
	swatch.disabled = true
	swatch.text = ""
	swatch.icon = Cartoon.icon("lock")
	swatch.expand_icon = true
	swatch.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	swatch.add_theme_constant_override("icon_max_width", 26)
	swatch.add_theme_constant_override("icon_max_height", 26)
	for color_name in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_disabled_color"]:
		swatch.add_theme_color_override(color_name, Color(1, 1, 1, 0.9))
	swatch.tooltip_text = GameManager.t("color_locked_short")
	swatch.accessibility_name = GameManager.t("color_locked_short")


func _color_swatch(color: Color, selected: bool, on_pressed: Callable, size: float) -> Button:
	var b := Button.new()
	# Enforce minimum touch target (56dp comfortable size)
	var target_min := MobileUX.min_touch_size(true)
	var final_size := maxf(size, target_min)
	b.custom_minimum_size = Vector2(final_size, final_size)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.flat = false
	b.focus_mode = Control.FOCUS_NONE
	var sb_normal := Cartoon.stylebox(color, int(final_size * 0.33), Cartoon.PURPLE_DARK, 0, 0, 4)
	var sb_hover := Cartoon.stylebox(color.lightened(0.15), int(final_size * 0.33), Cartoon.YELLOW, 3, 0, 4)
	var sb_pressed := Cartoon.stylebox(color.darkened(0.1), int(final_size * 0.33), Cartoon.YELLOW, 3, 0, 4)
	b.add_theme_stylebox_override("normal", sb_normal)
	b.add_theme_stylebox_override("hover", sb_hover)
	b.add_theme_stylebox_override("pressed", sb_pressed)
	b.add_theme_stylebox_override("disabled", Cartoon.stylebox(Color(1, 1, 1, 0.1), int(final_size * 0.33), Color(0, 0, 0, 0), 0, 0))
	if selected:
		var sb_sel := Cartoon.stylebox(color, int(final_size * 0.33), Cartoon.YELLOW, 4, 0, 4)
		b.add_theme_stylebox_override("normal", sb_sel)
	b.pressed.connect(func() -> void:
		MobileUX.haptic_selection()
		on_pressed.call()
	)
	return b



## Customize tabs use the painted button artwork from assets/ui/menu:
## yellow for the active tab, gray for inactive tabs. Font and clipping stay
## compact so all five labels fit on one row.
func _apply_custom_tab_style(b: Button, active: bool, font_size := 16) -> void:
	Cartoon._style_button(b, Cartoon.STYLE_PRIMARY if active else Cartoon.STYLE_NORMAL, false)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	b.add_theme_constant_override("outline_size", 0)
	b.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	b.add_theme_constant_override("shadow_offset_x", 0)
	b.add_theme_constant_override("shadow_offset_y", 0)
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.custom_minimum_size.x = minf(b.custom_minimum_size.x, 72.0)
	Cartoon._cap_button_font(b)


## Measures the real character bounds and places the camera so the WHOLE model
## (feet, body, head, hat and antenna) fits inside the preview with margin.
## Called after every build / hat change, because a big hat makes it taller.
func _frame_preview_camera() -> void:
	if _preview_cam == null or _preview_char == null or _preview_world == null:
		return
	# Give the visual tree one frame to register its meshes.
	await get_tree().process_frame
	if not is_instance_valid(_preview_char) or not is_instance_valid(_preview_cam):
		return

	var aabb := _character_aabb()
	# If the meshes are not registered yet (or the model is still loading), use a
	# safe default framing instead of guessing a tiny distance.
	if aabb.size.y <= 0.5:
		_preview_cam.position = Vector3(0.0, 1.55, 7.0)
		_preview_cam.look_at_from_position(_preview_cam.position, Vector3(0.0, 1.05, 0.0), Vector3.UP)
		return

	var top := aabb.position.y + aabb.size.y
	var bottom := aabb.position.y
	var centre_y := (top + bottom) * 0.5
	var height := top - bottom

	# Fit vertically: required distance = half-height / tan(fov/2), plus margin.
	var half_fov := deg_to_rad(_preview_cam.fov) * 0.5
	var want_h := height * 0.5 / maxf(0.05, tan(half_fov))
	# Fit horizontally too, so wide hats never clip on the sides.
	var aspect := 1.0
	if _preview_container != null and _preview_container.size.y > 1.0:
		aspect = maxf(0.4, _preview_container.size.x / _preview_container.size.y)
	var want_w := (aabb.size.x * 0.5) / maxf(0.05, tan(half_fov) * aspect)
	# Pull the camera well back so the full model (including tall accessories)
	# is always visible inside the preview frame.
	var dist := maxf(maxf(want_h, want_w) * 1.7, 4.8)

	_preview_cam.position = Vector3(0.0, centre_y + height * 0.18, dist)
	_preview_cam.look_at_from_position(
		_preview_cam.position,
		Vector3(0.0, centre_y - height * 0.06, 0.0),
		Vector3.UP
	)


## Combined AABB of every visible mesh under the preview character.
func _character_aabb() -> AABB:
	var result := AABB()
	var first := true
	for child in _preview_char.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var box := mi.global_transform * mi.get_aabb()
		if first:
			result = box
			first = false
		else:
			result = result.merge(box)
	return result

# --- Ability preview showcase -------------------------------------------------
# Equipping an action in the Abilities tab plays it once on the preview model
# (pose + readable effect) before the turntable starts spinning again. All
# sequencing uses SceneTreeTimer callbacks bound to this menu, so closing or
# switching tabs cleanly cancels any pending steps.

func _play_ability_preview(action_id: String) -> void:
	if _preview_char == null or not is_instance_valid(_preview_char):
		return
	if not AbilitiesLib.action_ids().has(action_id):
		return
	_stop_preview_showcase(false)
	_preview_showcase_active = true
	_spin_resume = 0.0
	# Face the camera while the ability plays so the pose is readable.
	_preview_char.demo_spin = false
	_preview_char.rotation.y = PI
	_preview_char.position = Vector3.ZERO
	_preview_showcase_token += 1
	var token := _preview_showcase_token
	match action_id:
		"ground_hit":
			_preview_ground_hit_action(token)
		"fly":
			_preview_fly_action(token)
		"barrier":
			_preview_barrier_action(token)
		"vortex":
			_preview_vortex_action(token)
		"surge":
			_preview_surge_action(token)
		"jump":
			_preview_jump_action(token)
		"punch":
			_preview_punch_action(token)
		"grab":
			_preview_grab_action(token)
		"dash":
			_preview_dash_action(token)
		_:
			_stop_preview_showcase()


func _stop_preview_showcase(resume_spin := true) -> void:
	_preview_showcase_token += 1
	var was_active := _preview_showcase_active
	_preview_showcase_active = false
	_clear_preview_fx()
	if _preview_char != null and is_instance_valid(_preview_char):
		_preview_char.position = Vector3.ZERO
		if was_active:
			_reset_preview_pose()
		if resume_spin and not _preview_dragging:
			_spin_resume = 0.6


func _finish_preview_showcase(token: int) -> void:
	if token != _preview_showcase_token or not _preview_showcase_active:
		return
	_preview_showcase_active = false
	_clear_preview_fx()
	if _preview_char != null and is_instance_valid(_preview_char):
		_preview_char.position = Vector3.ZERO
		_reset_preview_pose()
		if not _preview_dragging:
			_spin_resume = 0.6


func _reset_preview_pose() -> void:
	if _preview_char == null or not is_instance_valid(_preview_char):
		return
	if _preview_char.has_method("play_ability"):
		_preview_char.call("play_ability", "fly", "off")
		_preview_char.call("play_ability", "barrier", "off")
		_preview_char.call("play_ability", "surge", "off")
		_preview_char.call("play_ability", "ground_hit", "cancel")
		_preview_char.call("play_ability", "vortex", "")
	var anim = _preview_char.get("animator")
	if anim != null:
		anim.set("in_dash", false)
		anim.set("in_ability_fly", false)
		if anim.has_method("clear_ability_action"):
			anim.call("clear_ability_action")


func _clear_preview_fx() -> void:
	if _preview_showcase_tween != null and _preview_showcase_tween.is_valid():
		_preview_showcase_tween.kill()
	_preview_showcase_tween = null
	if _preview_fx_root != null and is_instance_valid(_preview_fx_root):
		for child in _preview_fx_root.get_children():
			_preview_fx_root.remove_child(child)
			child.queue_free()


func _new_preview_tween() -> Tween:
	if _preview_showcase_tween != null and _preview_showcase_tween.is_valid():
		_preview_showcase_tween.kill()
	_preview_showcase_tween = create_tween()
	return _preview_showcase_tween


func _run_preview_sequence(token: int, steps: Array, index := 0) -> void:
	if token != _preview_showcase_token or not _preview_showcase_active:
		return
	if index >= steps.size():
		_finish_preview_showcase(token)
		return
	var delay: float = float(steps[index][0])
	var action: Callable = steps[index][1]
	if delay <= 0.0:
		action.call()
		_run_preview_sequence(token, steps, index + 1)
		return
	var timer := get_tree().create_timer(delay)
	timer.timeout.connect(_on_preview_sequence_step.bind(token, steps, index + 1, action))


func _on_preview_sequence_step(token: int, steps: Array, next_index: int, action: Callable) -> void:
	if token != _preview_showcase_token or not _preview_showcase_active:
		return
	action.call()
	_run_preview_sequence(token, steps, next_index)


func _preview_fx_material(color: Color, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.roughness = 0.4
	m.metallic = 0.0
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _spawn_preview_ring(color: Color, radius: float, y: float, duration: float,
		start_scale := 0.25, alpha := 0.85, thickness := 0.16) -> MeshInstance3D:
	if _preview_fx_root == null or not is_instance_valid(_preview_fx_root):
		return null
	var inner := maxf(0.05, radius - thickness)
	var mat := _preview_fx_material(color, alpha)
	var mi := Scenery.mesh_instance(Scenery.torus(inner, radius, 36, 6), mat, Vector3(0.0, y, 0.0), false)
	mi.scale = Vector3.ONE * start_scale
	_preview_fx_root.add_child(mi)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)
	return mi


func _spawn_preview_spin_ring(color: Color, radius: float, y: float, tilt: float,
		spin_time: float, direction := 1.0) -> MeshInstance3D:
	if _preview_fx_root == null or not is_instance_valid(_preview_fx_root):
		return null
	var mat := _preview_fx_material(color, 0.85)
	var mi := Scenery.mesh_instance(Scenery.torus(radius * 0.78, radius, 36, 6), mat, Vector3(0.0, y, 0.0), false)
	mi.rotation = Vector3(tilt, 0.0, tilt * 0.6)
	_preview_fx_root.add_child(mi)
	var tw := mi.create_tween().set_loops()
	tw.tween_property(mi, "rotation:y", TAU * direction, maxf(0.05, spin_time)).as_relative()
	return mi


func _spawn_preview_surge_ring(color: Color) -> MeshInstance3D:
	if _preview_fx_root == null or not is_instance_valid(_preview_fx_root):
		return null
	var mat := _preview_fx_material(color, 0.72)
	var mi := Scenery.mesh_instance(Scenery.torus(0.52, 0.76, 28, 6), mat, Vector3(0.0, 1.0, 0.0), false)
	mi.rotation.x = 0.35
	_preview_fx_root.add_child(mi)
	var tw := mi.create_tween().set_loops()
	tw.tween_property(mi, "rotation:y", TAU, 0.55).as_relative()
	var pulse := mi.create_tween().set_loops(3)
	pulse.tween_property(mi, "scale", Vector3.ONE * 1.06, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pulse.tween_property(mi, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return mi


func _spawn_preview_shield(color: Color) -> MeshInstance3D:
	if _preview_fx_root == null or not is_instance_valid(_preview_fx_root):
		return null
	var shell := CapsuleMesh.new()
	shell.radius = 0.52
	shell.height = 1.90
	shell.radial_segments = 20
	shell.rings = 10
	var mat := ShaderMaterial.new()
	mat.shader = SHIELD_SHADER
	mat.set_shader_parameter("glow_color", Color(color.r, color.g, color.b, 0.55))
	mat.set_shader_parameter("pulse_speed", 5.0)
	mat.set_shader_parameter("pulse_amount", 0.35)
	mat.set_shader_parameter("rim_power", 5.0)
	mat.set_shader_parameter("emission_strength", 4.0)
	var mi := MeshInstance3D.new()
	mi.name = "PreviewBarrierShell"
	mi.mesh = shell
	mi.material_override = mat
	mi.position = Vector3(0.0, 0.96, 0.0)
	var full := Vector3(1.22, 1.04, 0.86)
	mi.scale = full * 0.4
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview_fx_root.add_child(mi)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", full, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return mi


func _spawn_preview_fly_prop() -> Node3D:
	if _preview_fx_root == null or not is_instance_valid(_preview_fx_root):
		return null
	var prop := Node3D.new()
	prop.name = "PreviewFlyExtinguisher"
	var red := _preview_fx_material(Color(0.9, 0.16, 0.14))
	var metal := _preview_fx_material(Color(0.68, 0.71, 0.76))
	var dark := _preview_fx_material(Color(0.12, 0.12, 0.16))
	prop.add_child(Scenery.mesh_instance(Scenery.cylinder(0.105, 0.12, 0.42, 10), red, Vector3.ZERO, false))
	prop.add_child(Scenery.mesh_instance(Scenery.cylinder(0.115, 0.115, 0.08, 10), metal, Vector3(0, 0.02, 0), false))
	prop.add_child(Scenery.mesh_instance(Scenery.cylinder(0.035, 0.06, 0.12, 8), metal, Vector3(0, 0.27, 0), false))
	prop.add_child(Scenery.mesh_instance(Scenery.box(Vector3(0.16, 0.045, 0.07)), dark, Vector3(0, 0.22, 0.08), false))
	prop.add_child(Scenery.mesh_instance(Scenery.cylinder(0.022, 0.07, 0.18, 8), dark, Vector3(0, -0.29, 0), false))
	var jet := Scenery.mesh_instance(Scenery.cylinder(0.035, 0.18, 0.55, 12),
		_preview_fx_material(Color(0.65, 0.92, 1.0), 0.55), Vector3(0, -0.68, 0), false)
	prop.add_child(jet)
	var jet_tw := jet.create_tween().set_loops()
	jet_tw.tween_property(jet, "scale", Vector3(1.25, 0.86, 1.25), 0.20).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	jet_tw.tween_property(jet, "scale", Vector3(0.88, 1.12, 0.88), 0.20).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# Extinguisher 50% further out so it clears the character body.
	prop.position = Vector3(0.0, 1.06, -0.51)
	prop.rotation = Vector3(-0.10, 0.0, 0.0)
	_preview_fx_root.add_child(prop)
	return prop


func _preview_ground_hit_action(token: int) -> void:
	var v := _preview_char
	var col := AbilitiesLib.color_of("ground_hit")
	v.call("play_ability", "ground_hit", "start")
	_spawn_preview_ring(col, 0.95, 0.06, 0.30, 0.35, 0.75, 0.12)
	var tw := _new_preview_tween()
	tw.tween_property(v, "position:y", 0.85, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(v, "position:y", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var on_slam := func() -> void:
		v.call("play_ability", "ground_hit", "slam")
	var on_impact := func() -> void:
		v.call("play_ability", "ground_hit", "impact")
		_spawn_preview_ring(col, 2.2, 0.08, 0.55, 0.20, 0.90, 0.22)
		_spawn_preview_ring(Color(1.0, 0.58, 0.28), 1.6, 0.12, 0.42, 0.25, 0.85, 0.14)
	var hold := func() -> void: pass
	_run_preview_sequence(token, [[0.32, on_slam], [0.14, on_impact], [0.68, hold]])


func _preview_fly_action(token: int) -> void:
	var v := _preview_char
	v.call("play_ability", "fly", "on")
	var prop := _spawn_preview_fly_prop()
	const LIFT := 0.55
	var tw := _new_preview_tween()
	tw.set_parallel(true)
	tw.tween_property(v, "position:y", LIFT, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if prop != null:
		tw.tween_property(prop, "position:y", 1.06 + LIFT, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var sway := prop.create_tween().set_loops()
		sway.tween_property(prop, "rotation:z", 0.10, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		sway.tween_property(prop, "rotation:z", -0.10, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var on_land := func() -> void:
		v.call("play_ability", "fly", "off")
		var back := _new_preview_tween()
		back.set_parallel(true)
		back.tween_property(v, "position:y", 0.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		if prop != null and is_instance_valid(prop):
			back.tween_property(prop, "position:y", 1.06, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var hold := func() -> void: pass
	_run_preview_sequence(token, [[1.25, on_land], [0.28, hold]])


func _preview_barrier_action(token: int) -> void:
	var v := _preview_char
	var col := AbilitiesLib.color_of("barrier")
	v.call("play_ability", "barrier", "on")
	var shell := _spawn_preview_shield(col)
	_spawn_preview_ring(col, 1.15, 0.10, 0.35, 0.45, 0.75, 0.12)
	var on_break := func() -> void:
		v.call("play_ability", "barrier", "break")
		if shell != null and is_instance_valid(shell):
			shell.visible = false
		_spawn_preview_ring(Color(0.75, 1.0, 0.9), 1.55, 0.10, 0.38, 0.35, 0.90, 0.12)
		_spawn_preview_ring(col, 1.25, 0.75, 0.32, 0.30, 0.70, 0.10)
	var hold := func() -> void: pass
	_run_preview_sequence(token, [[1.45, on_break], [0.42, hold]])


func _preview_vortex_action(token: int) -> void:
	var v := _preview_char
	var col := AbilitiesLib.color_of("vortex")
	v.call("play_ability", "vortex", "cast")
	_spawn_preview_ring(col, 2.0, 0.08, 0.5, 0.20, 0.80, 0.18)
	_spawn_preview_spin_ring(col, 0.95, 0.72, 0.22, 0.50, 1.0)
	_spawn_preview_spin_ring(col.lightened(0.18), 0.76, 1.08, 0.26, 0.45, -1.0)
	var hold := func() -> void: pass
	_run_preview_sequence(token, [[0.95, hold]])


func _preview_surge_action(token: int) -> void:
	var v := _preview_char
	var col := AbilitiesLib.color_of("surge")
	v.call("play_ability", "surge", "on")
	_spawn_preview_ring(col, 1.85, 0.08, 0.45, 0.30, 0.75, 0.16)
	_spawn_preview_surge_ring(col)
	var on_end := func() -> void:
		v.call("play_ability", "surge", "off")
		_spawn_preview_ring(col, 1.45, 0.75, 0.32, 0.30, 0.70, 0.12)
	var hold := func() -> void: pass
	_run_preview_sequence(token, [[1.25, on_end], [0.36, hold]])


func _preview_jump_action(token: int) -> void:
	var v := _preview_char
	v.call("play_jump", false)
	var tw := _new_preview_tween()
	tw.tween_property(v, "position:y", 0.55, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(v, "position:y", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var hold := func() -> void: pass
	_run_preview_sequence(token, [[0.55, hold]])


func _preview_punch_action(token: int) -> void:
	_preview_char.call("play_punch")
	var hold := func() -> void: pass
	_run_preview_sequence(token, [[0.55, hold]])


func _preview_grab_action(token: int) -> void:
	_preview_char.call("play_grab")
	var hold := func() -> void: pass
	_run_preview_sequence(token, [[0.60, hold]])


func _preview_dash_action(token: int) -> void:
	var v := _preview_char
	var anim = v.get("animator")
	if anim != null:
		anim.set("in_dash", true)
	var tw := _new_preview_tween()
	tw.tween_property(v, "position:z", 0.85, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var on_back := func() -> void:
		if anim != null:
			anim.set("in_dash", false)
		var back := _new_preview_tween()
		back.tween_property(v, "position:z", 0.0, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	var hold := func() -> void: pass
	_run_preview_sequence(token, [[0.20, on_back], [0.24, hold]])


## The player can spin the preview character with touch or mouse drag.
## The auto-spin pauses while dragging and resumes 1.5s after the last touch.
func _on_preview_gui_input(event: InputEvent) -> void:
	if _preview_char == null:
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_preview_dragging = mb.pressed
		if mb.pressed:
			_preview_char.demo_spin = false
		else:
			_spin_resume = 1.5
	var st := event as InputEventScreenTouch
	if st != null:
		_preview_dragging = st.pressed
		if st.pressed:
			_preview_char.demo_spin = false
		else:
			_spin_resume = 1.5
	var sg := event as InputEventScreenDrag
	if sg != null:
		_preview_char.rotation.y -= sg.relative.x * 0.012
		return
	var md := event as InputEventMouseMotion
	if md != null and _preview_dragging:
		_preview_char.rotation.y -= md.relative.x * 0.012


func _process(delta: float) -> void:
	if _preview_char == null or _preview_dragging or _preview_showcase_active:
		return
	if _spin_resume > 0.0:
		_spin_resume -= delta
		if _spin_resume <= 0.0:
			_preview_char.demo_spin = true
			_spin_resume = 0.0


func _deferred_adjust_keyboard() -> void:
	MobileUX.adjust_for_keyboard(_right_scroll, get_viewport())


func _deferred_restore_scroll_margin() -> void:
	_right_scroll.add_theme_constant_override("margin_bottom", 16)
