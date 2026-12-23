extends Node3D

const WALK_SPEED := 4.2
const RUN_SPEED := 7.0
const GRAVITY := 18.0
const INTERACT_DISTANCE := 3.4

const TOOLS := [
	"Tanpa alat",
	"Kantong sampah",
	"Gunting pangkas",
	"Mesin pangkas dahan",
	"Mesin potong pohon",
	"Mesin babat rumput",
	"Selang air"
]

var player: CharacterBody3D
var camera: Camera3D
var camera_rig: Node3D
var camera_pitch := -0.22
var camera_touch_id := -1
var joystick_touch_id := -1
var joystick_base: Panel
var joystick_knob: Panel
var joystick_center := Vector2.ZERO
var camera_last_pos := Vector2.ZERO
var run_button: Button
var is_running := false
var hud: CanvasLayer
var status_label: Label
var task_label: Label
var progress_label: Label
var selected_tool_label: Label
var interact_button: Button
var move_vector := Vector2.ZERO
var score := 0
var completed_tasks := 0
var total_tasks := 0
var selected_tool := "Kantong sampah"
var nearby_task: Node3D
var tasks: Array[Node3D] = []
var tool_buttons: Array[Button] = []
var game_clock := 0.0
var animated_arms: Array[Node3D] = []
var animated_legs: Array[Node3D] = []
var held_tool: Node3D
var work_animation_time := 0.0

func _ready() -> void:
	_build_world()
	_build_player()
	_build_hud()
	_update_hud()

func _process(_delta: float) -> void:
	# Kamera berada di root scene, bukan anak karakter, agar yaw kamera
	# tidak ikut berputar setiap kali karakter menghadap arah gerak.
	if is_instance_valid(player) and is_instance_valid(camera_rig):
		camera_rig.global_position = player.global_position + Vector3(0, 2.8, 0)
	game_clock += get_process_delta_time()
	for task in tasks:
		if is_instance_valid(task) and not task.get_meta("done"):
			var visual := task.get_node_or_null("Visual") as Node3D
			if visual:
				visual.position.y = 0.12 + sin(game_clock * 2.4 + task.position.x) * 0.07
	_update_nearby_task()
	_update_character_animation()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	var input_dir := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	)
	if move_vector.length() > 0.05:
		input_dir = move_vector
	input_dir = input_dir.limit_length(1.0)
	var yaw := camera_rig.global_rotation.y if is_instance_valid(camera_rig) else 0.0
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(-forward.z, 0.0, forward.x)
	var direction := (right * input_dir.x + forward * input_dir.y).normalized()
	var speed := RUN_SPEED if is_running else WALK_SPEED
	player.velocity.x = direction.x * speed
	player.velocity.z = direction.z * speed
	if not player.is_on_floor():
		player.velocity.y -= GRAVITY * delta
	else:
		player.velocity.y = 0.0
	if direction.length() > 0.1:
		# Model karakter menghadap sumbu -Z; gunakan arah hadap yang sama
		# dengan vektor gerak agar tidak terlihat berjalan mundur.
		player.rotation.y = atan2(direction.x, -direction.z)
	player.move_and_slide()
	if Input.is_action_just_pressed("interact"):
		_do_task()

