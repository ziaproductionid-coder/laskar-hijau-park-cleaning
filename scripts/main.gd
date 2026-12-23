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
var player_model: Node3D
var model_animation_player: AnimationPlayer
var idle_animation_name := ""
var walk_animation_name := ""
var run_animation_name := ""
var work_animation_name := ""
var work_animation_time := 0.0

func _ready() -> void:
	_build_world()
	_build_player()
	_build_hud()
	_update_hud()

func _process(delta: float) -> void:
	# Kamera berada di root scene, bukan anak karakter. Ikuti pemain dengan
	# damping halus agar gerakan kamera terasa lebih sinematik di perangkat sentuh.
	if is_instance_valid(player) and is_instance_valid(camera_rig):
		var camera_target := player.global_position + Vector3(0, 2.8, 0)
		camera_rig.global_position = camera_rig.global_position.lerp(camera_target, 1.0 - exp(-7.5 * delta))
	game_clock += delta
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
	# Akselerasi dan deselerasi bertahap menghindari gerakan robotik yang
	# langsung mencapai kecepatan penuh setiap joystick disentuh.
	var acceleration := 13.0 if direction.length() > 0.1 else 18.0
	player.velocity.x = move_toward(player.velocity.x, direction.x * speed, acceleration * delta)
	player.velocity.z = move_toward(player.velocity.z, direction.z * speed, acceleration * delta)
	if not player.is_on_floor():
		player.velocity.y -= GRAVITY * delta
	else:
		player.velocity.y = 0.0
	if direction.length() > 0.1:
		# Model karakter menghadap sumbu -Z; gunakan arah hadap yang sama
		# dengan vektor gerak agar tidak terlihat berjalan mundur.
		player.rotation.y = atan2(-direction.x, -direction.z)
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
	_build_realistic_park_details()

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
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	environment.tonemap_white = 1.15
	world_env.name = "WorldEnvironment"
	world_env.environment = environment
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	sun.light_angular_distance = 0.35
	sun.name = "DirectionalLight3D"
	add_child(sun)


func _build_realistic_park_details() -> void:
	# Lapisan taman tambahan: tepian jalur, bed tanaman, semak, bunga,
	# batu alam dan detail vegetasi. Dibuat ringan agar tetap ramah Android.
	var path_edge := _uniform_material(Color(0.48, 0.43, 0.34))
	var hedge_mat := _uniform_material(Color(0.075, 0.27, 0.105))
	var hedge_light := _uniform_material(Color(0.12, 0.39, 0.14))
	var soil_mat := _uniform_material(Color(0.24, 0.16, 0.095))
	var flower_colors: Array[Color] = [
		Color(0.92, 0.36, 0.30), Color(0.98, 0.76, 0.20),
		Color(0.82, 0.56, 0.82), Color(0.95, 0.88, 0.70)
	]
	# Tepi jalur batu memberi batas visual antara rumput dan pedestrian.
	for side in [-1.0, 1.0]:
		_add_box(Vector3(side * 5.12, 0.045, 0), Vector3(0.16, 0.12, 34), Color(0.48, 0.43, 0.34))
		# Bed tanaman memanjang di sisi jalur.
		_add_box(Vector3(side * 8.3, 0.08, 0), Vector3(1.7, 0.12, 30), Color(0.24, 0.16, 0.095))
		for i in range(18):
			var z := -14.0 + float(i) * 1.65
			_add_shrub(Vector3(side * (7.7 + float(i % 3) * 0.32), 0.12, z), 0.42 + float(i % 2) * 0.12, hedge_mat, hedge_light)
			if i % 3 == 0:
				_add_flower_clump(Vector3(side * 8.55, 0.15, z + 0.5), flower_colors[i % flower_colors.size()])
	# Tanaman hias rendah di sekitar bangku dan area terbuka.
	for i in range(14):
		var x := -4.4 + float(i % 7) * 1.45
		var z := -14.0 + float(i / 7) * 27.0
		_add_shrub(Vector3(x, 0.08, z), 0.32, hedge_mat, hedge_light)
	# Batu kecil dan rumpun rumput liar sebagai detail permukaan.
	for i in range(42):
		var x := -15.0 + float((i * 17) % 29)
		var z := -15.0 + float((i * 11) % 30)
		if absf(x) < 5.7:
			continue
		var pebble := MeshInstance3D.new()
		var pebble_mesh := SphereMesh.new()
		pebble_mesh.radius = 0.10 + float(i % 3) * 0.025
		pebble_mesh.height = 0.07 + float(i % 2) * 0.025
		pebble.mesh = pebble_mesh
		pebble.position = Vector3(x, 0.035, z)
		pebble.rotation.y = float(i) * 0.71
		pebble.material_override = _uniform_material(Color(0.36, 0.34, 0.29))
		add_child(pebble)
	# Beberapa pohon memiliki tajuk berlapis agar tidak tampak seperti bola tunggal.
	for pos in [Vector3(-16, 0, -9), Vector3(16, 0, 5), Vector3(-16, 0, 14), Vector3(16, 0, -14)]:
		_add_tree_detail(pos)

	# Kabut tipis jarak jauh dan bayangan lembut menambah kedalaman suasana.
	var environment_node := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if environment_node and environment_node.environment:
		environment_node.environment.fog_enabled = true
		environment_node.environment.fog_light_color = Color(0.68, 0.77, 0.68)
		environment_node.environment.fog_density = 0.006
	var sun := get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if sun:
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 45.0
		sun.light_angular_distance = 0.35

