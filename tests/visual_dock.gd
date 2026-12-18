extends SceneTree

var game
var g
var output: String

func _initialize():
	_run.call_deferred()

func wait_frames(n):
	for i in n: await process_frame

func shot(id):
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	print(id, image.get_size(), ' save=', image.save_png(output+id+'.png'))

func clear_field():
	for e in get_nodes_in_group('enemies'): e.queue_free()
	await wait_frames(2)

func _run():
	await wait_frames(4)
	g = root.get_node('Global')
	var small := 'small' in OS.get_cmdline_user_args()
	root.size = Vector2i(1152,648) if small else Vector2i(1704,960)
	output = ProjectSettings.globalize_path('res://../renders/')+str(root.size.x)+'/'
	DirAccess.make_dir_recursive_absolute(output)
	game = load('res://scenes/MainGame.tscn').instantiate()
	root.add_child(game)
	await wait_frames(60)
	await shot('menu')
	game._on_start_pressed()
	await wait_frames(306)
	await shot('play')
	g.set_paused(true)
	await wait_frames(6)
	await shot('pause')
	g.set_paused(false)
	await clear_field()
	g.wave_kills = g.wave_target
	g.wave_boss_active = false
	g.register_enemy_killed(true)
	await wait_frames(32)
	await shot('cards')
	var us = root.get_node('UpgradeSystem')
	if not us.offering:
		push_error('No offer')
		quit(1)
		return
	for ch in us.offers[0]:
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.keycode = ch.unicode_at(0)
		ev.unicode = ev.keycode
		root.push_input(ev)
		await wait_frames(3)
	us.enabled = false
	for wave in [2,g.BOSS_BATTLE_EVERY]:
		await clear_field()
		g.current_wave = wave
		g.wave_kills = g.wave_target
		g.wave_boss_active = false
		g.wave_changed.emit(wave,g.wave_kills,g.wave_target)
		game.get_node('EnemySpawner')._on_spawn_timer_timeout()
		var boss
		for e in get_nodes_in_group('enemies'):
			if e.type == 'BOSS': boss = e
		if not boss:
			push_error('Missing boss')
			quit(1)
			return
		await wait_frames(51)
		print('wave=',wave,' mega=',boss.mega_boss,' words=',boss.boss_words.size())
		if wave == 2:
			await shot('captain')
			continue
		await shot('boss_start')
		for index in range(1,boss.boss_words.size()):
			boss.typed_kill()
			await wait_frames(14)
			if boss.avatar.stage != index or not boss.mega_boss:
				quit(1)
				return
			if index == 1: await shot('boss_break')
			await wait_frames(32)
		await shot('core')
		boss.typed_kill()
		await wait_frames(19)
		await shot('victory')
	quit(0)