func _build_world() -> void:
	var ground_body := StaticBody3D.new()
	ground_body.name = "GroundCollision"
	var ground_shape := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(42, 0.2, 42)
	ground_shape.shape = floor_shape
	ground_shape.position.y = -0.1
	ground_body.add_child(ground_shape)
	add_child(ground_body)

	var ground := MeshInstance3D.new()
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(42, 42)
	ground.mesh = ground_mesh
	ground.position.y = -0.08
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.22, 0.48, 0.20)
	ground.material_override = grass
	add_child(ground)

	_add_box(Vector3(0, 0.015, 0), Vector3(10, 0.08, 34), Color(0.72, 0.66, 0.52))
	_add_box(Vector3(-12, 0.015, 0), Vector3(5, 0.08, 34), Color(0.72, 0.66, 0.52))
	_add_box(Vector3(12, 0.015, 0), Vector3(5, 0.08, 34), Color(0.72, 0.66, 0.52))

	for z in [-13.0, -6.0, 2.0, 10.0, 16.0]:
		_add_tree(Vector3(-16, 0, z))
		_add_tree(Vector3(16, 0, z))
		_add_bench(Vector3(-5.5, 0, z + 2.5))
		_add_bench(Vector3(5.5, 0, z + 2.5))

	_add_lamp(Vector3(-3.5, 0, -8))
	_add_lamp(Vector3(3.5, 0, 6))
	_add_sign(Vector3(0, 0, -17))

	_add_task(Vector3(-2.0, 0.3, -4.0), "Sampah plastik", "Kantong sampah", Color(0.95, 0.75, 0.12))
	_add_task(Vector3(2.0, 0.3, 1.0), "Sampah kertas", "Kantong sampah", Color(0.82, 0.82, 0.78))
	_add_task(Vector3(-2.5, 0.3, 6.0), "Tanaman perlu dirapikan", "Gunting pangkas", Color(0.18, 0.75, 0.18))
	_add_task(Vector3(2.5, 0.3, 10.0), "Dahan kecil mengganggu", "Mesin pangkas dahan", Color(0.75, 0.48, 0.18))
	_add_task(Vector3(-2.5, 0.3, 13.0), "Pohon perlu dipotong", "Mesin potong pohon", Color(0.42, 0.28, 0.12))
	_add_task(Vector3(4.0, 0.3, -5.0), "Rumput liar", "Mesin babat rumput", Color(0.12, 0.82, 0.22))
	_add_task(Vector3(2.5, 0.3, -12.0), "Tanaman kering", "Selang air", Color(0.2, 0.65, 0.95))

	var world_env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.84, 0.92)
	environment.ambient_light_energy = 0.8
	world_env.environment = environment
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.1
	add_child(sun)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "PetugasLaskarHijau"
	player.position = Vector3(0, 0.0, 15)
	add_child(player)

	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.68, 0.43, 0.29)
	var skin_light := StandardMaterial3D.new()
	skin_light.albedo_color = Color(0.82, 0.61, 0.45)
	var uniform := StandardMaterial3D.new()
	uniform.albedo_color = Color(0.025, 0.28, 0.10)
	var pants_mat := StandardMaterial3D.new()
	pants_mat.albedo_color = Color(0.045, 0.16, 0.085)
	var vest_mat := StandardMaterial3D.new()
	vest_mat.albedo_color = Color(0.88, 0.91, 0.12)
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.045, 0.055, 0.05)
	var white_mat := StandardMaterial3D.new()
	white_mat.albedo_color = Color(0.94, 0.94, 0.86)
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.045, 0.028, 0.018)

	# Torso, pinggang, dan leher membentuk siluet tubuh manusia yang jelas.
	var torso := MeshInstance3D.new()
	var torso_mesh := SphereMesh.new()
	torso_mesh.radius = 0.5
	torso_mesh.height = 1.0
	torso.mesh = torso_mesh
	torso.scale = Vector3(0.78, 1.05, 0.62)
	torso.position = Vector3(0, 1.25, 0)
	torso.material_override = uniform
	player.add_child(torso)

	var waist := MeshInstance3D.new()
	var waist_mesh := BoxMesh.new()
	waist_mesh.size = Vector3(0.48, 0.24, 0.34)
	waist.mesh = waist_mesh
	waist.position = Vector3(0, 0.78, 0)
	waist.material_override = pants_mat
	player.add_child(waist)

	var neck := MeshInstance3D.new()
	var neck_mesh := CylinderMesh.new()
	neck_mesh.top_radius = 0.105
	neck_mesh.bottom_radius = 0.12
	neck_mesh.height = 0.2
	neck.mesh = neck_mesh
	neck.position = Vector3(0, 1.76, 0)
	neck.material_override = skin
	player.add_child(neck)

	# Rompi keselamatan berlapis di atas baju, dengan bukaan depan.
	var vest := MeshInstance3D.new()
	var vest_mesh := BoxMesh.new()
	vest_mesh.size = Vector3(0.69, 0.62, 0.37)
	vest.mesh = vest_mesh
	vest.scale = Vector3(1.0, 1.0, 1.0)
	vest.position = Vector3(0, 1.29, -0.015)
	vest.material_override = vest_mat
	player.add_child(vest)
	var vest_opening := MeshInstance3D.new()
	var opening_mesh := BoxMesh.new()
	opening_mesh.size = Vector3(0.09, 0.61, 0.025)
	vest_opening.mesh = opening_mesh
	vest_opening.position = Vector3(0, 1.25, -0.22)
	vest_opening.material_override = uniform
	player.add_child(vest_opening)
	for side in [-1.0, 1.0]:
		var reflective := MeshInstance3D.new()
		var reflective_mesh := BoxMesh.new()
		reflective_mesh.size = Vector3(0.10, 0.58, 0.025)
		reflective.mesh = reflective_mesh
		reflective.position = Vector3(side * 0.24, 1.29, -0.225)
		reflective.material_override = white_mat
		player.add_child(reflective)
	# Kantong dada dan saku depan rompi membuat seragam lebih terbaca.
	for side in [-1.0, 1.0]:
		var chest_pocket := MeshInstance3D.new()
		var pocket_mesh := BoxMesh.new()
		pocket_mesh.size = Vector3(0.16, 0.15, 0.035)
		chest_pocket.mesh = pocket_mesh
		chest_pocket.position = Vector3(side * 0.13, 1.43, -0.225)
		chest_pocket.material_override = uniform
		player.add_child(chest_pocket)
		var cargo_pocket := MeshInstance3D.new()
		var cargo_mesh := BoxMesh.new()
		cargo_mesh.size = Vector3(0.22, 0.24, 0.07)
		cargo_pocket.mesh = cargo_mesh
		cargo_pocket.position = Vector3(side * 0.25, 0.52, -0.19)
		cargo_pocket.material_override = pants_mat
		player.add_child(cargo_pocket)
	var belt := MeshInstance3D.new()
	var belt_mesh := BoxMesh.new()
	belt_mesh.size = Vector3(0.52, 0.07, 0.37)
	belt.mesh = belt_mesh
	belt.position = Vector3(0, 0.72, 0)
	belt.material_override = dark_mat
	player.add_child(belt)
	var belt_buckle := MeshInstance3D.new()
	var buckle_mesh := BoxMesh.new()
	buckle_mesh.size = Vector3(0.10, 0.09, 0.035)
	belt_buckle.mesh = buckle_mesh
	belt_buckle.position = Vector3(0, 0.72, -0.205)
	belt_buckle.material_override = vest_mat
	player.add_child(belt_buckle)

	# Kepala, telinga, wajah, hidung, mata, dan rambut/penutup kepala.
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.245
	head_mesh.height = 0.49
	head.mesh = head_mesh
	head.position = Vector3(0, 2.02, -0.015)
	head.material_override = skin_light
	player.add_child(head)
	for side in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		var ear_mesh := SphereMesh.new()
		ear_mesh.radius = 0.065
		ear_mesh.height = 0.12
		ear.mesh = ear_mesh
		ear.position = Vector3(side * 0.235, 2.02, -0.005)
		ear.material_override = skin
		player.add_child(ear)
		var eye := MeshInstance3D.new()
		var eye_mesh := SphereMesh.new()
		eye_mesh.radius = 0.035
		eye_mesh.height = 0.045
		eye.mesh = eye_mesh
		eye.position = Vector3(side * 0.09, 2.055, -0.229)
		eye.material_override = eye_mat
		player.add_child(eye)
	var nose := MeshInstance3D.new()
	var nose_mesh := SphereMesh.new()
	nose_mesh.radius = 0.045
	nose_mesh.height = 0.09
	nose.mesh = nose_mesh
	nose.position = Vector3(0, 2.005, -0.245)
	nose.scale = Vector3(0.8, 0.85, 0.8)
	nose.material_override = skin
	player.add_child(nose)
	var mouth := MeshInstance3D.new()
	var mouth_mesh := BoxMesh.new()
	mouth_mesh.size = Vector3(0.105, 0.018, 0.018)
	mouth.mesh = mouth_mesh
	mouth.position = Vector3(0, 1.94, -0.236)
	mouth.material_override = dark_mat
	player.add_child(mouth)
	for side in [-1.0, 1.0]:
		var brow := MeshInstance3D.new()
		var brow_mesh := BoxMesh.new()
		brow_mesh.size = Vector3(0.075, 0.018, 0.025)
		brow.mesh = brow_mesh
		brow.position = Vector3(side * 0.09, 2.105, -0.232)
		brow.material_override = dark_mat
		player.add_child(brow)
	var hair := MeshInstance3D.new()
	var hair_mesh := SphereMesh.new()
	hair_mesh.radius = 0.25
	hair_mesh.height = 0.25
	hair.mesh = hair_mesh
	hair.position = Vector3(0, 2.17, 0.005)
	hair.material_override = dark_mat
	player.add_child(hair)
	var cap := MeshInstance3D.new()
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = 0.17
	cap_mesh.bottom_radius = 0.25
	cap_mesh.height = 0.13
	cap.mesh = cap_mesh
	cap.position = Vector3(0, 2.22, 0)
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.02, 0.25, 0.08)
	cap.material_override = cap_mat
	player.add_child(cap)
	var cap_brim := MeshInstance3D.new()
	var brim_mesh := BoxMesh.new()
	brim_mesh.size = Vector3(0.38, 0.035, 0.22)
	cap_brim.mesh = brim_mesh
	cap_brim.position = Vector3(0, 2.18, -0.17)
	cap_brim.material_override = cap_mat
	player.add_child(cap_brim)

	# Lengan dan kaki memakai pivot di sendi bahu/pinggul, bukan memutar kapsul lepas.
	for side in [-1.0, 1.0]:
		var arm_pivot := Node3D.new()
		arm_pivot.position = Vector3(side * 0.39, 1.57, 0)
		player.add_child(arm_pivot)
		var upper_arm := MeshInstance3D.new()
		var upper_arm_mesh := CylinderMesh.new()
		upper_arm_mesh.top_radius = 0.105
		upper_arm_mesh.bottom_radius = 0.14
		upper_arm_mesh.height = 0.48
		upper_arm.mesh = upper_arm_mesh
		upper_arm.position.y = -0.25
		upper_arm.material_override = uniform
		arm_pivot.add_child(upper_arm)
		var cuff := MeshInstance3D.new()
		var cuff_mesh := CylinderMesh.new()
		cuff_mesh.top_radius = 0.105
		cuff_mesh.bottom_radius = 0.105
		cuff_mesh.height = 0.12
		cuff.mesh = cuff_mesh
		cuff.position.y = -0.48
		cuff.material_override = vest_mat
		arm_pivot.add_child(cuff)
		var forearm := MeshInstance3D.new()
		var forearm_mesh := CylinderMesh.new()
		forearm_mesh.top_radius = 0.075
		forearm_mesh.bottom_radius = 0.105
		forearm_mesh.height = 0.39
		forearm.mesh = forearm_mesh
		forearm.position.y = -0.7
		forearm.material_override = skin_light
		arm_pivot.add_child(forearm)
		var hand := MeshInstance3D.new()
		var hand_mesh := SphereMesh.new()
		hand_mesh.radius = 0.105
		hand_mesh.height = 0.16
		hand.mesh = hand_mesh
		hand.position = Vector3(0, -0.93, -0.015)
		hand.material_override = skin
		arm_pivot.add_child(hand)
		animated_arms.append(arm_pivot)

		var leg_pivot := Node3D.new()
		leg_pivot.position = Vector3(side * 0.17, 0.78, 0)
		player.add_child(leg_pivot)
		var thigh := MeshInstance3D.new()
		var thigh_mesh := CylinderMesh.new()
		thigh_mesh.top_radius = 0.13
		thigh_mesh.bottom_radius = 0.17
		thigh_mesh.height = 0.52
		thigh.mesh = thigh_mesh
		thigh.position.y = -0.25
		thigh.material_override = pants_mat
		leg_pivot.add_child(thigh)
		var knee := MeshInstance3D.new()
		var knee_mesh := SphereMesh.new()
		knee_mesh.radius = 0.13
		knee_mesh.height = 0.16
		knee.mesh = knee_mesh
		knee.position.y = -0.49
		knee.material_override = pants_mat
		leg_pivot.add_child(knee)
		var shin := MeshInstance3D.new()
		var shin_mesh := CylinderMesh.new()
		shin_mesh.top_radius = 0.11
		shin_mesh.bottom_radius = 0.085
		shin_mesh.height = 0.43
		shin.mesh = shin_mesh
		shin.position.y = -0.67
		shin.material_override = pants_mat
		leg_pivot.add_child(shin)
		var boot := MeshInstance3D.new()
		var boot_mesh := BoxMesh.new()
		boot_mesh.size = Vector3(0.29, 0.19, 0.43)
		boot.mesh = boot_mesh
		boot.position = Vector3(0, -0.94, -0.085)
		boot.rotation_degrees.x = -4
		boot.material_override = dark_mat
		leg_pivot.add_child(boot)
		animated_legs.append(leg_pivot)

	# Kantong/perlengkapan di punggung.
	var backpack := MeshInstance3D.new()
	var pack_mesh := BoxMesh.new()
	pack_mesh.size = Vector3(0.38, 0.48, 0.18)
	backpack.mesh = pack_mesh
	backpack.position = Vector3(0, 1.24, 0.25)
	backpack.material_override = cap_mat
	player.add_child(backpack)
	var pack_pocket := MeshInstance3D.new()
	var pack_pocket_mesh := BoxMesh.new()
	pack_pocket_mesh.size = Vector3(0.25, 0.17, 0.04)
	pack_pocket.mesh = pack_pocket_mesh
	pack_pocket.position = Vector3(0, 1.13, 0.37)
	pack_pocket.material_override = uniform
	player.add_child(pack_pocket)
	_ensure_held_tool()

	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.85
	collision.shape = shape
	collision.position.y = 0.93
	player.add_child(collision)

	camera_rig = Node3D.new()
	camera_rig.name = "FollowCameraRig"
	camera_rig.position = player.position + Vector3(0, 2.8, 0)
	camera_rig.rotation.x = camera_pitch
	add_child(camera_rig)
	camera = Camera3D.new()
	camera.position = Vector3(0, 0.2, 7.2)
	camera.fov = 85.0
	camera.look_at_from_position(camera.position, Vector3(0, 0.2, 0))
	camera.current = true
	camera_rig.add_child(camera)