func _add_shrub(pos: Vector3, size: float, base_material: Material, light_material: Material) -> void:
	for i in range(3):
		var leaf := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = size * (0.52 if i == 1 else 0.43)
		mesh.height = size * (0.85 if i == 1 else 0.72)
		leaf.mesh = mesh
		leaf.position = pos + Vector3((float(i) - 1.0) * size * 0.42, size * (0.30 + float(i % 2) * 0.12), 0)
		leaf.material_override = light_material if i == 1 else base_material
		add_child(leaf)

func _add_flower_clump(pos: Vector3, flower_color: Color) -> void:
	var stem_material := _uniform_material(Color(0.10, 0.30, 0.09))
	var petal_material := _uniform_material(flower_color)
	for i in range(5):
		var stem := MeshInstance3D.new()
		var stem_mesh := CylinderMesh.new()
		stem_mesh.top_radius = 0.012
		stem_mesh.bottom_radius = 0.018
		stem_mesh.height = 0.30 + float(i % 2) * 0.08
		stem.mesh = stem_mesh
		stem.position = pos + Vector3((float(i) - 2.0) * 0.09, 0.16, 0)
		stem.material_override = stem_material
		add_child(stem)
		var bloom := MeshInstance3D.new()
		var bloom_mesh := SphereMesh.new()
		bloom_mesh.radius = 0.075
		bloom_mesh.height = 0.07
		bloom.mesh = bloom_mesh
		bloom.position = stem.position + Vector3(0, 0.17, 0)
		bloom.material_override = petal_material
		add_child(bloom)

