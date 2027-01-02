extends RefCounted
## Code-built UI toolkit. All menus are assembled from these helpers so the
## project needs no texture assets and every button behaves consistently
## (press animation, click sound, large touch targets, optional custom font).
## Usage: const UIKit := preload("res://scripts/ui_kit.gd")

const MobileUX := preload("res://scripts/mobile_ux.gd")
const Cartoon := preload("res://scripts/cartoon_ui.gd")

const STYLE_NORMAL := 0
const STYLE_PRIMARY := 1
const STYLE_DANGER := 2
const STYLE_GHOST := 3

const COLOR_PRIMARY := Color(1.0, 0.82, 0.15)
const COLOR_DANGER := Color(1.0, 0.38, 0.55)
const COLOR_PANEL := Color(0.08, 0.1, 0.26, 0.78)
const COLOR_DIM := Color(0.03, 0.05, 0.15, 0.6)
const COLOR_TEXT_DARK := Color(0.12, 0.08, 0.25)

const FONT_PATH := "res://assets/fonts/game_font.tres"


static func get_theme() -> Theme:
	if GameManager.ui_theme == null:
		GameManager.ui_theme = _build_theme()
	return GameManager.ui_theme


static func stylebox(bg: Color, radius := 18, border := Color(0, 0, 0, 0), border_width := 0, margin := 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border_width)
	sb.border_color = border
	sb.set_content_margin_all(margin)
	sb.anti_aliasing = true
	return sb


static func _build_theme() -> Theme:
	var th := Theme.new()
	if ResourceLoader.exists(FONT_PATH):
		var f = load(FONT_PATH)
		if f is Font:
			th.default_font = f
	th.default_font_size = 22

	th.set_stylebox("normal", "Button", stylebox(Color(1, 1, 1, 0.16), 18, Color(1, 1, 1, 0.35), 2, 14))
	th.set_stylebox("hover", "Button", stylebox(Color(1, 1, 1, 0.26), 18, Color(1, 1, 1, 0.65), 2, 14))
	th.set_stylebox("pressed", "Button", stylebox(Color(1, 1, 1, 0.1), 18, Color(1, 1, 1, 0.5), 2, 14))
	th.set_stylebox("focus", "Button", stylebox(Color(0, 0, 0, 0), 18, Color(1, 0.9, 0.3, 0.9), 3, 14))
	th.set_stylebox("disabled", "Button", stylebox(Color(1, 1, 1, 0.06), 18, Color(1, 1, 1, 0.15), 2, 14))
	th.set_color("font_color", "Button", Color.WHITE)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", Color(1, 1, 1, 0.85))
	th.set_color("font_focus_color", "Button", Color.WHITE)
	th.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.45))
	th.set_font_size("font_size", "Button", 24)

	th.set_color("font_color", "Label", Color.WHITE)
	th.set_font_size("font_size", "Label", 22)

	th.set_stylebox("normal", "LineEdit", stylebox(Color(0, 0, 0, 0.35), 12, Color(1, 1, 1, 0.4), 2, 10))
	th.set_stylebox("focus", "LineEdit", stylebox(Color(0, 0, 0, 0.45), 12, Color(1, 0.9, 0.3, 0.9), 2, 10))
	th.set_color("font_color", "LineEdit", Color.WHITE)
	th.set_color("font_placeholder_color", "LineEdit", Color(1, 1, 1, 0.45))
	th.set_font_size("font_size", "LineEdit", 24)

	th.set_stylebox("panel", "PanelContainer", stylebox(COLOR_PANEL, 24, Color(1, 1, 1, 0.22), 2, 18))

	th.set_stylebox("slider", "HSlider", stylebox(Color(1, 1, 1, 0.25), 8, Color(0, 0, 0, 0), 0, 0))
	th.set_stylebox("grabber_area", "HSlider", stylebox(COLOR_PRIMARY, 8, Color(0, 0, 0, 0), 0, 0))
	th.set_stylebox("grabber_area_highlight", "HSlider", stylebox(COLOR_PRIMARY.lightened(0.2), 8, Color(0, 0, 0, 0), 0, 0))

	th.set_font_size("font_size", "CheckButton", 21)
	th.set_color("font_color", "CheckButton", Color.WHITE)
	th.set_font_size("font_size", "OptionButton", 22)
	th.set_font_size("font_size", "PopupMenu", 22)
	return th