func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)

	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	panel.custom_minimum_size = Vector2(330, 120)
	hud.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var heading := Label.new()
	heading.text = "LASKAR HIJAU | RAWAT TAMAN"
	heading.add_theme_font_size_override("font_size", 19)
	column.add_child(heading)
	status_label = Label.new()
	column.add_child(status_label)
	progress_label = Label.new()
	column.add_child(progress_label)
	selected_tool_label = Label.new()
	column.add_child(selected_tool_label)

	task_label = Label.new()
	task_label.position = Vector2(18, 145)
	task_label.add_theme_font_size_override("font_size", 17)
	hud.add_child(task_label)

	var tool_panel := PanelContainer.new()
	tool_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	tool_panel.position = Vector2(0, -190)
	tool_panel.offset_left = 150
	tool_panel.offset_right = -8
	tool_panel.custom_minimum_size = Vector2(0, 166)
	hud.add_child(tool_panel)
	var tool_row := GridContainer.new()
	tool_row.columns = 3
	tool_row.add_theme_constant_override("h_separation", 4)
	tool_row.add_theme_constant_override("v_separation", 4)
	tool_panel.add_child(tool_row)
	for tool_name in TOOLS:
		var button := Button.new()
		button.text = _short_tool_name(tool_name)
		button.custom_minimum_size = Vector2(0, 48)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select_tool.bind(tool_name))
		tool_row.add_child(button)
		tool_buttons.append(button)

	var viewport_size := get_viewport().get_visible_rect().size
	joystick_center = Vector2(88, viewport_size.y - 112)
	joystick_base = Panel.new()
	joystick_base.name = "JoystickBase"
	joystick_base.position = joystick_center - Vector2(70, 70)
	joystick_base.size = Vector2(140, 140)
	joystick_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joystick_base.modulate = Color(0.75, 0.9, 0.75, 0.58)
	hud.add_child(joystick_base)
	joystick_knob = Panel.new()
	joystick_knob.name = "JoystickKnob"
	joystick_knob.position = joystick_center - Vector2(27, 27)
	joystick_knob.size = Vector2(54, 54)
	joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joystick_knob.modulate = Color(0.08, 0.42, 0.16, 0.9)
	hud.add_child(joystick_knob)

	run_button = Button.new()
	run_button.text = "LARI"
	run_button.custom_minimum_size = Vector2(92, 58)
	run_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	run_button.position = Vector2(-108, -300)
	run_button.toggle_mode = true
	run_button.toggled.connect(func(active: bool):
		is_running = active
		run_button.text = "JALAN" if active else "LARI"
	)
	hud.add_child(run_button)

	interact_button = Button.new()
	interact_button.text = "KERJAKAN"
	interact_button.custom_minimum_size = Vector2(142, 64)
	interact_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	interact_button.position = Vector2(-158, -225)
	interact_button.pressed.connect(_do_task)
	hud.add_child(interact_button)
	_refresh_tool_buttons()