func _add_tree_detail(pos: Vector3) -> void:
	var trunk_material := _uniform_material(Color(0.25, 0.14, 0.075))
	var leaf_materials: Array[Material] = [
		_uniform_material(Color(0.055, 0.25, 0.085)),
		_uniform_material(Color(0.085, 0.34, 0.11)),
		_uniform_material(Color(0.13, 0.40, 0.14))
	]
	for branch_index in range(3):
		var branch := MeshInstance3D.new()
		var branch_mesh := CylinderMesh.new()
		branch_mesh.top_radius = 0.055
		branch_mesh.bottom_radius = 0.11
		branch_mesh.height = 1.55
		branch.mesh = branch_mesh
		branch.position = pos + Vector3(0, 2.35, 0)
		branch.rotation_degrees = Vector3(0, float(branch_index) * 120.0, 48.0)
		branch.material_override = trunk_material
		add_child(branch)
	for i in range(7):
		var crown := MeshInstance3D.new()
		var crown_mesh := SphereMesh.new()
		crown_mesh.radius = 0.85 + float(i % 3) * 0.12
		crown_mesh.height = 1.35 + float(i % 2) * 0.18
		crown.mesh = crown_mesh
		var angle := float(i) * TAU / 7.0
		crown.position = pos + Vector3(cos(angle) * 0.72, 3.05 + float(i % 3) * 0.30, sin(angle) * 0.72)
		crown.material_override = leaf_materials[i % leaf_materials.size()]
		add_child(crown)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "PetugasLaskarHijau"
	player.position = Vector3(0, 0.0, 15)
	add_child(player)

	# Arjun dari Avatar Studio (Microsoft Rocketbox, lisensi MIT).
	var model_scene := load("res://assets/arjun_laskar.glb") as PackedScene
	if model_scene:
		player_model = model_scene.instantiate() as Node3D
		player_model.name = "ModelManusiaLaskarHijau"
		player_model.rotation.y = PI
		player_model.scale = Vector3.ONE
		player.add_child(player_model)
		_apply_laskar_uniform_tint(player_model)
		var anim_nodes := player_model.find_children("*", "AnimationPlayer", true, false)
		if anim_nodes.size() > 0:
			model_animation_player = anim_nodes[0] as AnimationPlayer
			for animation_name in model_animation_player.get_animation_list():
				var lower_name := animation_name.to_lower()
				if idle_animation_name == "" and "idle" in lower_name:
					idle_animation_name = animation_name
				if walk_animation_name == "" and ("walk" in lower_name or "jog" in lower_name):
					walk_animation_name = animation_name
				if run_animation_name == "" and ("run" in lower_name or "sprint" in lower_name):
					run_animation_name = animation_name
				if work_animation_name == "" and ("work" in lower_name or "cut" in lower_name or "prune" in lower_name):
					work_animation_name = animation_name
	else:
		push_warning("Model Arjun tidak ditemukan; periksa assets/arjun_laskar.glb")

	# Bersihkan visual prosedural lama agar tidak bertumpuk dengan model manusia.
	for child in player.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).visible = false
		elif child is Node3D and child != player_model and child != held_tool:
			if child.name != "CollisionShape3D":
				child.visible = false

	_ensure_held_tool()
	if is_instance_valid(held_tool):
		held_tool.position = Vector3(0.38, 1.02, 0.34)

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

func _apply_laskar_uniform_tint(root: Node) -> void:
	# Pilih atasan kemeja dan celana modular Arjun; sembunyikan pakaian bawaan.
	var outfit_parts := {
		"Outfit_original": false, "Skin_original": false,
		"Outfit_formal": false, "Skin_formal": false,
		"Top_shirt": true, "Skin_shirt": true,
		"Top_tee": false, "Skin_tee": false,
		"Trousers": true, "Shoes": true
	}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		var label: String = str(mesh_node.name)
		if label.begins_with("mesh_") or label.is_valid_int():
			if mesh_node.get_parent():
				label = str(mesh_node.get_parent().name)
		if outfit_parts.has(label):
			mesh_node.visible = outfit_parts[label]
		for surface_index in range(mesh_node.mesh.get_surface_count()):
			var source_material := mesh_node.get_active_material(surface_index) as StandardMaterial3D
			if source_material == null:
				continue
			var material := source_material.duplicate() as StandardMaterial3D
			match label:
				"Top_shirt":
					# Hijau tua Laskar Hijau; tekstur kain dan lipatan asli tetap dipakai.
					material.albedo_color = Color(0.055, 0.34, 0.13, material.albedo_color.a)
				"Trousers":
					material.albedo_color = Color(0.035, 0.04, 0.045, material.albedo_color.a)
				"Shoes":
					material.albedo_color = Color(0.025, 0.025, 0.03, material.albedo_color.a)
			mesh_node.set_surface_override_material(surface_index, material)
	_add_laskar_uniform_details(root)

