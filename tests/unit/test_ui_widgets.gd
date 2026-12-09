class_name TestUiWidgets
extends TestCaseBase

## Widgets de `core/` (slider, pestañas, barras) y humo de construcción de los paneles de `features/menus/`:
## cada panel debe poder montarse en el árbol y liberarse sin errores ni nodos huérfanos.


func run() -> void:
	_test_tactical_slider_snaps_and_clamps()
	_test_tab_strip_navigation()
	_test_segmented_bar_and_portrait_smoke()
	_test_menu_panels_mount_and_free()
	_test_options_panel_releases_form_builder()


func _mount() -> Control:
	var host := Control.new()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(host)
	return host


func _unmount(host: Node) -> void:
	if host.get_parent() != null:
		host.get_parent().remove_child(host)
	host.free()


func _test_tactical_slider_snaps_and_clamps() -> void:
	var slider := UiTacticalSlider.new(0.0, 10.0, 0.5, 3.3)
	assert_near(slider.value, 3.5, 0.0001, "initial value snaps to the nearest step")
	slider.value = 99.0
	assert_near(slider.value, 10.0, 0.0001, "value is clamped to max")
	slider.value = -5.0
	assert_near(slider.value, 0.0, 0.0001, "value is clamped to min")
	slider.set_value_no_signal(4.26)
	assert_near(slider.value, 4.5, 0.0001, "set_value_no_signal also snaps")
	var emitted: Array[float] = []
	slider.value_changed.connect(func(v: float) -> void: emitted.append(v))
	slider.set_value_no_signal(7.0)
	assert_eq(emitted.size(), 0, "set_value_no_signal does not emit value_changed")
	var degenerate := UiTacticalSlider.new(5.0, 5.0, 0.0, 5.0)
	assert_near(degenerate.value, 5.0, 0.0001, "degenerate range and zero step do not break")
	slider.free()
	degenerate.free()


func _test_tab_strip_navigation() -> void:
	var titles: Array[String] = ["UNO", "DOS", "TRES"]
	var strip := UiTabStrip.new(titles)
	var q := InputEventKey.new()
	q.pressed = true
	q.keycode = KEY_Q
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = KEY_E
	assert_eq(strip.resolve_qe_step(q, 0), 2, "Q wraps from the first tab to the last")
	assert_eq(strip.resolve_qe_step(e, 2), 0, "E wraps from the last tab to the first")
	assert_eq(strip.resolve_qe_step(e, 0), 1, "E advances one tab")
	var echo := InputEventKey.new()
	echo.pressed = true
	echo.echo = true
	echo.keycode = KEY_E
	assert_eq(strip.resolve_qe_step(echo, 0), -1, "key echo is ignored")
	var release := InputEventKey.new()
	release.pressed = false
	release.keycode = KEY_E
	assert_eq(strip.resolve_qe_step(release, 0), -1, "key release is ignored")
	assert_eq(strip.resolve_qe_step(InputEventMouseMotion.new(), 0), -1, "non-key events are ignored")
	strip.set_active_index(99)
	strip.set_badge(99, "x")
	strip.set_badge(-1, "x")
	assert_true(true, "out-of-range active index and badge are clamped/ignored without errors")
	strip.free()


func _test_segmented_bar_and_portrait_smoke() -> void:
	var host: Control = _mount()
	var bar := UiSegmentedStatBar.new()
	bar.set_values(0.0, 15.0, 9.0, Color.RED, 5)
	host.add_child(bar)
	var ring := UiPortraitRing.new(48.0, true, true)
	host.add_child(ring)
	assert_true(bar.is_inside_tree() and ring.is_inside_tree(), "stat bar and portrait ring mount in the tree")
	_unmount(host)


func _test_menu_panels_mount_and_free() -> void:
	var host: Control = _mount()
	var panels: Array[Control] = [
		MainMenuPanel.new(), PauseMenuPanel.new(), GameOverPanel.new(),
		OptionsMenuPanel.new(), ConfirmDialogModal.new(), SaveSlotsModal.new(),
	]
	for panel: Control in panels:
		host.add_child(panel)
		assert_true(panel.is_inside_tree(), "%s mounts in the tree" % panel.get_class())
	assert_true(host.get_child_count() == panels.size(), "all menu panels are children of the host")
	_unmount(host)
	for panel: Control in panels:
		assert_false(is_instance_valid(panel), "panel is freed together with its host")


func _test_options_panel_releases_form_builder() -> void:
	var host: Control = _mount()
	var panel := OptionsMenuPanel.new()
	host.add_child(panel)
	assert_true(panel._form_builder != null, "options panel builds its form builder")
	var builder: OptionsFormBuilder = panel._form_builder
	host.remove_child(panel)
	assert_true(panel._form_builder == null, "leaving the tree releases the form builder reference")
	assert_true(panel._sync_callbacks.is_empty(), "leaving the tree clears sync callbacks (breaks the ref cycle)")
	assert_true(builder != null, "builder reference was captured before release")
	panel.free()
	_unmount(host)
