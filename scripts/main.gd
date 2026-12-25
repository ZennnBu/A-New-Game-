extends Node3D

const WORLD_SIZE := 34.0
const PLAYER_SPEED := 5.0
const MONSTER_SPEED := 2.65

var player: CharacterBody3D
var monster: CharacterBody3D
var camera: Camera3D
var status_label: Label
var hint_label: Label
var hidden := false
var hidden_time := 0.0
var game_over := false
var elapsed := 0.0
var exit_area: Vector3 = Vector3(0, 0, -14)
var move_vector := Vector2.ZERO
var look_touch := -1
var last_message_time := 0.0

func _ready() -> void:
	_setup_input()
	_build_world()
	_build_player()
	_build_monster()
	_build_ui()
	_show_message("Find the exit. Stay out of sight.")

func _process(delta: float) -> void:
	if game_over:
		return
	elapsed += delta
	if hidden:
		hidden_time += delta
		if hidden_time >= 5.5:
			hidden = false
			player.visible = true
			_show_message("The monster moved away. Keep going!")
	else:
		monster.global_position = monster.global_position.move_toward(
			Vector3(player.global_position.x, 0.0, player.global_position.z),
			MONSTER_SPEED * delta
		)
		monster.look_at(Vector3(player.global_position.x, 1.0, player.global_position.z), Vector3.UP)
		if monster.global_position.distance_to(player.global_position) < 1.25:
			_end_game(false)
	if player.global_position.distance_to(exit_area) < 2.0:
		_end_game(true)

func _physics_process(_delta: float) -> void:
	if game_over:
		return
	var input_dir := Vector2.ZERO
	input_dir.x = float(Input.is_action_pressed("move_right")) - float(Input.is_action_pressed("move_left"))
	input_dir.y = float(Input.is_action_pressed("move_back")) - float(Input.is_action_pressed("move_forward"))
	if move_vector.length() > 0.1:
		input_dir = move_vector
	input_dir = input_dir.normalized()
	var direction := Vector3(input_dir.x, 0, input_dir.y)
	player.velocity.x = direction.x * PLAYER_SPEED
	player.velocity.z = direction.z * PLAYER_SPEED
	player.velocity.y -= 18.0 * get_physics_process_delta_time()
	player.move_and_slide()
	if direction.length() > 0.1 and not hidden:
		player.rotation.y = lerp_angle(player.rotation.y, atan2(-direction.x, -direction.z), 0.18)

func _setup_input() -> void:
	var actions := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"hide": [KEY_E, KEY_SPACE]
	}
	for action in actions:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for keycode in actions[action]:
			var event := InputEventKey.new()
			event.physical_keycode = keycode
			InputMap.action_add_event(action, event)

func _build_world() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.018, 0.025)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.20, 0.24, 0.30)
	env.ambient_light_energy = 0.42
	env.fog_enabled = true
	env.fog_light_color = Color(0.045, 0.065, 0.085)
	env.fog_density = 0.035
	world_env.environment = env
	add_child(world_env)

	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-48, -28, 0)
	moon.light_color = Color(0.40, 0.52, 0.72)
	moon.light_energy = 0.42
	moon.shadow_enabled = true
	add_child(moon)

	_make_box("Ground", Vector3(0, -0.5, 0), Vector3(WORLD_SIZE, 1, WORLD_SIZE), Color(0.10, 0.12, 0.13))
	_make_box("North wall", Vector3(0, 1.5, -WORLD_SIZE/2), Vector3(WORLD_SIZE, 3, 0.7), Color(0.12, 0.14, 0.16))
	_make_box("South wall", Vector3(0, 1.5, WORLD_SIZE/2), Vector3(WORLD_SIZE, 3, 0.7), Color(0.12, 0.14, 0.16))
	_make_box("West wall", Vector3(-WORLD_SIZE/2, 1.5, 0), Vector3(0.7, 3, WORLD_SIZE), Color(0.12, 0.14, 0.16))
	_make_box("East wall", Vector3(WORLD_SIZE/2, 1.5, 0), Vector3(0.7, 3, WORLD_SIZE), Color(0.12, 0.14, 0.16))

	# Broken corridors and cover objects create a simple maze.
	var blocks := [
		[Vector3(-8, 1, -7), Vector3(7, 2, 1)],
		[Vector3(7, 1, -5), Vector3(1, 2, 8)],
		[Vector3(-6, 1, 3), Vector3(1, 2, 8)],
		[Vector3(2, 1, 7), Vector3(9, 2, 1)],
		[Vector3(10, 1, 3), Vector3(1, 2, 6)],
		[Vector3(-11, 1, 10), Vector3(5, 2, 1)]
	]
	for item in blocks:
		_make_box("Concrete divider", item[0], item[1], Color(0.20, 0.22, 0.23))
	for p in [Vector3(-12,0,-11), Vector3(11,0,-11), Vector3(-12,0,7), Vector3(5,0,12), Vector3(12,0,11)]:
		_make_box("Hiding crate", p + Vector3(0,0.8,0), Vector3(1.8,1.6,1.8), Color(0.19,0.15,0.10))
		var lamp := OmniLight3D.new()
		lamp.position = p + Vector3(0,2.4,0)
		lamp.light_color = Color(0.72, 0.36, 0.12)
		lamp.light_energy = 0.75
		lamp.omni_range = 5.0
		add_child(lamp)
	_make_box("Exit marker", exit_area + Vector3(0,0.1,0), Vector3(2.2,0.2,1.0), Color(0.08,0.42,0.22))