func _add_laskar_uniform_details(root: Node3D) -> void:
	# Detail tambahan ditempel relatif ke ukuran model Arjun, tanpa mengganti mesh tubuh.
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	var bounds := AABB()
	var has_bounds := false
	for item in meshes:
		var part := item as MeshInstance3D
		if part.mesh == null or not part.visible:
			continue
		var aabb := part.get_aabb()
		for ix in range(2):
			for iy in range(2):
				for iz in range(2):
					var corner := Vector3(
						aabb.position.x + aabb.size.x * ix,
						aabb.position.y + aabb.size.y * iy,
						aabb.position.z + aabb.size.z * iz
					)
					var local_corner := root.to_local(part.to_global(corner))
					if not has_bounds:
						bounds = AABB(local_corner, Vector3.ZERO)
						has_bounds = true
					else:
						bounds = bounds.expand(local_corner)
	if not has_bounds:
		return
	var w: float = bounds.size.x
	var h: float = bounds.size.y
	var d: float = bounds.size.z
	var cx: float = bounds.position.x + w * 0.5
	var front_z: float = bounds.position.z + d * 0.5
	var low_y: float = bounds.position.y
	var dark_green := _uniform_material(Color(0.035, 0.22, 0.085))
	var light_green := _uniform_material(Color(0.20, 0.62, 0.27))
	var reflective := _uniform_material(Color(0.78, 0.83, 0.82), 0.28)
	var black := _uniform_material(Color(0.018, 0.022, 0.02))

	# Kerah hitam polo: cincin kecil di pangkal leher.
	var collar := MeshInstance3D.new()
	var collar_mesh := TorusMesh.new()
	collar_mesh.inner_radius = maxf(w * 0.105, 0.075)
	collar_mesh.outer_radius = collar_mesh.inner_radius + 0.018
	collar.mesh = collar_mesh
	collar.rotation.x = PI / 2.0
	collar.position = Vector3(cx, low_y + h * 0.805, front_z * 0.15)
	collar.material_override = black
	root.add_child(collar)

	# Aksen hijau muda di bahu dan sisi badan.
	for side in [-1.0, 1.0]:
		var shoulder := MeshInstance3D.new()
		var shoulder_mesh := BoxMesh.new()
		shoulder_mesh.size = Vector3(w * 0.19, maxf(h * 0.012, 0.018), maxf(d * 0.13, 0.025))
		shoulder.mesh = shoulder_mesh
		shoulder.position = Vector3(cx + side * w * 0.205, low_y + h * 0.785, front_z * 0.68)
		shoulder.material_override = light_green
		root.add_child(shoulder)

		var side_accent := MeshInstance3D.new()
		var side_mesh := BoxMesh.new()
		side_mesh.size = Vector3(maxf(w * 0.018, 0.012), h * 0.16, maxf(d * 0.018, 0.012))
		side_accent.mesh = side_mesh
		side_accent.position = Vector3(cx + side * w * 0.19, low_y + h * 0.60, front_z * 0.72)
		side_accent.material_override = light_green
		root.add_child(side_accent)

		# List reflektif melingkar di area lengan atas, mengikuti siluet lengan.
		var sleeve_band := MeshInstance3D.new()
		var sleeve_mesh := TorusMesh.new()
		sleeve_mesh.inner_radius = maxf(w * 0.075, 0.045)
		sleeve_mesh.outer_radius = sleeve_mesh.inner_radius + 0.009
		sleeve_band.mesh = sleeve_mesh
		sleeve_band.rotation.y = PI / 2.0
		sleeve_band.position = Vector3(cx + side * w * 0.315, low_y + h * 0.715, front_z * 0.70)
		sleeve_band.material_override = reflective
		root.add_child(sleeve_band)

		# Garis hijau muda memanjang pada sisi luar lengan.
		var sleeve_accent := MeshInstance3D.new()
		var sleeve_accent_mesh := BoxMesh.new()
		sleeve_accent_mesh.size = Vector3(maxf(w * 0.014, 0.009), h * 0.105, maxf(d * 0.012, 0.008))
		sleeve_accent.mesh = sleeve_accent_mesh
		sleeve_accent.position = Vector3(cx + side * w * 0.355, low_y + h * 0.765, front_z * 0.70)
		sleeve_accent.material_override = light_green
		root.add_child(sleeve_accent)

	# Pita reflektif pada kedua kaki celana bagian bawah.
	var leg_offset: float = maxf(w * 0.085, 0.075)
	for side in [-1.0, 1.0]:
		for band_index in range(2):
			var band := MeshInstance3D.new()
			var band_mesh := TorusMesh.new()
			band_mesh.inner_radius = maxf(w * 0.065, 0.055)
			band_mesh.outer_radius = band_mesh.inner_radius + 0.012
			band.mesh = band_mesh
			band.rotation.x = PI / 2.0
			band.position = Vector3(cx + side * leg_offset, low_y + h * (0.105 + band_index * 0.035), 0.0)
			band.material_override = reflective
			root.add_child(band)

	# Patch identitas kecil di dada kiri, tanpa mengubah wajah atau bentuk karakter.
	var patch := MeshInstance3D.new()
	var patch_mesh := BoxMesh.new()
	patch_mesh.size = Vector3(w * 0.075, h * 0.045, 0.012)
	patch.mesh = patch_mesh
	patch.position = Vector3(cx - w * 0.115, low_y + h * 0.70, front_z * 0.91)
	patch.material_override = dark_green
	root.add_child(patch)
	var patch_mark := MeshInstance3D.new()
	var mark_mesh := BoxMesh.new()
	mark_mesh.size = Vector3(w * 0.042, h * 0.009, 0.006)
	patch_mark.mesh = mark_mesh
	patch_mark.position = patch.position + Vector3(0, h * 0.008, 0.01)
	patch_mark.material_override = reflective
	root.add_child(patch_mark)

	# Tulisan identitas kecil di dada kiri dan emblem daun kuning di dada kanan.
	var pjlp_text := Label3D.new()
	pjlp_text.name = "TulisanPJLP"
	pjlp_text.text = "PJLP"
	pjlp_text.font_size = 18
	pjlp_text.pixel_size = 0.0028
	pjlp_text.modulate = Color(0.96, 0.97, 0.90)
	pjlp_text.rotation.y = PI
	pjlp_text.position = patch.position + Vector3(0, -h * 0.003, 0.018)
	root.add_child(pjlp_text)

	var leaf_patch := MeshInstance3D.new()
	var leaf_patch_mesh := BoxMesh.new()
	leaf_patch_mesh.size = Vector3(w * 0.082, h * 0.052, 0.014)
	leaf_patch.mesh = leaf_patch_mesh
	leaf_patch.position = Vector3(cx + w * 0.12, low_y + h * 0.70, front_z * 0.91)
	leaf_patch.material_override = _uniform_material(Color(0.96, 0.72, 0.08))
	root.add_child(leaf_patch)
	for leaf_index in range(3):
		var leaf_mark := MeshInstance3D.new()
		var leaf_mesh := SphereMesh.new()
		leaf_mesh.radius = 0.5
		leaf_mesh.height = 1.0
		leaf_mark.mesh = leaf_mesh
		leaf_mark.scale = Vector3(w * 0.018, h * 0.012, 0.004)
		leaf_mark.position = leaf_patch.position + Vector3((float(leaf_index) - 1.0) * w * 0.018, float(leaf_index % 2) * h * 0.009, 0.012)
		leaf_mark.rotation.z = -0.45 + float(leaf_index) * 0.45
		leaf_mark.material_override = dark_green
		root.add_child(leaf_mark)

	# Identitas instansi pada punggung seragam.
	var back_text := Label3D.new()
	back_text.name = "TulisanDinasPertamanan"
	back_text.text = "DINAS PERTAMANAN DAN HUTAN KOTA\nPROVINSI DKI JAKARTA"
	back_text.font_size = 22
	back_text.pixel_size = 0.0024
	back_text.modulate = Color(0.92, 0.96, 0.90)
	back_text.position = Vector3(cx, low_y + h * 0.70, -front_z * 0.91)
	root.add_child(back_text)

