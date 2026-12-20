extends Node
# Activador de física de logística (lo crea solo Fisica.asegurar_activador,
# colgado de la raíz del árbol, así sirve en el juego y en la escena de prueba).
#
# 1) Rendimiento: cada 0,4 s revisa los objetos del grupo "fisica_logistica".
#    Los que están lejos de la cámara y quietos se congelan (estáticos, costo
#    casi cero). Cuando te acercás se descongelan dormidos: no gastan nada hasta
#    que algo los toca, pero responden enseguida.
# 2) Empujes: el jugador (y el retráctil) son CharacterBody3D y Godot no los
#    deja empujar cuerpos rígidos. Acá leemos sus choques del cuadro y le damos
#    al objeto un empujón con FUERZA LIMITADA: una caja liviana sale, un palet
#    vacío patina, un palet cargado no se mueve a mano.
#    (El montacargas empuja por Destruccion.gd, no por acá.)

const GRUPO := "fisica_logistica"
const RADIO_ACTIVO := 18.0       # m: más cerca que esto, todo descongelado
const RADIO_CONGELAR := 26.0     # m: más lejos y quieto, se congela
const CADA := 0.4                # s entre revisiones

## Empujadores conocidos: nombre del nodo -> [masa kg, fuerza máx N]
const EMPUJADORES := {
	"jugador": [80.0, 380.0],
	"Retractil": [1800.0, 6000.0],
}

var t := 0.0
var empujadores: Array = []      # [[CharacterBody3D, masa, fuerza]]
var t_buscar := 0.0
var pendientes: Array = []       # [[CharacterBody3D, cuerpo]] excepciones de choque a quitar al separarse
var activos := 0                 # cuerpos despiertos (para medir)
var congelados := 0


func _process(delta: float) -> void:
	t += delta
	if t < CADA:
		return
	t = 0.0
	_revisar_pendientes()
	var foco := _foco()
	activos = 0
	congelados = 0
	for n in get_tree().get_nodes_in_group(GRUPO):
		var rb := n as RigidBody3D
		if rb == null or rb.has_meta("agarrado") or not rb.is_inside_tree():
			continue
		var d := rb.global_position.distance_to(foco)
		if rb.freeze:
			if rb.has_meta("congelado") and d < RADIO_ACTIVO:
				rb.remove_meta("congelado")
				rb.freeze = false
				rb.sleeping = true          # dormido: no cuesta hasta que lo toquen
			else:
				congelados += 1
			continue
		if not rb.sleeping:
			activos += 1
		if d > RADIO_CONGELAR and rb.get("congelar_lejos") != false \
				and (rb.sleeping or rb.linear_velocity.length() < 0.05):
			rb.set_meta("congelado", true)
			rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			rb.freeze = true


func _foco() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam:
		return cam.global_position
	return Vector3.ZERO


func _physics_process(delta: float) -> void:
	t_buscar -= delta
	if t_buscar <= 0.0:
		t_buscar = 2.0
		_buscar_empujadores()
	for e in empujadores:
		if not is_instance_valid(e[0]):
			continue                     # cambio de escena: se borró
		var cb := e[0] as CharacterBody3D
		if not cb.is_inside_tree() or cb.collision_mask == 0:
			continue
		for i in cb.get_slide_collision_count():
			var c := cb.get_slide_collision(i)
			var rb := c.get_collider() as RigidBody3D
			if rb == null or not rb.is_in_group(GRUPO) or rb.has_meta("agarrado"):
				continue
			_empujar(rb, c, float(e[2]), delta)


# Empujón con fuerza limitada en el punto de contacto (si le das en la punta, gira).
func _empujar(rb: RigidBody3D, c: KinematicCollision3D, fuerza: float, delta: float) -> void:
	var n := -c.get_normal()
	n.y = 0.0
	if n.length() < 0.3:
		return                       # lo pisás, no lo empujás
	n = n.normalized()
	# Lo que el personaje quiso avanzar y no pudo (por el objeto)
	var bloqueado := c.get_remainder().dot(n) / maxf(delta, 0.001)
	if bloqueado < 0.05:
		bloqueado = 0.6              # pegado al objeto y caminando contra él
	var objetivo := minf(bloqueado, 4.0)
	var falta := objetivo - rb.linear_velocity.dot(n)
	if falta <= 0.0:
		return
	if rb.freeze:
		Fisica.despertar_columna(rb)
	var j := minf(falta * rb.mass, fuerza * delta)
	var punto := c.get_position()
	# El empujón no puede ir más arriba que el objeto ni más abajo que su base
	var ab := Fisica.aabb_mundo(rb)
	punto.y = clampf(punto.y, ab.position.y + 0.05, ab.end.y - 0.02)
	rb.apply_impulse(n * j, punto - rb.global_position)
	rb.sleeping = false


func _buscar_empujadores() -> void:
	empujadores.clear()
	for raiz in get_tree().root.get_children():
		var j = raiz.get("jugador")
		if j is CharacterBody3D:
			var d: Array = EMPUJADORES["jugador"]
			empujadores.append([j, d[0], d[1]])
		for nombre in EMPUJADORES:
			if nombre == "jugador":
				continue
			var n := raiz.get_node_or_null(nombre)
			if n is CharacterBody3D:
				var d: Array = EMPUJADORES[nombre]
				empujadores.append([n, d[0], d[1]])


func _revisar_pendientes() -> void:
	var quedan := []
	for par in pendientes:
		var cb = par[0]
		var c = par[1]
		if not is_instance_valid(cb) or not is_instance_valid(c):
			continue
		if c.has_meta("agarrado"):
			continue                     # lo volvieron a levantar: la excepción la maneja quien lo lleva
		if Fisica.aabb_mundo(cb).grow(0.05).intersects(Fisica.aabb_mundo(c)):
			quedan.append(par)
		else:
			Fisica.quitar_excepcion(cb, c)
	pendientes = quedan
