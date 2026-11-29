extends "res://full_game/splash_frames_test.gd"
## Loopback-only sender/observer regression with a mid-cast join and ordered deltas.
const Probe = preload("res://full_game/spray_probe.gd")
const PORT := 31988
var link := ENetMultiplayerPeer.new()
var probe := Probe.new()
var serial := -1
var epoch := 0
var four: Dictionary = {}
var remote_id := 0
var byte_count := 0
var largest := 0


func execute() -> void:
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/formal-spray-link.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set_physics_process(false)
	var slot := fixture()
	probe.attach(game.run.paint_system)
	link.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	var host := OS.get_cmdline_user_args().has("--sender")
	if host:
		link.set_bind_ip("127.0.0.1")
		link.peer_connected.connect(func(id): remote_id = id)
		check(link.create_server(PORT, 1) == OK, "bind local source")
		cast(slot, 0)
		if await connected():
			await send_replay(slot)
	else:
		check(link.create_client("127.0.0.1", PORT) == OK, "connect localhost")
		await watch()
	if host:
		print("PAINT_PAYLOAD bytes=", byte_count, " largest=", largest)
	link.close()
	game.queue_free()
	await process_frame
	print("SPRAY_LINK ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)


func connected() -> bool:
	var until := Time.get_ticks_msec() + 30000
	while remote_id == 0 and Time.get_ticks_msec() < until:
		link.poll()
		await process_frame
	check(remote_id != 0, "observer joined after first cast")
	return remote_id != 0


func cast(slot: Dictionary, colour: int) -> void:
	# The first cast uses the gameplay release. Repeat its real projection with six
	# diagnostic colours so that eviction is observable without changing pet configuration.
	if colour == 0:
		game.run.release_brush(slot, Vector2.UP, slot.ai.pos + Vector2.UP * 3)
	else:
		game.run.paint("bucket", slot.ai.pos, Vector2.UP, colour, 24, 4, 0, slot.id, false,
			{"spray_kind": 0, "target_distance": 3.0})
	advance(0.60)


func send_replay(slot: Dictionary) -> void:
	var join := probe.capture(true)
	await deliver(join)
	for i in range(1, 6):
		cast(slot, i)
		var delta := probe.capture(false)
		await deliver(delta)
		if i == 3:
			await deliver(delta)
	var key: String = probe.history.keys()[0]
	check(probe.history[key].map(func(v): return v.color) == [2,3,4,5], "four-layer diagnostic")
	check(game.run.data.ground[key].layers.map(func(v): return v.color) == [4,5], "gameplay two layers")
	game.run.PaintSystem.State.clear_ground(game.run.paint_system, slot.ai.pos, 20)
	await deliver(probe.capture(false))
	probe.attach(game.run.paint_system)
	cast(slot, 0)
	await deliver(probe.capture(true))
	link.set_target_peer(remote_id)
	link.put_packet(var_to_bytes({"done": true}))
	await response()


func deliver(packet: Dictionary) -> void:
	link.set_target_peer(remote_id)
	var bytes := var_to_bytes(packet)
	byte_count += bytes.size()
	largest = maxi(largest, bytes.size())
	check(link.put_packet(bytes) == OK, "send paint checkpoint or delta")
	await response()


func response() -> void:
	var until := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < until:
		link.poll()
		if link.get_available_packet_count() > 0:
			check(bytes_to_var(link.get_packet()) == "ok", "observer confirmed packet")
			return
		await process_frame
	check(false, "observer timed out")


func watch() -> void:
	var until := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < until:
		link.poll()
		while link.get_available_packet_count() > 0:
			var packet: Dictionary = bytes_to_var(link.get_packet())
			if not packet.has("done"):
				await apply_packet(packet)
			link.set_target_peer(1)
			link.put_packet(var_to_bytes("ok"))
			if packet.has("done"):
				for i in 10:
					if link.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
						break
					link.poll()
					await process_frame
				return
		await process_frame
	check(false, "sender timed out")


func apply_packet(packet: Dictionary) -> void:
	if packet.generation == epoch and packet.sequence <= serial:
		check(packet.sequence == serial, "duplicate skipped")
		return
	if packet.full:
		game.run.data.ground.clear()
		game.run.data.paint.stamps = {}
		game.run.ground_revision += 1
		four.clear()
	else:
		check(epoch == packet.generation, "same generation")
	epoch = packet.generation
	serial = packet.sequence
	game.run.data.elapsed = packet.clock
	game.run.data.paint.stamps.merge(packet.stamps, true)
	game.run.data.paint.surfaces = packet.surfaces
	for key in packet.cells:
		if packet.cells[key].is_empty():
			game.run.data.ground.erase(key)
			four.erase(key)
		else:
			game.run.data.ground[key] = packet.cells[key]
			four[key] = packet.four[key]
		game.run.paint_system.mark_cell(key)
	game.world.tick()
	check(is_equal_approx(probe.registered_area(), packet.registered_area), "same static-area denominator")
	check(probe.areas() == packet.areas, "observer six-colour areas match sender")
	for key in four:
		check(four[key].slice(-2) == game.run.data.ground[key].layers, "last two layers agree")
	if not four.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await process_frame
		RenderingServer.force_draw(false)
		var cache = game.world.paint_pages.strokes.cache
		var id: String = game.run.data.ground.values()[0].layers.back().stamp_id
		var token: int = game.world.paint_pages.strokes.slots[id] - 7
		var offset := Vector2i(token % 16, floori(token / 16.0)) * 128
		var page: Image = cache.viewport.get_texture().get_image()
		var covered := 0
		for y in range(0, 128, 4):
			for x in range(0, 128, 4):
				covered += int(page.get_pixelv(offset + Vector2i(x,y)).r > 0.05)
		check(covered > 10 and covered < 900, "observer rebuilt nonempty patterned GPU stamp")