# ---------------------------------------------------------------------------
# Widgets

static func button(text: String, on_pressed: Callable = Callable(), style := STYLE_NORMAL, min_size := Vector2(280, 64)) -> Button:
	var b := Button.new()
	b.text = text
	# Enforce minimum comfortable touch target (56dp) on mobile
	var target_min := MobileUX.min_touch_size(true)
	b.custom_minimum_size = Vector2(maxf(min_size.x, target_min), maxf(min_size.y, target_min))
	b.focus_mode = Control.FOCUS_NONE if SettingsManager.is_mobile() else Control.FOCUS_ALL
	b.theme = get_theme()
	match style:
		STYLE_PRIMARY:
			b.add_theme_stylebox_override("normal", stylebox(COLOR_PRIMARY, 18, Color(1, 1, 1, 0.8), 2, 14))
			b.add_theme_stylebox_override("hover", stylebox(COLOR_PRIMARY.lightened(0.15), 18, Color.WHITE, 2, 14))
			b.add_theme_stylebox_override("pressed", stylebox(COLOR_PRIMARY.darkened(0.12), 18, Color.WHITE, 2, 14))
			b.add_theme_color_override("font_color", COLOR_TEXT_DARK)
			b.add_theme_color_override("font_hover_color", COLOR_TEXT_DARK)
			b.add_theme_color_override("font_pressed_color", COLOR_TEXT_DARK)
			b.add_theme_color_override("font_focus_color", COLOR_TEXT_DARK)
			b.add_theme_font_size_override("font_size", 26)
		STYLE_DANGER:
			b.add_theme_stylebox_override("normal", stylebox(COLOR_DANGER, 18, Color(1, 1, 1, 0.7), 2, 14))
			b.add_theme_stylebox_override("hover", stylebox(COLOR_DANGER.lightened(0.15), 18, Color.WHITE, 2, 14))
			b.add_theme_stylebox_override("pressed", stylebox(COLOR_DANGER.darkened(0.15), 18, Color.WHITE, 2, 14))
		STYLE_GHOST:
			b.add_theme_stylebox_override("normal", stylebox(Color(0, 0, 0, 0.0), 18, Color(1, 1, 1, 0.5), 2, 14))
		_:
			pass
	b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)
	b.button_down.connect(func() -> void: _animate_scale(b, 0.93))
	b.button_up.connect(func() -> void: _animate_scale(b, 1.0))
	b.pressed.connect(func() -> void:
		AudioManager.click()
		MobileUX.haptic_light()
	)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = text
	if on_pressed.is_valid():
		b.pressed.connect(on_pressed)
	return b


## Icon-only action button. The visible name is replaced by an SVG; tooltip and
## accessibility name retain the localized action description.
## Enforces minimum touch targets and adds haptic feedback on mobile.
static func icon_button(icon_name: String, description: String, on_pressed: Callable = Callable(), style := STYLE_NORMAL, min_size := Vector2(58, 58)) -> Button:
	var b := button("", on_pressed, style, min_size)
	var icon_path := "res://assets/icons/%s.svg" % icon_name
	if ResourceLoader.exists(icon_path):
		b.icon = load(icon_path) as Texture2D
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.expand_icon = true
	b.tooltip_text = description
	b.accessibility_name = description
	return b


static func _animate_scale(c: Control, s: float) -> void:
	if not is_instance_valid(c) or not c.is_inside_tree():
		return
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE * s, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