func _short_tool_name(tool_name: String) -> String:
	match tool_name:
		"Tanpa alat": return "Kosong"
		"Kantong sampah": return "Kantong"
		"Gunting pangkas": return "Gunting"
		"Mesin pangkas dahan": return "Pangkas dahan"
		"Mesin potong pohon": return "Potong pohon"
		"Mesin babat rumput": return "Babat rumput"
		"Selang air": return "Selang"
	return tool_name

func _select_tool(tool_name: String) -> void:
	selected_tool = tool_name
	_ensure_held_tool()
	_refresh_tool_buttons()
	_update_nearby_task()

func _refresh_tool_buttons() -> void:
	for i in range(tool_buttons.size()):
		tool_buttons[i].modulate = Color(0.65, 1.0, 0.65) if TOOLS[i] == selected_tool else Color.WHITE
	if is_instance_valid(selected_tool_label):
		selected_tool_label.text = "Alat aktif: " + selected_tool

func _input(event: InputEvent) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < viewport_size.x * 0.48 and event.position.y > viewport_size.y - 245:
				joystick_touch_id = event.index
				_update_joystick(event.position)
			elif event.position.x >= viewport_size.x * 0.48 and event.position.y < viewport_size.y - 115:
				camera_touch_id = event.index
				camera_last_pos = event.position
		else:
			if event.index == joystick_touch_id:
				joystick_touch_id = -1
				move_vector = Vector2.ZERO
				_update_joystick_visual(Vector2.ZERO)
			if event.index == camera_touch_id:
				camera_touch_id = -1
	elif event is InputEventScreenDrag:
		if event.index == joystick_touch_id:
			_update_joystick(event.position)
		elif event.index == camera_touch_id:
			_rotate_camera(event.position - camera_last_pos)
			camera_last_pos = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and event.position.x < viewport_size.x * 0.48 and event.position.y > viewport_size.y - 245:
			joystick_touch_id = 99
			_update_joystick(event.position)
		elif event.pressed and event.position.x >= viewport_size.x * 0.48 and event.position.y < viewport_size.y - 115:
			camera_touch_id = 99
			camera_last_pos = event.position
		elif not event.pressed:
			if joystick_touch_id == 99:
				joystick_touch_id = -1
				move_vector = Vector2.ZERO
				_update_joystick_visual(Vector2.ZERO)
			if camera_touch_id == 99:
				camera_touch_id = -1
	elif event is InputEventMouseMotion:
		if joystick_touch_id == 99 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_update_joystick(event.position)
		elif camera_touch_id == 99 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_rotate_camera(event.position - camera_last_pos)
			camera_last_pos = event.position