func _uniform_material(color: Color, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = 0.72
	return material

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
	if not is_instance_valid(model_animation_player):
		return
	var moving := Vector2(player.velocity.x, player.velocity.z).length() > 0.35
	var target_animation := idle_animation_name
	if work_animation_time > 0.0 and work_animation_name != "":
		target_animation = work_animation_name
	elif moving and is_running and run_animation_name != "":
		target_animation = run_animation_name
	elif moving:
		target_animation = walk_animation_name
	if target_animation != "" and model_animation_player.current_animation != target_animation:
		model_animation_player.play(target_animation, 0.16)

func _ensure_held_tool() -> void:
	if not is_instance_valid(player):
		return
	if is_instance_valid(held_tool):
		held_tool.queue_free()
	held_tool = Node3D.new()
	held_tool.name = "AlatAktif"
	held_tool.position = Vector3(0.38, 1.02, 0.34)
	player.add_child(held_tool)

	var steel := _tool_material(Color(0.20, 0.23, 0.24), 0.62)
	var dark_steel := _tool_material(Color(0.055, 0.065, 0.07), 0.35)
	var green := _tool_material(Color(0.10, 0.34, 0.15))
	var rubber := _tool_material(Color(0.035, 0.045, 0.04))
	var safety_orange := _tool_material(Color(0.92, 0.34, 0.045))
	var bag_mat := _tool_material(Color(0.10, 0.17, 0.12, 0.92))
	var water_mat := _tool_material(Color(0.10, 0.48, 0.86), 0.15)

	match selected_tool:
		"Kantong sampah":
			_tool_part("Kantong", _tool_sphere(Vector3(0.23, 0.29, 0.14)), Vector3(0.22, -0.18, 0), Vector3.ZERO, bag_mat)
			_tool_part("Bibir kantong", _tool_cylinder(0.115, 0.115, 0.035), Vector3(0.22, -0.015, 0), Vector3.ZERO, rubber)
			for side in [-1.0, 1.0]:
				var handle := _tool_part("Pegangan kantong", _tool_torus(0.052, 0.012), Vector3(0.22 + side * 0.065, 0.035, 0), Vector3(PI / 2.0, 0, 0), green)
				handle.scale = Vector3(0.8, 1.0, 0.8)
		"Gunting pangkas":
			for side in [-1.0, 1.0]:
				_tool_part("Gagang gunting", _tool_torus(0.075, 0.018), Vector3(-0.10, side * 0.10, 0), Vector3(0, 0, side * 0.18), green)
				_tool_part("Bilah gunting", _tool_box(Vector3(0.39, 0.025, 0.018)), Vector3(0.25, side * 0.045, 0), Vector3(0, 0, -side * 0.13), steel)
			_tool_part("Poros gunting", _tool_cylinder(0.035, 0.035, 0.045), Vector3(0.04, 0, 0.015), Vector3(PI / 2.0, 0, 0), safety_orange)
		"Mesin pangkas dahan":
			_tool_part("Bodi mesin pangkas", _tool_sphere(Vector3(0.22, 0.16, 0.13)), Vector3(-0.02, 0, 0), Vector3.ZERO, safety_orange)
			_tool_part("Pegangan depan", _tool_torus(0.105, 0.018), Vector3(-0.12, 0.16, 0), Vector3(PI / 2.0, 0, 0), rubber)
			_tool_part("Gagang belakang", _tool_cylinder(0.025, 0.025, 0.19), Vector3(-0.20, -0.08, 0), Vector3(0, 0, PI / 2.0), green)
			_tool_part("Bilah pangkas", _tool_box(Vector3(0.48, 0.055, 0.045)), Vector3(0.36, 0.015, 0), Vector3(0, 0, 0), dark_steel)
			for x in range(5):
				_tool_part("Gigi bilah", _tool_box(Vector3(0.035, 0.045, 0.055)), Vector3(0.17 + x * 0.085, 0.052, 0), Vector3.ZERO, steel)
		"Mesin potong pohon":
			_tool_part("Bodi gergaji mesin", _tool_sphere(Vector3(0.22, 0.17, 0.14)), Vector3(-0.02, 0, 0), Vector3.ZERO, safety_orange)
			_tool_part("Penutup mesin", _tool_sphere(Vector3(0.13, 0.105, 0.12)), Vector3(-0.04, 0.015, 0.025), Vector3.ZERO, green)
			_tool_part("Pegangan atas", _tool_torus(0.12, 0.018), Vector3(-0.03, 0.19, 0), Vector3(PI / 2.0, 0, 0), rubber)
			_tool_part("Pegangan belakang", _tool_cylinder(0.025, 0.025, 0.20), Vector3(-0.22, -0.12, 0), Vector3(0, 0, PI / 2.0), rubber)
			_tool_part("Pedang gergaji", _tool_box(Vector3(0.57, 0.065, 0.045)), Vector3(0.39, 0.015, 0), Vector3.ZERO, dark_steel)
			for x in range(11):
				_tool_part("Mata rantai", _tool_box(Vector3(0.025, 0.012, 0.055)), Vector3(0.13 + x * 0.052, 0.052, 0), Vector3.ZERO, steel)
		"Mesin babat rumput":
			_tool_part("Mesin gendong", _tool_sphere(Vector3(0.17, 0.22, 0.13)), Vector3(-0.28, -0.08, 0), Vector3.ZERO, safety_orange)
			_tool_part("Tangki bahan bakar", _tool_box(Vector3(0.20, 0.12, 0.15)), Vector3(-0.30, 0.12, 0), Vector3.ZERO, green)
			_tool_part("Batang mesin babat", _tool_cylinder(0.025, 0.025, 0.95), Vector3(0.34, -0.04, 0), Vector3(0, 0, PI / 2.0), steel)
			_tool_part("Gagang kendali", _tool_cylinder(0.022, 0.022, 0.32), Vector3(0.10, 0.14, 0), Vector3(0, 0, PI / 2.0), rubber)
			_tool_part("Pelindung mata potong", _tool_sphere(Vector3(0.13, 0.055, 0.12)), Vector3(0.83, -0.13, 0), Vector3.ZERO, green)
			_tool_part("Kepala pemotong", _tool_cylinder(0.10, 0.10, 0.045), Vector3(0.90, -0.18, 0), Vector3(PI / 2.0, 0, 0), dark_steel)
		"Selang air":
			_tool_part("Gulungan selang", _tool_torus(0.18, 0.035), Vector3(-0.10, -0.05, 0), Vector3(PI / 2.0, 0, 0), green)
			_tool_part("Selang pendek", _tool_cylinder(0.025, 0.025, 0.38), Vector3(0.18, -0.04, 0), Vector3(0, 0, PI / 2.0), green)
			_tool_part("Pegangan nozzle", _tool_cylinder(0.035, 0.035, 0.20), Vector3(0.40, -0.02, 0), Vector3(0, 0, PI / 2.0), rubber)
			_tool_part("Kepala semprot", _tool_cylinder(0.025, 0.065, 0.16), Vector3(0.55, -0.02, 0), Vector3(0, 0, PI / 2.0), steel)
			_tool_part("Pengunci nozzle", _tool_cylinder(0.045, 0.045, 0.035), Vector3(0.39, -0.02, 0), Vector3(0, 0, PI / 2.0), safety_orange)

func _tool_material(color: Color, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = 0.68
	return material

func _tool_part(part_name: String, mesh: Mesh, part_position: Vector3, part_rotation: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.position = part_position
	part.rotation = part_rotation
	part.material_override = material
	held_tool.add_child(part)
	return part

func _tool_box(dimensions: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	return mesh

func _tool_sphere(dimensions: Vector3) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = maxf(dimensions.x, dimensions.z) * 0.5
	mesh.height = dimensions.y
	return mesh

func _tool_cylinder(top_radius: float, bottom_radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	return mesh

func _tool_torus(radius: float, thickness: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thickness
	mesh.outer_radius = radius + thickness
	return mesh

func _play_work_animation() -> void:
	work_animation_time = 0.85
	if is_instance_valid(model_animation_player) and work_animation_name != "":
		model_animation_player.play(work_animation_name, 0.08)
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
	var timer := get_tree().create_timer(0.85)
	timer.timeout.connect(func(): work_animation_time = 0.0)

func _update_hud() -> void:
	status_label.text = "Petugas taman | Poin: " + str(score)
	progress_label.text = "Misi selesai: " + str(completed_tasks) + "/" + str(total_tasks)
	_refresh_tool_buttons()
