extends CharacterBody3D
# Jugador en primera persona: WASD para moverse, mouse para mirar,
# Shift para correr, Espacio para saltar, Esc para soltar/capturar el mouse.

const VEL := 3.5
const VEL_CORRER := 6.0
const SALTO := 4.5
const SENSIBILIDAD := 0.0025

var gravedad: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var camara: Camera3D


func _ready() -> void:
	var col := CollisionShape3D.new()
	var capsula := CapsuleShape3D.new()
	capsula.radius = 0.35
	capsula.height = 1.8
	col.shape = capsula
	col.position.y = 0.9
	add_child(col)

	camara = Camera3D.new()
	camara.position.y = 1.6
	camara.fov = 75.0
	camara.current = true
	add_child(camara)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * SENSIBILIDAD)
		camara.rotate_x(-event.relative.y * SENSIBILIDAD)
		camara.rotation.x = clamp(camara.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))

	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravedad * delta
	elif Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = SALTO

	var dx := 0.0
	var dz := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dz -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dz += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dx -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dx += 1.0

	var direccion := (transform.basis * Vector3(dx, 0.0, dz)).normalized()
	var velocidad := VEL_CORRER if Input.is_physical_key_pressed(KEY_SHIFT) else VEL

	velocity.x = move_toward(velocity.x, direccion.x * velocidad, 40.0 * delta)
	velocity.z = move_toward(velocity.z, direccion.z * velocidad, 40.0 * delta)
	move_and_slide()