func _update_joystick(screen_position: Vector2) -> void:
	var offset := screen_position - joystick_center
	if offset.length() > 52.0:
		offset = offset.normalized() * 52.0
	move_vector = Vector2(offset.x / 52.0, -offset.y / 52.0)
	_update_joystick_visual(offset)

func _update_joystick_visual(offset: Vector2) -> void:
	if is_instance_valid(joystick_knob):
		joystick_knob.position = joystick_center + offset - Vector2(27, 27)

func _rotate_camera(delta: Vector2) -> void:
	if not is_instance_valid(camera_rig):
		return
	camera_rig.rotation.y -= delta.x * 0.006
	camera_pitch = clamp(camera_pitch - delta.y * 0.004, -0.85, 0.18)
	camera_rig.rotation.x = camera_pitch

func _add_box(pos: Vector3, size: Vector3, color: Color) -> void:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	node.mesh = box
	node.position = pos
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	node.material_override = material
	add_child(node)

func _add_tree(pos: Vector3) -> void:
	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22
	trunk_mesh.bottom_radius = 0.32
	trunk_mesh.height = 2.8
	trunk.mesh = trunk_mesh
	trunk.position = pos + Vector3(0, 1.4, 0)
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.32, 0.19, 0.10)
	trunk.material_override = bark
	add_child(trunk)
	var crown := MeshInstance3D.new()
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.35
	crown_mesh.height = 2.3
	crown.mesh = crown_mesh
	crown.position = pos + Vector3(0, 3.2, 0)
	var leaves := StandardMaterial3D.new()
	leaves.albedo_color = Color(0.10, 0.36, 0.13)
	crown.material_override = leaves
	add_child(crown)