func _make_box(label: String, pos: Vector3, size: Vector3, tint: Color) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.position = pos
	var mesh := MeshInstance3D.new()
	var shape_mesh := BoxMesh.new()
	shape_mesh.size = size
	mesh.mesh = shape_mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.92
	mesh.material_override = mat
	body.add_child(mesh)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.position = Vector3(0, 1, 13)
	var mesh := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	mesh.mesh = capsule
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.58, 0.72)
	mesh.material_override = mat
	mesh.position.y = 0.0
	player.add_child(mesh)
	var collision := CollisionShape3D.new()
	var cap_shape := CapsuleShape3D.new()
	cap_shape.radius = 0.38
	cap_shape.height = 1.8
	collision.shape = cap_shape
	player.add_child(collision)
	camera = Camera3D.new()
	camera.position = Vector3(0, 0.65, 0)
	camera.current = true
	camera.fov = 78
	player.add_child(camera)
	add_child(player)

func _build_monster() -> void:
	monster = CharacterBody3D.new()
	monster.name = "Monster"
	monster.position = Vector3(0, 0.95, -12)
	var mesh := MeshInstance3D.new()
	var shape_mesh := CapsuleMesh.new()
	shape_mesh.radius = 0.58
	shape_mesh.height = 2.3
	mesh.mesh = shape_mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.055, 0.065, 0.075)
	mat.emission_enabled = true
	mat.emission = Color(0.45, 0.015, 0.025)
	mat.emission_energy_multiplier = 1.8
	mesh.material_override = mat
	monster.add_child(mesh)
	var eye_light := OmniLight3D.new()
	eye_light.position = Vector3(0, 0.45, -0.35)
	eye_light.light_color = Color(1.0, 0.015, 0.025)
	eye_light.light_energy = 1.0
	eye_light.omni_range = 3.0
	monster.add_child(eye_light)
	add_child(monster)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(18, 16)
	panel.custom_minimum_size = Vector2(260, 72)
	layer.add_child(panel)
	var vbox := VBoxContainer.new()
	panel.add_child(vbox)
	status_label = Label.new()
	status_label.text = "SURVIVE  •  Find the green exit"
	status_label.add_theme_font_size_override("font_size", 17)
	vbox.add_child(status_label)
	hint_label = Label.new()
	hint_label.text = "Move quietly. Hide near crates with HIDE."
	hint_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(hint_label)

	var controls := HBoxContainer.new()
	controls.anchor_left = 0.0
	controls.anchor_top = 1.0
	controls.anchor_right = 1.0
	controls.anchor_bottom = 1.0
	controls.offset_left = 18
	controls.offset_top = -104
	controls.offset_right = -18
	controls.offset_bottom = -16
	controls.alignment = BoxContainer.ALIGNMENT_CENTER
	controls.add_theme_constant_override("separation", 10)
	layer.add_child(controls)
	_add_hold_button(controls, "◀", "move_left")
	_add_hold_button(controls, "▲", "move_forward")
	_add_hold_button(controls, "▼", "move_back")
	_add_hold_button(controls, "▶", "move_right")
	var hide_button := Button.new()
	hide_button.text = "HIDE"
	hide_button.custom_minimum_size = Vector2(112, 72)
	hide_button.add_theme_font_size_override("font_size", 19)
	controls.add_child(hide_button)
	hide_button.pressed.connect(_try_hide)

func _add_hold_button(parent: Control, caption: String, action: String) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(62, 72)
	button.add_theme_font_size_override("font_size", 24)
	parent.add_child(button)
	button.button_down.connect(func(): Input.action_press(action))
	button.button_up.connect(func(): Input.action_release(action))
	button.mouse_exited.connect(func():
		if Input.is_action_pressed(action):
			Input.action_release(action)
	)

func _try_hide() -> void:
	if game_over:
		return
	var nearest := 999.0
	for node in get_children():
		if node is StaticBody3D and node.name == "Hiding crate":
			nearest = min(nearest, player.global_position.distance_to(node.global_position))
	if nearest < 3.0:
		hidden = true
		hidden_time = 0.0
		player.visible = false
		_show_message("Hidden! Wait for the monster to pass.")
	else:
		_show_message("Find a wooden crate to hide near.")

func _show_message(message: String) -> void:
	if hint_label:
		hint_label.text = message
		last_message_time = elapsed

func _end_game(won: bool) -> void:
	game_over = true
	status_label.text = "ESCAPED!" if won else "CAUGHT!"
	hint_label.text = "Tap RESTART to play again."
	var layer := get_node_or_null("CanvasLayer")
	if layer:
		var restart := Button.new()
		restart.text = "RESTART"
		restart.custom_minimum_size = Vector2(180, 70)
		restart.position = Vector2(520, 320)
		layer.add_child(restart)
		restart.pressed.connect(func(): get_tree().reload_current_scene())
