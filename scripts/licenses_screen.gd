extends Control
## Licences and notices, reached from the main menu (Android: an APK has no
## folder beside it for a `licenses/` directory, so the notices live in-app).
##
## The engine's own texts come from the engine at run time (`Engine.get_*`), so
## they always match the build that is actually running: Godot's MIT licence,
## then every third-party component compiled into it, then each licence text
## once. Everything in `assets/` is made for this project (see COPYRIGHT.md),
## so there is nothing else of anyone's to credit.

const MENU := "res://scenes/main_menu.tscn"
## Shipped in the Android build only (its export preset includes licenses/*.txt).
const APACHE := "res://licenses/Apache-2.0.txt"

var text_label: Label = null


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.07, 0.1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var back := Button.new()
	back.name = "Back"
	back.text = "Back"
	back.position = Vector2(6, 6)
	back.custom_minimum_size = Vector2(48, 22)
	back.pressed.connect(_back)
	add_child(back)

	var title := Label.new()
	title.text = "LICENCES"
	title.position = Vector2(64, 10)
	add_child(title)

	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 8
	scroll.offset_top = 34
	scroll.offset_right = -8
	scroll.offset_bottom = -6
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	text_label = Label.new()
	text_label.name = "Text"
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_label.add_theme_font_size_override("font_size", 8)
	text_label.text = notices()
	scroll.add_child(text_label)
	back.grab_focus()


static func notices() -> String:
	var out := PackedStringArray()
	out.append("Project Alpha %s" % ProjectSettings.get_setting("application/config/version", ""))
	out.append("Copyright (c) 2026 Abdulrahman Hejazi. All rights reserved.")
	out.append("")
	out.append("This game uses the Godot Engine, available under the following licence:")
	out.append("")
	out.append(Engine.get_license_text())
	out.append("")
	out.append("THIRD-PARTY COMPONENTS IN THE GODOT ENGINE")
	out.append("")
	for c: Dictionary in Engine.get_copyright_info():
		out.append(c.get("name", ""))
		for part: Dictionary in c.get("parts", []):
			for line: String in part.get("copyright", []):
				out.append("  (c) " + line)
			out.append("  Licence: " + str(part.get("license", "")))
		out.append("")
	if OS.has_feature("android"):
		out.append("ANDROID LIBRARIES")
		out.append("")
		out.append("The Android version also includes the AndroidX libraries")
		out.append("(c) The Android Open Source Project, and the Kotlin standard")
		out.append("library (c) JetBrains s.r.o. and Kotlin Programming Language")
		out.append("contributors, used under the Apache License 2.0 (text below).")
		out.append("")
	out.append("LICENCE TEXTS")
	var info := Engine.get_license_info()
	var names := info.keys()
	names.sort()
	for n in names:
		out.append("")
		out.append("---- %s ----" % n)
		out.append(info[n])
	if OS.has_feature("android"):
		var f := FileAccess.open(APACHE, FileAccess.READ)
		if f:
			out.append("")
			out.append("---- Apache License 2.0 ----")
			out.append(f.get_as_text())
	return "\n".join(out)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func _back() -> void:
	get_tree().change_scene_to_file(MENU)