func _add_bench(pos: Vector3) -> void:
	_add_box(pos + Vector3(0, 0.55, 0), Vector3(1.8, 0.16, 0.55), Color(0.38, 0.22, 0.11))
	_add_box(pos + Vector3(0, 0.9, -0.22), Vector3(1.8, 0.65, 0.14), Color(0.38, 0.22, 0.11))

func _add_lamp(pos: Vector3) -> void:
	_add_box(pos + Vector3(0, 1.7, 0), Vector3(0.12, 3.4, 0.12), Color(0.18, 0.19, 0.20))
	_add_box(pos + Vector3(0, 3.45, 0), Vector3(0.65, 0.22, 0.45), Color(0.95, 0.88, 0.55))

func _add_sign(pos: Vector3) -> void:
	_add_box(pos + Vector3(0, 1.3, 0), Vector3(3.2, 1.3, 0.16), Color(0.04, 0.32, 0.12))

func _add_task(pos: Vector3, title: String, required_tool: String, color: Color) -> void:
	var task := Node3D.new()
	task.position = pos
	task.set_meta("title", title)
	task.set_meta("required_tool", required_tool)
	task.set_meta("done", false)
	add_child(task)

	var visual := Node3D.new()
	visual.name = "Visual"
	task.add_child(visual)
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.82
	var dark_material := StandardMaterial3D.new()
	dark_material.albedo_color = Color(0.12, 0.14, 0.12)

	match required_tool:
		"Kantong sampah":
			var body := MeshInstance3D.new()
			var bottle := CapsuleMesh.new()
			bottle.radius = 0.13
			bottle.height = 0.52
			body.mesh = bottle
			body.rotation_degrees.z = 72
			body.material_override = material
			visual.add_child(body)
			var cap := MeshInstance3D.new()
			var cap_mesh := CylinderMesh.new()
			cap_mesh.top_radius = 0.045
			cap_mesh.bottom_radius = 0.045
			cap_mesh.height = 0.07
			cap.mesh = cap_mesh
			cap.position = Vector3(0.16, 0.2, 0)
			cap.material_override = dark_material
			visual.add_child(cap)
		"Sampah kertas":
			var paper := MeshInstance3D.new()
			var paper_mesh := BoxMesh.new()
			paper_mesh.size = Vector3(0.42, 0.035, 0.32)
			paper.mesh = paper_mesh
			paper.rotation_degrees = Vector3(8, 18, 12)
			paper.material_override = material
			visual.add_child(paper)
			var fold := MeshInstance3D.new()
			var fold_mesh := BoxMesh.new()
			fold_mesh.size = Vector3(0.13, 0.045, 0.12)
			fold.mesh = fold_mesh
			fold.position = Vector3(0.08, 0.025, -0.03)
			fold.rotation_degrees.y = 25
			fold.material_override = dark_material
			visual.add_child(fold)
		"Gunting pangkas", "Selang air":
			var stem := MeshInstance3D.new()
			var stem_mesh := CylinderMesh.new()
			stem_mesh.top_radius = 0.035
			stem_mesh.bottom_radius = 0.06
			stem_mesh.height = 0.58
			stem.mesh = stem_mesh
			stem.position.y = 0.18
			stem.material_override = dark_material
			visual.add_child(stem)
			for i in range(5):
				var leaf := MeshInstance3D.new()
				var leaf_mesh := SphereMesh.new()
				leaf_mesh.radius = 0.22
				leaf_mesh.height = 0.38
				leaf.mesh = leaf_mesh
				leaf.position = Vector3(cos(i * TAU / 5.0) * 0.2, 0.28 + float(i % 2) * 0.12, sin(i * TAU / 5.0) * 0.2)
				leaf.scale = Vector3(0.8, 0.65, 0.8)
				leaf.material_override = material
				visual.add_child(leaf)
		"Mesin pangkas dahan", "Mesin potong pohon":
			var log := MeshInstance3D.new()
			var log_mesh := CylinderMesh.new()
			log_mesh.top_radius = 0.18
			log_mesh.bottom_radius = 0.22
			log_mesh.height = 0.62
			log.mesh = log_mesh
			log.rotation_degrees.z = 90
			log.material_override = material
			visual.add_child(log)
		"Mesin babat rumput":
			for i in range(7):
				var blade := MeshInstance3D.new()
				var blade_mesh := BoxMesh.new()
				blade_mesh.size = Vector3(0.07, 0.5, 0.035)
				blade.mesh = blade_mesh
				blade.position = Vector3(cos(i * TAU / 7.0) * 0.18, 0.12, sin(i * TAU / 7.0) * 0.18)
				blade.rotation.z = -0.22
				blade.material_override = material
				visual.add_child(blade)

	# Cincin penanda tetap terlihat dari jarak dekat, tanpa menutupi objek tugas.
	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.42
	ring_mesh.outer_radius = 0.49
	ring.mesh = ring_mesh
	ring.position.y = -0.18
	var ring_material := StandardMaterial3D.new()
	ring_material.albedo_color = color.lightened(0.18)
	ring_material.emission_enabled = true
	ring_material.emission = color * 0.18
	ring.material_override = ring_material
	visual.add_child(ring)
	tasks.append(task)
	total_tasks += 1

