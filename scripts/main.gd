extends Node3D

const WALK_SPEED := 5.0
const GRAVITY := 18.0
const INTERACT_DISTANCE := 3.2

var player: CharacterBody3D
var camera_pivot: Node3D
var camera: Camera3D
var hud: CanvasLayer
var status_label: Label
var task_label: Label
var progress_label: Label
var interact_button: Button
var move_vector := Vector2.ZERO
var score := 0
var cleaned := 0
var total_tasks := 0
var nearby_task: Node3D
var tasks: Array[Node3D] = []

func _ready() -> void:
	_build_world()
	_build_player()
	_build_hud()
	_update_hud()

func _process(_delta: float) -> void:
	_update_nearby_task()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	var direction := Vector3(move_vector.x, 0.0, move_vector.y)
	if direction.length() < 0.05:
		direction = Vector3(
			Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
			0.0,
			Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
		)
	direction = direction.normalized()
	player.velocity.x = direction.x * WALK_SPEED
	player.velocity.z = direction.z * WALK_SPEED
	if not player.is_on_floor():
		player.velocity.y -= GRAVITY * delta
	else:
		player.velocity.y = 0.0
	if direction.length() > 0.1:
		player.rotation.y = atan2(direction.x, direction.z)
	player.move_and_slide()
	if Input.is_action_just_pressed("interact"):
		_do_task()

func _build_world() -> void:
	var ground := MeshInstance3D.new()
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(42, 42)
	ground.mesh = ground_mesh
	ground.position.y = -0.08
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.22, 0.48, 0.20)
	ground.material_override = grass
	add_child(ground)

	_add_box(Vector3(0, -0.02, 0), Vector3(10, 0.08, 34), Color(0.72, 0.66, 0.52))
	_add_box(Vector3(-12, -0.02, 0), Vector3(5, 0.08, 34), Color(0.72, 0.66, 0.52))
	_add_box(Vector3(12, -0.02, 0), Vector3(5, 0.08, 34), Color(0.72, 0.66, 0.52))

	for z in [-13.0, -6.0, 2.0, 10.0, 16.0]:
		_add_tree(Vector3(-16, 0, z))
		_add_tree(Vector3(16, 0, z))
		_add_bench(Vector3(-5.5, 0, z + 2.5))
		_add_bench(Vector3(5.5, 0, z + 2.5))

	_add_lamp(Vector3(-3.5, 0, -8))
	_add_lamp(Vector3(3.5, 0, 6))
	_add_sign(Vector3(0, 0, -17))

	_add_task(Vector3(-2.0, 0.25, -4.0), "Sampah plastik", "Pungut sampah", Color(0.95, 0.75, 0.12))
	_add_task(Vector3(2.0, 0.25, 1.0), "Sampah kertas", "Pungut sampah", Color(0.82, 0.82, 0.78))
	_add_task(Vector3(-2.5, 0.25, 8.0), "Rumput liar", "Rapikan rumput", Color(0.18, 0.75, 0.18))
	_add_task(Vector3(2.5, 0.25, 13.0), "Tanaman kering", "Siram tanaman", Color(0.2, 0.65, 0.95))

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
	player.position = Vector3(0, 1.0, 15)
	add_child(player)

	var capsule := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.38
	mesh.height = 1.7
	capsule.mesh = mesh
	var uniform := StandardMaterial3D.new()
	uniform.albedo_color = Color(0.05, 0.42, 0.16)
	capsule.material_override = uniform
	capsule.position.y = 0.85
	player.add_child(capsule)

	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.25
	head_mesh.height = 0.5
	head.mesh = head_mesh
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.78, 0.57, 0.40)
	head.material_override = skin
	head.position.y = 1.85
	player.add_child(head)

	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.38
	shape.height = 1.7
	collision.shape = shape
	collision.position.y = 0.85
	player.add_child(collision)

	camera_pivot = Node3D.new()
	camera_pivot.position = Vector3(0, 3.4, 6.5)
	player.add_child(camera_pivot)
	camera = Camera3D.new()
	camera.position = Vector3(0, 1.0, 7.5)
	camera.look_at_from_position(camera.position, Vector3(0, 1.0, 0))
	camera.current = true
	camera_pivot.add_child(camera)

func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var panel := PanelContainer.new()
	panel.position = Vector2(18, 18)
	panel.custom_minimum_size = Vector2(330, 112)
	hud.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var heading := Label.new()
	heading.text = "LASKAR HIJAU  |  RAWAT TAMAN"
	heading.add_theme_font_size_override("font_size", 20)
	column.add_child(heading)
	status_label = Label.new()
	column.add_child(status_label)
	progress_label = Label.new()
	column.add_child(progress_label)
	task_label = Label.new()
	task_label.position = Vector2(18, 145)
	task_label.add_theme_font_size_override("font_size", 18)
	hud.add_child(task_label)

	var controls := HBoxContainer.new()
	controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	controls.position = Vector2(18, -112)
	controls.add_theme_constant_override("separation", 8)
	hud.add_child(controls)
	_add_move_button(controls, "◀", Vector2(-1, 0))
	_add_move_button(controls, "▲", Vector2(0, -1))
	_add_move_button(controls, "▼", Vector2(0, 1))
	_add_move_button(controls, "▶", Vector2(1, 0))

	interact_button = Button.new()
	interact_button.text = "KERJAKAN"
	interact_button.custom_minimum_size = Vector2(150, 64)
	interact_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	interact_button.position = Vector2(-172, -92)
	interact_button.pressed.connect(_do_task)
	hud.add_child(interact_button)

func _add_move_button(parent: HBoxContainer, caption: String, axis: Vector2) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(62, 62)
	button.button_down.connect(func(): move_vector = axis)
	button.button_up.connect(func(): move_vector = Vector2.ZERO)
	parent.add_child(button)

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

func _add_task(pos: Vector3, title: String, action: String, color: Color) -> void:
	var task := Node3D.new()
	task.position = pos
	task.set_meta("title", title)
	task.set_meta("action", action)
	task.set_meta("done", false)
	add_child(task)
	var marker := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.35
	mesh.height = 0.55
	marker.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color * 0.25
	marker.material_override = material
	task.add_child(marker)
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
		task_label.text = "Tugas: " + str(nearby_task.get_meta("title")) + " — " + str(nearby_task.get_meta("action"))
		interact_button.disabled = false
	else:
		task_label.text = "Dekati penanda tugas untuk mulai bekerja."
		interact_button.disabled = true

func _do_task() -> void:
	if not is_instance_valid(nearby_task):
		return
	nearby_task.set_meta("done", true)
	nearby_task.queue_free()
	score += 100
	cleaned += 1
	_update_hud()
	_update_nearby_task()

func _update_hud() -> void:
	status_label.text = "Petugas taman  |  Poin: " + str(score)
	progress_label.text = "Tugas selesai: " + str(cleaned) + "/" + str(total_tasks)
