extends Node

signal word_matched(word_text, word_type)
signal char_typed(char, is_correct)

var current_input: String = ""

func _unhandled_input(event):
	if event is InputEventKey and event.pressed:
		var key_string = OS.get_keycode_string(event.keycode).to_upper()
		
		# Only handle A-Z
		if key_string.length() == 1 and key_string >= "A" and key_string <= "Z":
			current_input += key_string
			check_input()
			update_highlights()
		elif event.keycode == KEY_BACKSPACE:
			current_input = current_input.substr(0, current_input.length() - 1)
			update_highlights()

func update_highlights():
	# Update all WordItems to show current input
	var wm = get_node("/root/MainGame/WordManager")
	if not wm:
		return
	
	var main_game = get_node("/root/MainGame")
	var left_panel = main_game.get_node("HBoxContainer/LeftPanel")
	var right_panel = main_game.get_node("HBoxContainer/RightPanel")
	
	for child in left_panel.get_children():
		if child.has_method("highlight"):
			child.highlight(current_input)
	
	for child in right_panel.get_children():
		if child.has_method("highlight"):
			child.highlight(current_input)

func check_input():
	var wm = get_node("/root/MainGame/WordManager") # Adjust path as needed
	if not wm:
		return

	# Check against all active words to find a partial match
	# For simplicity, we just check if any word STARTS with current_input
	# In a more complex version, we'd lock onto a specific word.
	
	var found_match = false
	var full_match = null
	
	# Combine lists for checking
	var all_words = wm.active_words_left + wm.active_words_right
	
	for word in all_words:
		if word.text.begins_with(current_input):
			found_match = true
			if word.text == current_input:
				full_match = word
			break
	
	if full_match:
		# Success!
		current_input = ""
		wm.remove_word(full_match.text)
		word_matched.emit(full_match.text, full_match.type)
		
		# Apply effects
		if full_match.type == "WEAPON":
			Global.set_weapon(full_match.text)
		elif full_match.type == "SKILL":
			Global.activate_skill(full_match.text)
			
	elif not found_match:
		# Wrong type, reset or shake effect
		current_input = "" # Reset on error for "Finger Smash" style strict typing? 
		# Or just ignore the last char. Let's reset for now to be strict.
		char_typed.emit(current_input, false)
	else:
		char_typed.emit(current_input, true)