func _update_nearby_task() -> void:
	nearby_task = null
	var nearest := INTERACT_DISTANCE
	for task in tasks:
		if not is_instance_valid(task) or task.get_meta("done"):
			continue
		var distance := player.global_position.distance_to(task.global_position)
		if distance < nearest:
			nearest = distance
			nearby_task = task
	if is_instance_valid(nearby_task):
		var required := str(nearby_task.get_meta("required_tool"))
		task_label.text = "Tugas: " + str(nearby_task.get_meta("title")) + " | Perlu: " + required
		interact_button.disabled = selected_tool != required
		if selected_tool != required:
			task_label.text += " | Pilih alat yang sesuai."
	else:
		task_label.text = "Dekati penanda tugas untuk mulai bekerja."
		interact_button.disabled = true

func _do_task() -> void:
	if not is_instance_valid(nearby_task):
		return
	var required := str(nearby_task.get_meta("required_tool"))
	if selected_tool != required:
		return
	nearby_task.set_meta("done", true)
	_play_work_animation()
	var finished_task := nearby_task
	nearby_task = null
	var visual := finished_task.get_node_or_null("Visual") as Node3D
	if visual:
		var tween := create_tween()
		tween.set_parallel(true)
		tween.tween_property(visual, "scale", Vector3(0.05, 0.05, 0.05), 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tween.tween_property(visual, "position", visual.position + Vector3(0, 0.8, 0), 0.28)
		tween.chain().tween_callback(finished_task.queue_free)
	else:
		finished_task.queue_free()
	score += 100
	completed_tasks += 1
	_update_hud()
	_update_nearby_task()


func _update_character_animation() -> void:
	if not is_instance_valid(player):
		return
	var moving := Vector2(player.velocity.x, player.velocity.z).length() > 0.35
	var phase := game_clock * (12.0 if is_running else 8.0)
	for i in range(animated_legs.size()):
		if is_instance_valid(animated_legs[i]):
			animated_legs[i].rotation.x = sin(phase + (PI if i == 1 else 0.0)) * (0.48 if moving else 0.025)
	for i in range(animated_arms.size()):
		if is_instance_valid(animated_arms[i]):
			var swing := sin(phase + (PI if i == 0 else 0.0)) * 0.34 if moving else 0.0
			animated_arms[i].rotation.x = swing
			animated_arms[i].rotation.z = (-0.18 if i == 0 else 0.18) + (0.35 if work_animation_time > 0.0 and i == 1 else 0.0)

func _ensure_held_tool() -> void:
	if not is_instance_valid(player):
		return
	if is_instance_valid(held_tool):
		held_tool.queue_free()
	held_tool = Node3D.new()
	held_tool.name = "AlatAktif"
	held_tool.position = Vector3(0.58, 0.92, -0.28)
	player.add_child(held_tool)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.16, 0.18, 0.17)
	var grip := StandardMaterial3D.new()
	grip.albedo_color = Color(0.12, 0.34, 0.16)
	var accent := StandardMaterial3D.new()
	accent.albedo_color = Color(0.78, 0.82, 0.12)
	var shaft := MeshInstance3D.new()
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.top_radius = 0.035
	shaft_mesh.bottom_radius = 0.045
	shaft_mesh.height = 0.58
	shaft.mesh = shaft_mesh
	shaft.rotation.z = PI / 2.0
	shaft.material_override = grip
	held_tool.add_child(shaft)
	match selected_tool:
		"Kantong sampah":
			var bag := MeshInstance3D.new()
			var bag_mesh := BoxMesh.new()
			bag_mesh.size = Vector3(0.32, 0.38, 0.18)
			bag.mesh = bag_mesh
			bag.position = Vector3(0.28, -0.18, 0)
			bag.material_override = accent
			held_tool.add_child(bag)
		"Gunting pangkas":
			for side in [-1.0, 1.0]:
				var blade := MeshInstance3D.new()
				var blade_mesh := BoxMesh.new()
				blade_mesh.size = Vector3(0.48, 0.035, 0.045)
				blade.mesh = blade_mesh
				blade.position = Vector3(0.42, side * 0.11, 0)
				blade.rotation.z = side * 0.22
				blade.material_override = metal
				held_tool.add_child(blade)
		"Mesin pangkas dahan", "Mesin potong pohon":
			var motor := MeshInstance3D.new()
			var motor_mesh := BoxMesh.new()
			motor_mesh.size = Vector3(0.38, 0.22, 0.2)
			motor.mesh = motor_mesh
			motor.position = Vector3(0.26, 0, 0)
			motor.material_override = accent
			held_tool.add_child(motor)
			var bar := MeshInstance3D.new()
			var bar_mesh := BoxMesh.new()
			bar_mesh.size = Vector3(0.62, 0.07, 0.09)
			bar.mesh = bar_mesh
			bar.position = Vector3(0.68, 0.02, 0)
			bar.material_override = metal
			held_tool.add_child(bar)
		"Mesin babat rumput":
			var guard := MeshInstance3D.new()
			var guard_mesh := BoxMesh.new()
			guard_mesh.size = Vector3(0.42, 0.08, 0.16)
			guard.mesh = guard_mesh
			guard.position = Vector3(0.58, -0.22, 0)
			guard.material_override = accent
			held_tool.add_child(guard)
		"Selang air":
			var nozzle := MeshInstance3D.new()
			var nozzle_mesh := CylinderMesh.new()
			nozzle_mesh.top_radius = 0.025
			nozzle_mesh.bottom_radius = 0.075
			nozzle_mesh.height = 0.24
			nozzle.mesh = nozzle_mesh
			nozzle.position = Vector3(0.43, 0, 0)
			nozzle.rotation.z = PI / 2.0
			nozzle.material_override = metal
			held_tool.add_child(nozzle)

func _play_work_animation() -> void:
	work_animation_time = 0.65
	if animated_arms.size() >= 2:
		var arm := animated_arms[1]
		var tween := create_tween()
		tween.tween_property(arm, "rotation:x", -0.85, 0.16)
		tween.tween_property(arm, "rotation:x", 0.35, 0.18)
		tween.tween_property(arm, "rotation:x", 0.18, 0.20)
	if is_instance_valid(held_tool):
		var tool_tween := create_tween()
		tool_tween.tween_property(held_tool, "rotation:z", -0.5, 0.16)
		tool_tween.tween_property(held_tool, "rotation:z", 0.22, 0.18)
		tool_tween.tween_property(held_tool, "rotation:z", 0.0, 0.20)
	var timer := get_tree().create_timer(0.65)
	timer.timeout.connect(func(): work_animation_time = 0.0)

func _update_hud() -> void:
	status_label.text = "Petugas taman | Poin: " + str(score)
	progress_label.text = "Misi selesai: " + str(completed_tasks) + "/" + str(total_tasks)
	_refresh_tool_buttons()