static func label(text: String, size := 22, color := Color.WHITE, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.theme = get_theme()
	if GameManager.is_rtl():
		l.layout_direction = Control.LAYOUT_DIRECTION_RTL
		l.text_direction = Control.TEXT_DIRECTION_RTL
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if align == HORIZONTAL_ALIGNMENT_LEFT and GameManager.is_rtl() else align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func title(text: String, size := 56, color := COLOR_PRIMARY) -> Label:
	var l := label(text, size, color)
	l.add_theme_color_override("font_outline_color", Color(0.15, 0.06, 0.3, 1.0))
	l.add_theme_constant_override("outline_size", int(size * 0.22))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	l.add_theme_constant_override("shadow_offset_x", 3)
	l.add_theme_constant_override("shadow_offset_y", 5)
	return l


static func wrapped_label(text: String, size := 20, color := Color.WHITE) -> Label:
	var l := label(text, size, color, HORIZONTAL_ALIGNMENT_LEFT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 0.0
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func panel(bg := COLOR_PANEL, radius := 24, margin := 18) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme = get_theme()
	p.add_theme_stylebox_override("panel", stylebox(bg, radius, Color(1, 1, 1, 0.22), 2, margin))
	return p


static func vbox(separation := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", separation)
	return v


static func hbox(separation := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", separation)
	return h


static func spacer(min_size := Vector2(0, 0), expand := true) -> Control:
	var c := Control.new()
	c.custom_minimum_size = min_size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func slider(min_value: float, max_value: float, step: float, value: float, on_changed: Callable) -> HSlider:
	var s := HSlider.new()
	s.theme = Cartoon.theme()
	s.min_value = min_value
	s.max_value = max_value
	s.step = step
	s.value = value
	# Taller touch target for mobile
	s.custom_minimum_size = Vector2(240, 56)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(func(v: float) -> void:
		on_changed.call(v)
		MobileUX.haptic_selection()
	)
	return s


## A labelled slider row: [label      ---o---  value]
static func slider_row(text: String, min_value: float, max_value: float, step: float, value: float, on_changed: Callable, suffix := "", icon_name := "") -> BoxContainer:
	var row := BoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.set_meta("slider_compact", -1)
	var l := label(text, 20, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	# Autowrap and a zero minimum are essential: a translated label must not
	# become the minimum width of an entire settings grid.
	l.custom_minimum_size = Vector2(0, 44)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Keep label text crisp: no outline/shadow ghosting that can read as doubled text.
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	l.add_theme_constant_override("outline_size", 0)
	row.add_child(_with_icon(l, icon_name))
	var value_label := label(_fmt(value, step, suffix), 18, Color(1, 1, 1, 0.8))
	value_label.custom_minimum_size = Vector2(70, 44)
	value_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	value_label.add_theme_constant_override("outline_size", 0)
	var s := slider(min_value, max_value, step, value, func(v: float) -> void:
		value_label.text = _fmt(v, step, suffix)
		on_changed.call(v)
	)
	s.name = "Slider"
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(s)
	row.add_child(value_label)
	# The main window and a SubViewport can have different sizes (the QA harness
	# uses both). Read the row's own viewport after it enters the tree, rather
	# than using SceneTree.root and leaving phone rows 590 px wide.
	var layout := func() -> void:
		if not is_instance_valid(row) or not row.is_inside_tree():
			return
		var viewport := row.get_viewport()
		if viewport == null:
			return
		var compact_now := viewport.get_visible_rect().size.x < 700.0
		if int(row.get_meta("slider_compact", -1)) == (1 if compact_now else 0):
			return
		row.set_meta("slider_compact", 1 if compact_now else 0)
		row.vertical = compact_now
		l.add_theme_font_size_override("font_size", 20 if compact_now else 22)
		s.custom_minimum_size = Vector2(180 if compact_now else 240, 56)
		value_label.custom_minimum_size = Vector2(58 if compact_now else 70, 44)
	row.tree_entered.connect(layout)
	row.resized.connect(layout)
	layout.call()
	return row


## Prefixes a row label with a small icon. Returns the label itself when no icon is given.
static func _with_icon(l: Label, icon_name: String) -> Control:
	if icon_name == "" or Cartoon.icon(icon_name) == null:
		return l
	var h := hbox(10)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.custom_minimum_size = l.custom_minimum_size
	l.custom_minimum_size = Vector2(0, l.custom_minimum_size.y)
	if GameManager.is_rtl():
		h.layout_direction = Control.LAYOUT_DIRECTION_RTL
	h.add_child(Cartoon.icon_rect(icon_name, 28, Color(1, 0.86, 0.4)))
	h.add_child(l)
	return h


static func _fmt(v: float, step: float, suffix: String) -> String:
	if step >= 1.0:
		return "%d%s" % [int(v), suffix]
	return "%.2f%s" % [v, suffix]


static func toggle_row(text: String, value: bool, on_toggled: Callable, icon_name := "") -> HBoxContainer:
	var row := hbox(16)
	var l := label(text, 22, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size = Vector2(0, 56)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(_with_icon(l, icon_name))
	var cb := CheckButton.new()
	cb.theme = Cartoon.theme()
	cb.button_pressed = value
	cb.focus_mode = Control.FOCUS_NONE
	# Larger touch target for mobile
	cb.custom_minimum_size = Vector2(96, 56)
	cb.toggled.connect(func(v: bool) -> void:
		preload("res://scripts/ui_interaction.gd").shine(cb)
		Cartoon.animate_switch(cb, v)
		AudioManager.click()
		MobileUX.haptic_selection()
		on_toggled.call(v)
	)
	cb.name = "Toggle"
	row.add_child(cb)
	return row


static func section_title(text: String) -> Label:
	var l := label(text, 26, COLOR_PRIMARY, HORIZONTAL_ALIGNMENT_LEFT)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.25, 0.8))
	l.add_theme_constant_override("outline_size", 6)
	return l


static func color_swatch(color: Color, selected: bool, on_pressed: Callable, size := 58.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(size, size)
	b.focus_mode = Control.FOCUS_NONE
	b.theme = get_theme()
	var border := Color.WHITE if selected else Color(0, 0, 0, 0.25)
	b.add_theme_stylebox_override("normal", stylebox(color, int(size * 0.3), border, 4 if selected else 2, 4))
	b.add_theme_stylebox_override("hover", stylebox(color.lightened(0.15), int(size * 0.3), Color.WHITE, 3, 4))
	b.add_theme_stylebox_override("pressed", stylebox(color.darkened(0.15), int(size * 0.3), Color.WHITE, 4, 4))
	b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)
	b.button_down.connect(func() -> void: _animate_scale(b, 0.9))
	b.button_up.connect(func() -> void: _animate_scale(b, 1.0))
	b.pressed.connect(func() -> void: AudioManager.click())
	if on_pressed.is_valid():
		b.pressed.connect(on_pressed)
	return b


static func dim_background(parent: Control, color := COLOR_DIM) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_STOP # swallow touches so gameplay is not affected
	parent.add_child(r)
	return r


static func fullscreen(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


## Safe-area insets (left, top, right, bottom) in canvas pixels. Zero on desktop.
static func safe_insets(viewport: Viewport) -> Vector4:
	if not SettingsManager.is_mobile():
		return Vector4.ZERO
	var safe := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0 or safe.size.x <= 0 or safe.size.y <= 0:
		return Vector4.ZERO
	var vs := viewport.get_visible_rect().size
	var sx := vs.x / float(win.x)
	var sy := vs.y / float(win.y)
	var left := float(safe.position.x) * sx
	var top := float(safe.position.y) * sy
	var right := float(win.x - (safe.position.x + safe.size.x)) * sx
	var bottom := float(win.y - (safe.position.y + safe.size.y)) * sy
	return Vector4(maxf(left, 0.0), maxf(top, 0.0), maxf(right, 0.0), maxf(bottom, 0.0))


static func _apply_safe_margins(container: MarginContainer, viewport: Viewport, extra: int) -> void:
	if not is_instance_valid(container) or not is_instance_valid(viewport):
		return
	var insets := safe_insets(viewport)
	container.add_theme_constant_override("margin_left", int(ceil(insets.x)) + extra)
	container.add_theme_constant_override("margin_top", int(ceil(insets.y)) + extra)
	container.add_theme_constant_override("margin_right", int(ceil(insets.z)) + extra)
	container.add_theme_constant_override("margin_bottom", int(ceil(insets.w)) + extra)


static func safe_margin_container(viewport: Viewport, extra := 16) -> MarginContainer:
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_safe_margins(m, viewport, extra)
	# Disconnect the bound callback when its container exits; otherwise a freed
	# container leaves a dangling listener on later viewport rotations.
	var update := _apply_safe_margins.bind(m, viewport, extra)
	viewport.size_changed.connect(update)
	m.tree_exiting.connect(func() -> void:
		if is_instance_valid(viewport) and viewport.size_changed.is_connected(update):
			viewport.size_changed.disconnect(update)
	)
	return m


static func _apply_centered_layout(container: CenterContainer, child: Control, viewport: Viewport, max_size: Vector2) -> void:
	if not is_instance_valid(container) or not is_instance_valid(child) or not is_instance_valid(viewport):
		return
	var view_size := viewport.get_visible_rect().size
	var safe := safe_insets(viewport)
	container.offset_left = safe.x
	container.offset_top = safe.y
	container.offset_right = -safe.z
	container.offset_bottom = -safe.w
	# Do not force a 280/240 px minimum on very small or split-screen viewports.
	var available := Vector2(
		maxf(0.0, view_size.x - safe.x - safe.z - 28.0),
		maxf(0.0, view_size.y - safe.y - safe.w - 28.0)
	)
	child.custom_minimum_size = Vector2(minf(max_size.x, available.x), minf(max_size.y, available.y))


## Centre a control on screen with a maximum size that adapts to small phones.
## The safe area and panel constraints are recalculated whenever the viewport changes.
## Wraps a panel so it fills the whole screen (with a small margin).
## Use for full-screen menus instead of a floating centered card.
static func fullscreen_panel(child: Control, margin := 22) -> MarginContainer:
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", margin)
	m.add_theme_constant_override("margin_top", margin)
	m.add_theme_constant_override("margin_right", margin)
	m.add_theme_constant_override("margin_bottom", margin)
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	child.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_child(child)
	return m


## Reserve a gutter for the scrollbar inside a ScrollContainer. Godot draws the
## bar on top of the content at the right edge; without this, rows and buttons
## render underneath it (the yellow bar seen over the settings toggles and LAN
## refresh button).
static func pad_scroll(scroll: ScrollContainer, right := 14.0, left := 0.0) -> MarginContainer:
	if scroll == null or scroll.get_child_count() == 0:
		return null
	var child := scroll.get_child(scroll.get_child_count() - 1)
	scroll.remove_child(child)
	var pad := MarginContainer.new()
	pad.name = "ScrollPad"
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", int(right))
	pad.add_theme_constant_override("margin_left", int(left))
	pad.add_child(child)
	scroll.add_child(pad)
	return pad


static func centered(child: Control, max_size := Vector2(900, 620)) -> CenterContainer:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	child.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	child.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.add_child(child)
	# Resolve the actual owning viewport once attached (not necessarily the root).
	# This supports split views and avoids stale bound callbacks on repeated menus.
	var state := {}
	c.tree_entered.connect(func() -> void:
		var viewport := c.get_viewport()
		if viewport == null:
			return
		_apply_centered_layout(c, child, viewport, max_size)
		var update := _apply_centered_layout.bind(c, child, viewport, max_size)
		state["viewport"] = viewport
		state["update"] = update
		if not viewport.size_changed.is_connected(update):
			viewport.size_changed.connect(update)
	)
	c.tree_exiting.connect(func() -> void:
		var viewport: Viewport = state.get("viewport")
		var update: Callable = state.get("update", Callable())
		if is_instance_valid(viewport) and update.is_valid() and viewport.size_changed.is_connected(update):
			viewport.size_changed.disconnect(update)
		state.clear()
	)
	return c


## Centre a menu that sizes itself to its content instead of filling the screen.
## Width is capped for large displays; height always comes from the content and
## is limited only by the safe viewport. Use this for short choice/setup menus,
## and fullscreen_panel() for dense menus with many controls.
static func fit_content(child: Control, max_width := 0.0) -> CenterContainer:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	child.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	child.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.add_child(child)
	var state := {}
	c.tree_entered.connect(func() -> void:
		var viewport := c.get_viewport()
		if viewport == null:
			return
		var update := func() -> void:
			if not is_instance_valid(child):
				return
			var view_size := viewport.get_visible_rect().size
			var safe := safe_insets(viewport)
			child.custom_minimum_size = Vector2(
				minf(max_width, maxf(0.0, view_size.x - safe.x - safe.z - 28.0)),
				0.0
			)
			c.offset_left = safe.x
			c.offset_top = safe.y
			c.offset_right = -safe.z
			c.offset_bottom = -safe.w
		update.call()
		state["update"] = update
		state["viewport"] = viewport
		if not viewport.size_changed.is_connected(update):
			viewport.size_changed.connect(update)
	)
	c.tree_exiting.connect(func() -> void:
		var viewport: Viewport = state.get("viewport")
		var update: Callable = state.get("update", Callable())
		if is_instance_valid(viewport) and update.is_valid() and viewport.size_changed.is_connected(update):
			viewport.size_changed.disconnect(update)
		state.clear()
	)
	return c


## Shared breakpoint for compact/mobile layouts. Uses the actual canvas size, not device DPI.
static func is_compact(viewport: Viewport, min_width := 900.0) -> bool:
	if viewport == null:
		return false
	var size := viewport.get_visible_rect().size
	return size.x < min_width or size.y < 560.0


const FADE_META := &"shared_ui_fade"
const PIVOT_META := &"shared_ui_pivot"
const POP_SCALE := 0.94

static func _cancel_fade(control: Control) -> void:
	var previous: Tween = control.get_meta(FADE_META) if control.has_meta(FADE_META) else null
	if previous != null and previous.is_valid():
		previous.kill()

## Centred pivot for popup-style scale animations. Layout may not have run yet
## when a menu first opens, so the pivot is re-asserted on every resize.
static func _ensure_pivot(control: Control) -> void:
	if not control.has_meta(PIVOT_META):
		control.set_meta(PIVOT_META, true)
		control.resized.connect(func() -> void:
			if is_instance_valid(control):
				control.pivot_offset = control.size * 0.5)
	control.pivot_offset = control.size * 0.5

## Shared 0.5 s menu transition.
##  - In: slides from one full screen-width to the left (-1) to 10% past the
##    right (1.1) and settles at 1.0, while the scale pops to 1.1 and back to
##    1.0 (bouncy).
##  - Out: bouncy scale from 1.0 to 1.1, then shrinks to 0, in 0.5 s.
## Reduced motion skips movement and keeps plain instant visibility.
const MENU_TRANSITION_DURATION := 0.5
const MENU_OVERSHOOT_SCALE := 1.1


## Containers overwrite a child's position on every layout pass. Animate the
## full-screen wrapper around a menu panel whenever one is available so the
## horizontal slide survives layout.
static func _menu_anim_target(control: Control) -> Control:
	var parent := control.get_parent() as Container
	if parent != null and not (parent.get_parent() is Container):
		if is_equal_approx(parent.anchor_right, 1.0) and is_equal_approx(parent.anchor_bottom, 1.0):
			return parent
	return control


static func _animate_menu_in(control: Control, duration := MENU_TRANSITION_DURATION) -> void:
	var target := _menu_anim_target(control)
	_cancel_fade(target)
	_ensure_pivot(target)
	if MobileUX.should_reduce_motion():
		target.modulate.a = 1.0
		target.scale = Vector2.ONE
		return
	var container_managed := target.get_parent() is Container
	target.modulate.a = 0.0
	target.scale = Vector2.ONE
	var final_pos := target.position
	var tw := target.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	target.set_meta(FADE_META, tw)
	tw.set_parallel(true)
	tw.tween_property(target, "modulate:a", 1.0, duration * 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# Bouncy default scale: 1.0 -> 1.1 -> 1.0.
	tw.tween_property(target, "scale", Vector2.ONE * MENU_OVERSHOOT_SCALE, duration * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(target, "scale", Vector2.ONE, duration * 0.55).set_delay(duration * 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# Slide -1 (off-screen left) -> 1.1 (10% past right) -> 1.0 (final position).
	if not container_managed:
		var travel := maxf(target.size.x, 720.0)
		target.position = final_pos - Vector2(travel, 0.0)
		tw.tween_property(target, "position", final_pos + Vector2(travel * 0.1, 0.0), duration * 0.72).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(target, "position", final_pos, duration * 0.28).set_delay(duration * 0.72).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.set_parallel(false)


static func _animate_menu_out(control: Control, duration := MENU_TRANSITION_DURATION) -> Tween:
	var target := _menu_anim_target(control)
	_cancel_fade(target)
	_ensure_pivot(target)
	var tw := target.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	target.set_meta(FADE_META, tw)
	tw.set_parallel(true)
	# Bouncy scale pulse 1.0 -> 1.1, then shrink to 0 in the same 0.5 s.
	tw.tween_property(target, "scale", Vector2.ONE * MENU_OVERSHOOT_SCALE, duration * 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(target, "scale", Vector2.ZERO, duration * 0.72).set_delay(duration * 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(target, "modulate:a", 0.0, duration * 0.82).set_delay(duration * 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.set_parallel(false)
	return tw


static func add_fade_in(control: Control, duration := MENU_TRANSITION_DURATION) -> void:
	if control.size.x <= 0.0 or control.size.y <= 0.0:
		# Hide before waiting for layout so a just-added popup never flashes at
		# the origin for one frame (the reported top-corner jump).
		control.modulate.a = 0.0
		if is_instance_valid(control) and control.is_inside_tree():
			await control.get_tree().process_frame
		if not is_instance_valid(control):
			return
	_animate_menu_in(control, duration)


## Cascading entrance for the direct children of a container (menu action
## rows, settings rows...): each child fades, pops and rises in with a small
## per-item delay. Children are expected to already have a layout position;
## callers that animate straight out of _ready should defer one frame.
static func stagger_in(parent: Control, step := 0.045, duration := 0.30) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	if MobileUX.should_reduce_motion():
		return
	var delay := 0.0
	for child in parent.get_children():
		var c := child as Control
		if c == null or not c.visible or c.size.x <= 0.0:
			continue
		_ensure_pivot(c)
		var final_pos := c.position
		c.modulate.a = 0.0
		c.scale = Vector2.ONE * POP_SCALE
		if c.size.y > 0.0:
			c.position = final_pos + Vector2(0, 16)
		var tw := c.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_interval(delay)
		tw.set_parallel(true)
		tw.tween_property(c, "modulate:a", 1.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if c.size.y > 0.0:
			tw.tween_property(c, "position", final_pos, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		delay += step


static func dismiss_overlay(control: Control) -> void:
	if control.is_queued_for_deletion() or control.has_meta(&"ui_dismissing"):
		return
	control.set_meta(&"ui_dismissing", true)
	var target := _menu_anim_target(control)
	target.set_meta(&"ui_dismissing", true)
	_cancel_fade(target)
	_ensure_pivot(target)
	control.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	control.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	control.set_process_unhandled_input(false)
	if MobileUX.should_reduce_motion() or not control.is_visible_in_tree():
		# Free the animation target as well: when it is a wrapper it owns the
		# control, and leaving it behind would show an empty full-screen layer.
		target.queue_free()
		return
	var tw := _animate_menu_out(control)
	tw.tween_callback(func() -> void:
		if is_instance_valid(target):
			target.queue_free()
	)


static func show_animated(control: Control, visible_now: bool) -> void:
	var target := _menu_anim_target(control)
	if visible_now and (control.size.x <= 0.0 or control.size.y <= 0.0):
		control.show()
		control.modulate.a = 0.0
		target.scale = Vector2.ONE
		if is_instance_valid(control) and control.is_inside_tree():
			await control.get_tree().process_frame
		if not is_instance_valid(control):
			return
		target = _menu_anim_target(control)
	_cancel_fade(target)
	_ensure_pivot(target)
	control.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if visible_now else Control.MOUSE_BEHAVIOR_DISABLED
	control.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if visible_now else Control.FOCUS_BEHAVIOR_DISABLED
	if MobileUX.should_reduce_motion():
		control.visible = visible_now
		control.modulate.a = 1.0
		target.scale = Vector2.ONE
		return
	if visible_now:
		control.show()
		_animate_menu_in(control)
	elif control.visible:
		var tw := _animate_menu_out(control)
		tw.tween_callback(func() -> void:
			if is_instance_valid(target):
				target.hide()
			target.scale = Vector2.ONE
			target.modulate.a = 1.0
		)
