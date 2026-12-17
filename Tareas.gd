extends Node3D
# Tareas del turno: pedidos, paleteras, envolvedora, portones, camiones y
# el indicador de desempeño ("buen empleado").
#
# Cómo se juega:
#   F  agarrar / soltar una paletera (zorra hidráulica)
#   G  con la paletera: enganchar / soltar un palet que tengas adelante
#   Q  interactuar: palets vacíos, tomar cajas del rack, envolvedora,
#      botonera de los portones, hablar con el camionero
#
# PEDIDO (expedición): agarrás una paletera, sacás un palet vacío, recorrés
# las ubicaciones del pedido (R1 = rack de x 9, R2 = rack de x 15, letra del
# módulo) tomando las cajas, vas a la ENVOLVEDORA (armado tipo Tetris + film)
# y lo cargás en el camión del PORTÓN 2.
# DESCARGA: llega un camión al PORTÓN 1. Abrís el portón y bajás los palets
# (con la paletera o con el montacargas) a la zona de RECEPCIÓN.
#
# Vista desde arriba: el frente del depósito es la pared z = 0. Afuera
# (z > 0) está el patio de maniobras donde estacionan los camiones.

const ANCHO_PORTON := 3.0
const ALTO_PORTON := 3.2
const PORTONES := [
	{"x": 0.0, "nombre": "PORTÓN 1", "uso": "RECEPCIÓN"},
	{"x": 12.0, "nombre": "PORTÓN 2", "uso": "EXPEDICIÓN"},
]
const Z_CAMION := 1.2                         # donde queda la cola del camión estacionado
const ZONA_REC := Rect2(1.9, -2.5, 4.7, 2.3)  # x, z (mínimos) y tamaño
const ENVOLVEDORA := Vector3(13.4, 0.0, -3.2)
const VACIOS := Vector3(-2.75, 0.0, -1.0)
const LETRAS_Z := {"A": -3.0, "B": -5.6, "C": -8.2, "D": -10.8, "E": -16.0, "F": -18.6, "G": -21.2}
const RACK_X := {"R1": 8.5, "R2": 14.5}       # cara oeste de cada rack
const LIMITE_PEDIDO := 360.0
const LIMITE_DESCARGA := 300.0

var main: Node3D
var amp: Node
var jugador: CharacterBody3D
var mc: Node3D
var rng := RandomNumberGenerator.new()
var listo := false

var desempeno := 60.0
var portones: Array = []          # un diccionario por portón
var paleteras: Array = []
var paletera: StaticBody3D = null  # la que llevás en la mano
var palet_mano: StaticBody3D = null  # el palet enganchado en esa paletera
var col_extra: CollisionShape3D = null
var minijuego: CanvasLayer = null

var pedido := {}
var descarga := {}
var n_pedido := 472
var n_descarga := 0
var t_prox_pedido := 15.0
var t_prox_descarga := 80.0
var aviso_cooldown := 0.0
var animando_caja := false          # mientras la caja vuela del rack al palet
var marcadores := {}                # loc -> Node3D (flecha + cartel sobre la ubicación)
const RADIO_PICKING := 3.0          # a cuántos metros de la ubicación podés tomar la caja
const PASILLO_DE := {"R1": "pasillo 2", "R2": "pasillo 3"}

# HUD
var hud_barra: ColorRect
var hud_barra_fondo: ColorRect
var hud_nivel: Label
var hud_valor: Label
var hud_tareas: Label
var hud_toast: Label
var hud_prompt: Label
var toast_t := 0.0

# Materiales
var m_naranja: StandardMaterial3D
var m_negro: StandardMaterial3D
var m_metal: StandardMaterial3D
var m_amarillo: StandardMaterial3D
var m_gris: StandardMaterial3D
var m_madera: StandardMaterial3D
var m_madera_osc: StandardMaterial3D
var m_carton_a: StandardMaterial3D
var m_carton_b: StandardMaterial3D
var m_film: StandardMaterial3D
var m_banda: StandardMaterial3D
var m_blanco: StandardMaterial3D
var m_rojo: StandardMaterial3D
var m_verde_luz: StandardMaterial3D
var m_rojo_luz: StandardMaterial3D
var m_cortina: StandardMaterial3D
var m_hormigon: StandardMaterial3D
var m_chapa_camion: StandardMaterial3D
var m_cabina: StandardMaterial3D
var m_vidrio: StandardMaterial3D
var m_goma: StandardMaterial3D
var m_faro: StandardMaterial3D
var m_trasera: StandardMaterial3D
var m_piel: StandardMaterial3D
var m_jean: StandardMaterial3D
var m_camisa: StandardMaterial3D
var m_gorra: StandardMaterial3D
var m_humo: StandardMaterial3D


func _ready() -> void:
	rng.randomize()
	main = get_parent()
	_materiales()
	_crear_hud()
	# Esperamos a que main.gd, la ampliación y el montacargas estén armados
	await get_tree().process_frame
	await get_tree().process_frame
	amp = main.get_node_or_null("Ampliacion")
	mc = main.get_node_or_null("Montacargas")
	jugador = main.get("jugador")
	_abrir_huecos()
	_mover_utileria()
	_patio()
	for i in PORTONES.size():
		_crear_porton(i)
	_crear_envolvedora()
	_crear_vacios()
	_crear_recepcion()
	_carteles_ubicaciones()
	paleteras.append(_crear_paletera(Vector3(-2.0, 0.0, -3.1), 0.0, "1"))
	paleteras.append(_crear_paletera(Vector3(10.05, 0.0, -4.4), 0.0, "2"))
	listo = true
	_toast("Turno noche: atento a los pedidos y a los camiones", Color(0.95, 0.94, 0.84))


# ======================================================================
#  Bucle principal
# ======================================================================

func _process(delta: float) -> void:
	if not listo or jugador == null:
		return
	if paletera and _manejando():
		_dejar_paletera_al_subir()
	elif paletera:
		paletera.set_meta("ultimo", paletera.global_transform)
	_animar_portones(delta)
	_animar_choferes(delta)
	if minijuego == null:
		_programar(delta)
		_revisar_pedido(delta)
		_revisar_descarga(delta)
	_revisar_camiones_salida()
	_actualizar_hud(delta)
	_actualizar_marcadores(delta)
	_animar_rampas(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not listo or minijuego != null:
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var manejando := _manejando()
	match event.keycode:
		KEY_F:
			if manejando:
				return   # la F baja las horquillas del montacargas
			if paletera:
				_soltar_paletera()
			else:
				var p := _paletera_cercana()
				if p:
					_agarrar_paletera(p)
		KEY_G:
			if manejando or paletera == null:
				return
			if palet_mano:
				_soltar_palet()
			else:
				var pal := _palet_adelante()
				if pal:
					_enganchar_palet(pal)
				else:
					_toast("No hay ningún palet entre las uñas", Color(0.9, 0.6, 0.3))
		KEY_Q:
			var acc := _accion_q()
			if not acc.is_empty():
				(acc["fn"] as Callable).call()


func _manejando() -> bool:
	return mc != null and bool(mc.get("conduciendo"))


# ======================================================================
#  Programación de tareas
# ======================================================================

func _programar(delta: float) -> void:
	if pedido.is_empty():
		t_prox_pedido -= delta
		if t_prox_pedido <= 0.0 and portones[1]["camion"] == null:
			_nuevo_pedido()
	else:
		pedido["tiempo"] += delta
	if descarga.is_empty():
		t_prox_descarga -= delta
		if t_prox_descarga <= 0.0 and portones[0]["camion"] == null:
			_nueva_descarga()
	else:
		descarga["tiempo"] += delta

	# Portón abierto sin camión: entra frío y es inseguro
	for p in portones:
		if p["abierto"] and p["camion"] == null:
			p["t_abierto"] += delta
			if p["t_abierto"] > 45.0:
				p["t_abierto"] = 0.0
				_sumar(-2.0, "%s abierto sin camión" % p["nombre"])
		else:
			p["t_abierto"] = 0.0
	aviso_cooldown = maxf(0.0, aviso_cooldown - delta)


func _nuevo_pedido() -> void:
	n_pedido += 1
	var items: Array = []
	var usados := {}
	var total := 0
	var objetivo := rng.randi_range(3, 6)
	while total < objetivo:
		var rack := "R1" if rng.randf() < 0.5 else "R2"
		var letras := ["A", "B", "C", "D", "E", "F", "G"] if rack == "R1" else ["B", "C", "D", "E", "F", "G"]
		var letra: String = letras[rng.randi_range(0, letras.size() - 1)]
		var loc := "%s-%s" % [rack, letra]
		if usados.has(loc):
			continue
		usados[loc] = true
		var cant := mini(rng.randi_range(1, 2), objetivo - total)
		items.append({"loc": loc, "rack": rack, "letra": letra, "cant": cant, "hechos": 0})
		total += cant
	pedido = {
		"id": n_pedido, "items": items, "total": total, "cajas": [], "palet": null,
		"estado": "preparar", "tiempo": 0.0, "errores": 0, "armado": -1.0, "film": -1.0,
		"atrasado": false,
	}
	_llamar_camion(1)
	_toast("Nuevo PEDIDO %04d: %d cajas, sale por PORTÓN 2" % [n_pedido, total], Color(0.94, 0.72, 0.29))
	_dialogo("pedido_nuevo", null)


func _nueva_descarga() -> void:
	n_descarga += 1
	descarga = {"id": n_descarga, "palets": [], "tiempo": 0.0, "estado": "esperando", "atrasado": false}
	_llamar_camion(0)
	_toast("Llega un camión al PORTÓN 1: descargar a RECEPCIÓN", Color(0.94, 0.72, 0.29))
	_dialogo("camion_llega", null)


# ----- Pedido -----

func _revisar_pedido(_delta: float) -> void:
	if pedido.is_empty():
		return
	if not pedido["atrasado"] and pedido["tiempo"] > LIMITE_PEDIDO:
		pedido["atrasado"] = true
		_sumar(-3.0, "PEDIDO %04d atrasado" % pedido["id"])
	var pal = pedido["palet"]
	if pal == null or not is_instance_valid(pal) or not _apoyado(pal):
		return
	var cam = portones[1]["camion"]
	if cam == null or cam.get_meta("estado") != "estacionado":
		return
	if not _dentro_camion(cam, pal.global_position):
		return
	if pedido["estado"] != "cargar":
		if aviso_cooldown <= 0.0:
			aviso_cooldown = 4.0
			var falta := "faltan cajas" if pedido["estado"] == "preparar" else "falta acondicionarlo en la envolvedora"
			_toast("El chofer no lo acepta: %s" % falta, Color(0.9, 0.4, 0.3))
		return
	# ¡Entregado!
	var d := 4.0 + 5.0 * float(pedido["armado"]) + 5.0 * float(pedido["film"])
	d -= 2.0 * int(pedido["errores"])
	if not pedido["atrasado"]:
		d += 3.0
	pal.reparent(cam)
	pal.collision_layer = 0
	cam.set_meta("salir", true)
	_sumar(d, "PEDIDO %04d entregado" % pedido["id"])
	pedido = {}
	t_prox_pedido = 25.0


func _dentro_camion(cam: Node3D, pos: Vector3) -> bool:
	var l := cam.to_local(pos)
	return absf(l.x) < 1.35 and l.z > 0.05 and l.z < 6.3


# ----- Descarga -----

func _revisar_descarga(_delta: float) -> void:
	if descarga.is_empty() or descarga["estado"] != "bajando":
		return
	if not descarga["atrasado"] and descarga["tiempo"] > LIMITE_DESCARGA:
		descarga["atrasado"] = true
		_sumar(-3.0, "Descarga atrasada, el chofer se queja")
	var en_zona := _palets_en_recepcion()
	descarga["en_zona"] = en_zona
	if en_zona >= descarga["palets"].size():
		var d := 8.0 + (0.0 if descarga["atrasado"] else 3.0)
		_sumar(d, "Descarga %d terminada" % descarga["id"])
		var cam = portones[0]["camion"]
		if cam:
			cam.set_meta("salir", true)
		var lista: Array = descarga["palets"]
		descarga = {}
		t_prox_descarga = 150.0
		# Al rato "los ubica otro turno" y desaparecen de recepción
		get_tree().create_timer(30.0).timeout.connect(func():
			for p in lista:
				if is_instance_valid(p) and _apoyado(p):
					p.queue_free()
		)


func _palets_en_recepcion() -> int:
	var n := 0
	for p in descarga["palets"]:
		if is_instance_valid(p) and _apoyado(p):
			var g: Vector3 = p.global_position
			if ZONA_REC.has_point(Vector2(g.x, g.z)):
				n += 1
	return n


# Un palet está "apoyado" si nadie lo lleva (ni la paletera ni el montacargas)
func _apoyado(p: Node) -> bool:
	var padre := p.get_parent()
	return padre == main or padre == amp


# ======================================================================
#  Desempeño
# ======================================================================

func _sumar(d: float, motivo: String) -> void:
	desempeno = clampf(desempeno + d, 0.0, 100.0)
	var signo := "+" if d >= 0.0 else ""
	var color := Color(0.45, 0.9, 0.45) if d >= 0.0 else Color(0.95, 0.4, 0.35)
	_toast("%s%d  %s" % [signo, roundi(d), motivo], color)


func _nivel() -> String:
	if desempeno >= 85.0:
		return "EMPLEADO DEL MES"
	if desempeno >= 60.0:
		return "BUEN EMPLEADO"
	if desempeno >= 30.0:
		return "CUMPLE"
	return "EN OBSERVACIÓN"


# ======================================================================
#  Acciones con Q
# ======================================================================

func _accion_q() -> Dictionary:
	var pos := jugador.global_position
	# Palets vacíos
	if paletera and palet_mano == null and _dist_xz(pos, VACIOS) < 2.3:
		return {"texto": "[Q] cargar un palet vacío en la paletera", "fn": _tomar_vacio}

	# Botonera de los portones (también desde el montacargas)
	for p in portones:
		if pos.distance_to(p["control"]) < (2.8 if _manejando() else 1.8):
			var txt := "[Q] cerrar %s" % p["nombre"] if p["abierto"] else "[Q] abrir %s" % p["nombre"]
			return {"texto": txt, "fn": _alternar_porton.bind(p)}
	if _manejando():
		return {}

	# Picking en los racks
	if not pedido.is_empty() and pedido["estado"] == "preparar":
		var loc := _ubicacion_cercana(pos)
		if loc != "":
			if paletera == null or palet_mano == null or palet_mano != pedido["palet"]:
				if paletera and palet_mano == null:
					return {"texto": "Primero cargá un palet vacío en la paletera", "fn": func(): pass}
				if paletera == null:
					return {"texto": "Necesitás una paletera con un palet [F]", "fn": func(): pass}
			elif animando_caja:
				return {"texto": "Cargando caja...", "fn": func(): pass}
			elif _falta_en_pedido(loc):
				return {"texto": "[Q] tomar caja de %s" % loc, "fn": _tomar_caja.bind(loc)}
			else:
				return {"texto": "%s no está en el pedido (o ya está completa)" % loc, "fn": func(): pass}

	# Envolvedora
	if _dist_xz(pos, ENVOLVEDORA) < 2.4 and palet_mano != null:
		if not pedido.is_empty() and palet_mano == pedido["palet"]:
			if pedido["estado"] == "acondicionar":
				return {"texto": "[Q] acondicionar el palet (armado + film)", "fn": _iniciar_minijuego}
			if pedido["estado"] == "preparar":
				return {"texto": "Faltan cajas del pedido", "fn": func(): pass}

	# Camionero
	for p in portones:
		var cam = p["camion"]
		if cam and cam.get_meta("estado") == "estacionado":
			var ch: Node3D = cam.get_meta("chofer")
			if ch.visible and pos.distance_to(ch.global_position) < 2.2:
				return {"texto": "[Q] hablar con el camionero", "fn": _hablar_chofer.bind(ch)}

	# Operario (NPC)
	var npc := main.get_node_or_null("Untitled") as Node3D
	if npc and _dist_xz(pos, npc.global_position) < 1.9:
		return {"texto": "[Q] hablar con el operario", "fn": _dialogo.bind("operario", npc)}
	return {}


# Diálogos: los textos se editan en dialogos/dialogos.json
func _dialogo(id: String, quien: Node) -> void:
	var dlg = main.get_node_or_null("Dialogos")
	if dlg and dlg.existe(id):
		dlg.iniciar(id, quien)


func _dist_xz(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _pos_ubicacion(rack: String, letra: String) -> Vector3:
	return Vector3(float(RACK_X[rack]), 0.0, float(LETRAS_Z[letra]))


# La ubicación más cercana (en el mismo pasillo). Si alguna del pedido que
# todavía falta está en el radio, gana esa.
func _ubicacion_cercana(pos: Vector3) -> String:
	var mejor := ""
	var mejor_d := 99.0
	var mejor_ped := ""
	var mejor_ped_d := 99.0
	for rack in RACK_X:
		var cara: float = RACK_X[rack]
		if pos.x > cara - 4.6 and pos.x < cara - 0.05:
			for letra in LETRAS_Z:
				if rack == "R2" and letra == "A":
					continue
				var loc := "%s-%s" % [rack, letra]
				var d := _dist_xz(pos, _pos_ubicacion(rack, letra))
				if d > RADIO_PICKING:
					continue
				if d < mejor_d:
					mejor_d = d
					mejor = loc
				if _falta_en_pedido(loc) and d < mejor_ped_d:
					mejor_ped_d = d
					mejor_ped = loc
	return mejor_ped if mejor_ped != "" else mejor


func _falta_en_pedido(loc: String) -> bool:
	if pedido.is_empty():
		return false
	for it in pedido["items"]:
		if it["loc"] == loc and it["hechos"] < it["cant"]:
			return true
	return false


# Animación (tosca a propósito): la caja sale del estante, viene a tus manos
# y la apoyás en el palet. Mientras tanto no te movés.
func _animar_caja(rack: String, letra: String, palet: StaticBody3D, i: int) -> void:
	var base := _pos_ubicacion(rack, letra)
	var nivel: float = [0.33, 1.33][rng.randi_range(0, 1)]
	var desde := Vector3(base.x + 0.35, nivel + 0.18, base.z + rng.randf_range(-0.6, 0.6))
	var caja := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.46, 0.29, 0.56)
	caja.mesh = bm
	caja.material_override = m_carton_a if i % 3 != 0 else m_carton_b
	main.add_child(caja)
	caja.global_position = desde
	jugador.set_physics_process(false)
	jugador.velocity = Vector3.ZERO
	# Te das vuelta hacia el rack
	var hacia := desde - jugador.global_position
	var yaw_rack := atan2(-hacia.x, -hacia.z)
	var t := create_tween()
	t.tween_property(jugador, "rotation:y", jugador.rotation.y + wrapf(yaw_rack - jugador.rotation.y, -PI, PI), 0.25)
	await t.finished
	# Del estante a las manos
	var adelante := -jugador.global_transform.basis.z
	var manos := jugador.global_position + adelante * 0.45 + Vector3(0, 1.05, 0)
	t = create_tween()
	t.tween_property(caja, "global_position", manos, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(caja, "rotation:y", jugador.rotation.y, 0.45)
	t.tween_interval(0.15)
	await t.finished
	# De las manos al lugar que le toca en el palet
	var capa := i / 4
	var k := i % 4
	var sx := -0.3 if k % 2 == 0 else 0.3
	var sz := -0.24 if k < 2 else 0.24
	if palet == null or not is_instance_valid(palet):
		caja.queue_free()
		jugador.set_physics_process(true)
		return
	var destino := palet.to_global(Vector3(sx, 0.3 + 0.3 * capa, sz))
	var medio := (caja.global_position + destino) / 2.0 + Vector3(0, 0.35, 0)
	t = create_tween()
	t.tween_property(caja, "global_position", medio, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(caja, "rotation:y", palet.global_rotation.y + PI / 2.0, 0.5)
	t.tween_property(caja, "global_position", destino, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await t.finished
	caja.queue_free()
	jugador.set_physics_process(true)


# Flecha y cartel sobre cada ubicación que falta del pedido + carteles fijos
func _actualizar_marcadores(delta: float) -> void:
	var faltan := {}
	if not pedido.is_empty() and pedido["estado"] == "preparar":
		for it in pedido["items"]:
			if it["hechos"] < it["cant"]:
				faltan[it["loc"]] = it
	for loc in marcadores.keys():
		if not faltan.has(loc):
			(marcadores[loc] as Node3D).queue_free()
			marcadores.erase(loc)
	for loc in faltan:
		var it: Dictionary = faltan[loc]
		if not marcadores.has(loc):
			marcadores[loc] = _crear_marcador(it["rack"], it["letra"])
		var m: Node3D = marcadores[loc]
		var falta: int = it["cant"] - it["hechos"]
		(m.get_meta("texto") as Label3D).text = "%s\n%d caja%s" % [loc, falta, "" if falta == 1 else "s"]
		var flecha: Node3D = m.get_meta("flecha")
		flecha.position.y = 2.75 + sin(Time.get_ticks_msec() / 250.0) * 0.08
		flecha.rotation.y += delta * 2.0


func _crear_marcador(rack: String, letra: String) -> Node3D:
	var base := _pos_ubicacion(rack, letra)
	var m := Node3D.new()
	add_child(m)
	m.global_position = Vector3(base.x - 0.9, 0.0, base.z)
	var verde := _emisivo(Color(0.25, 1.0, 0.45), 2.2)
	verde.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	verde.albedo_color.a = 0.55
	# Zona pintada en el piso, frente al módulo
	_caja(m, Vector3(0.2, 0.015, 0), Vector3(1.5, 0.01, 2.3), verde)
	# Flecha que gira y flota
	var flecha := Node3D.new()
	m.add_child(flecha)
	var cono := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.22
	cm.bottom_radius = 0.0
	cm.height = 0.4
	cono.mesh = cm
	cono.material_override = _emisivo(Color(0.25, 1.0, 0.45), 3.0)
	flecha.add_child(cono)
	m.set_meta("flecha", flecha)
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 64
	l.pixel_size = 0.006
	l.outline_size = 12
	l.modulate = Color(0.6, 1.0, 0.7)
	l.no_depth_test = true
	l.position = Vector3(0, 3.35, 0)
	m.add_child(l)
	m.set_meta("texto", l)
	return m


func _carteles_ubicaciones() -> void:
	for rack in RACK_X:
		for letra in LETRAS_Z:
			if rack == "R2" and letra == "A":
				continue
			var p := _pos_ubicacion(rack, letra)
			# Chapa amarilla con la ubicación, a la altura de los ojos, en cada módulo
			var raiz := Node3D.new()
			raiz.position = Vector3(p.x - 0.06, 1.95, p.z)
			raiz.rotation_degrees.y = -90.0
			add_child(raiz)
			_caja(raiz, Vector3.ZERO, Vector3(0.75, 0.26, 0.02), m_amarillo)
			var l := Label3D.new()
			l.text = "%s-%s" % [rack, letra]
			l.font_size = 64
			l.pixel_size = 0.004
			l.modulate = Color(0.05, 0.05, 0.05)
			l.position = Vector3(0, 0, 0.015)
			raiz.add_child(l)


func _tomar_vacio() -> void:
	var p := _crear_palet(Vector3.ZERO, 0.0, -1, 0)
	if not pedido.is_empty() and pedido["palet"] == null:
		pedido["palet"] = p
		p.set_meta("pedido", pedido["id"])
	_enganchar_palet(p)


func _tomar_caja(loc: String) -> void:
	if animando_caja:
		return
	for it in pedido["items"]:
		if it["loc"] == loc and it["hechos"] < it["cant"]:
			animando_caja = true
			await _animar_caja(it["rack"], it["letra"], palet_mano, pedido["cajas"].size())
			animando_caja = false
			if pedido.is_empty() or palet_mano == null:
				return
			it["hechos"] += 1
			pedido["cajas"].append(it["letra"])
			_agregar_caja_visual(palet_mano, pedido["cajas"].size() - 1)
			_toast("Caja de %s cargada (%d/%d)" % [loc, pedido["cajas"].size(), pedido["total"]], Color(0.95, 0.94, 0.84))
			if pedido["cajas"].size() >= pedido["total"]:
				pedido["estado"] = "acondicionar"
				_toast("Pedido completo: llevalo a la ENVOLVEDORA", Color(0.94, 0.72, 0.29))
			_ajustar_colision()
			return
	pedido["errores"] += 1
	_sumar(-2.0, "Error de picking: %s no está en el pedido" % loc)


func _hablar_chofer(ch: Node = null) -> void:
	var dlg = main.get_node_or_null("Dialogos")
	if dlg and dlg.existe("camionero"):
		dlg.iniciar("camionero", ch)
		return
	var frases := [
		"«¿Tenés fuego? Ah no, ya tengo.»",
		"«Dale que me quiero ir a Rivera antes de que amanezca.»",
		"«Este depósito de noche me da cosa, ¿viste?»",
		"«El otro operario no me saluda nunca.»",
		"«Cuidado con la paletera, que la última vez me rayaron el camión.»",
		"«Firmame el remito cuando termines.»",
	]
	_toast(frases[rng.randi_range(0, frases.size() - 1)], Color(0.8, 0.85, 0.95))


# ======================================================================
#  Minijuego de acondicionamiento
# ======================================================================

func _iniciar_minijuego() -> void:
	minijuego = CanvasLayer.new()
	minijuego.set_script(load("res://Minijuego.gd"))
	add_child(minijuego)
	jugador.process_mode = Node.PROCESS_MODE_DISABLED
	hud_prompt.visible = false
	minijuego.connect("terminado", _fin_minijuego)
	minijuego.call("iniciar", pedido["cajas"].duplicate())


func _fin_minijuego(armado: float, film: float) -> void:
	minijuego = null
	jugador.process_mode = Node.PROCESS_MODE_INHERIT
	if pedido.is_empty():
		return
	pedido["armado"] = armado
	pedido["film"] = film
	pedido["estado"] = "cargar"
	var pal: StaticBody3D = pedido["palet"]
	if is_instance_valid(pal):
		# Si la estiba quedó mal, las cajas quedan torcidas
		if armado < 0.55:
			for c in pal.get_children():
				if c.has_meta("caja"):
					c.rotation_degrees.y = rng.randf_range(-12.0, 12.0)
					c.position.x += rng.randf_range(-0.05, 0.05)
		_envolver(pal, film)
	_toast("Palet listo: cargalo en el camión del PORTÓN 2", Color(0.94, 0.72, 0.29))


# ======================================================================
#  Paleteras
# ======================================================================

func _crear_paletera(pos: Vector3, giro: float, nombre: String) -> StaticBody3D:
	var p := StaticBody3D.new()
	p.position = pos
	p.rotation_degrees.y = giro
	p.name = "Paletera" + nombre
	main.add_child(p)
	# Uñas (horquillas) hacia -Z
	for sx in [-0.21, 0.21]:
		_caja(p, Vector3(sx, 0.06, -0.62), Vector3(0.17, 0.07, 1.15), m_naranja)
		_caja(p, Vector3(sx, 0.035, -1.12), Vector3(0.09, 0.07, 0.09), m_goma)   # ruedita de la punta
	# Cuerpo, bomba hidráulica y ruedas de dirección
	_caja(p, Vector3(0, 0.17, 0.08), Vector3(0.62, 0.22, 0.26), m_naranja)
	_caja(p, Vector3(0, 0.36, 0.12), Vector3(0.14, 0.32, 0.14), m_metal)
	_caja(p, Vector3(0, 0.08, 0.2), Vector3(0.22, 0.16, 0.16), m_goma)
	# Timón
	var timon := _caja(p, Vector3(0, 0.86, 0.36), Vector3(0.05, 1.0, 0.05), m_negro)
	timon.rotation_degrees.x = -22.0
	_caja(p, Vector3(0, 1.33, 0.56), Vector3(0.36, 0.05, 0.06), m_negro)
	_caja(p, Vector3(0, 1.33, 0.56), Vector3(0.12, 0.07, 0.08), m_rojo)
	var l := Label3D.new()
	l.text = "P-" + nombre
	l.font_size = 40
	l.pixel_size = 0.004
	l.position = Vector3(0.0, 0.2, 0.215)
	l.modulate = Color(0.1, 0.08, 0.05)
	p.add_child(l)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.66, 0.35, 1.55)
	cs.shape = bs
	cs.position = Vector3(0, 0.18, -0.48)
	p.add_child(cs)
	return p


func _paletera_cercana() -> StaticBody3D:
	var mejor: StaticBody3D = null
	var mejor_d := 1.8
	for p in paleteras:
		# Se agarra del timón
		var timon: Vector3 = p.to_global(Vector3(0, 0, 0.5))
		var d := _dist_xz(jugador.global_position, timon)
		if d < mejor_d:
			mejor_d = d
			mejor = p
	return mejor


func _agarrar_paletera(p: StaticBody3D) -> void:
	paletera = p
	p.collision_layer = 0
	p.reparent(jugador)
	p.position = Vector3(0, 0, -0.75)
	p.rotation = Vector3.ZERO
	# Si ya tenía un palet arriba, lo seguimos llevando
	palet_mano = null
	for c in p.get_children():
		if c is StaticBody3D and c.is_in_group("palets"):
			palet_mano = c
			c.collision_layer = 0
	col_extra = CollisionShape3D.new()
	col_extra.shape = BoxShape3D.new()
	jugador.add_child(col_extra)
	_ajustar_colision()


func _soltar_paletera() -> void:
	var p := paletera
	paletera = null
	p.reparent(main)
	p.global_position.y = jugador.global_position.y - 0.05
	_apoyar(p, [p.get_rid()])
	p.collision_layer = 1
	if palet_mano:
		palet_mano.collision_layer = 1
	palet_mano = null
	if col_extra:
		col_extra.queue_free()
		col_extra = null


# Si te subís al montacargas con la paletera, la dejás donde estaba
func _dejar_paletera_al_subir() -> void:
	var tr: Transform3D = paletera.get_meta("ultimo", paletera.global_transform)
	var p := paletera
	paletera = null
	p.reparent(main)
	p.global_transform = tr
	p.collision_layer = 1
	if palet_mano:
		palet_mano.collision_layer = 1
	palet_mano = null
	if col_extra:
		col_extra.queue_free()
		col_extra = null


# La colisión de la paletera (y su carga) se suma al jugador, así no
# atraviesa paredes ni racks. Arranca a 0,3 m del piso para subir rampas.
func _ajustar_colision() -> void:
	if col_extra == null:
		return
	var bs := col_extra.shape as BoxShape3D
	if palet_mano:
		var alto := maxf(0.5, _alto_palet(palet_mano) - 0.2)
		bs.size = Vector3(1.22, alto, 1.75)
		col_extra.position = Vector3(0, 0.3 + alto / 2.0, -1.12)
	else:
		bs.size = Vector3(0.66, 0.9, 1.55)
		col_extra.position = Vector3(0, 0.75, -1.2)


func _palet_adelante() -> StaticBody3D:
	var mejor: StaticBody3D = null
	var mejor_d := 99.0
	for p in get_tree().get_nodes_in_group("palets"):
		if not (p is StaticBody3D) or not _apoyado(p):
			continue
		var l: Vector3 = paletera.to_local(p.global_position)
		if absf(l.x) < 0.45 and l.z < -0.15 and l.z > -1.1 and absf(l.y) < 0.4:
			# Las uñas entran por el lado de 1 m del palet
			var ang := fposmod(p.global_rotation.y - paletera.global_rotation.y, PI)
			if ang > 0.5 and ang < PI - 0.5:
				continue
			var d := absf(l.x) + absf(l.z + 0.6)
			if d < mejor_d:
				mejor_d = d
				mejor = p
	return mejor


func _enganchar_palet(p: StaticBody3D) -> void:
	var giro := 0.0
	if p.is_inside_tree():
		var ang := fposmod(p.global_rotation.y - paletera.global_rotation.y, TAU)
		giro = PI if ang > PI / 2.0 and ang < 3.0 * PI / 2.0 else 0.0
		p.reparent(paletera)
	else:
		paletera.add_child(p)
	p.position = Vector3(0, 0.05, -0.62)
	p.rotation = Vector3(0, giro, 0)
	p.collision_layer = 0
	palet_mano = p
	_ajustar_colision()


func _soltar_palet() -> void:
	var p := palet_mano
	palet_mano = null
	p.reparent(main)
	_apoyar(p, [p.get_rid(), jugador.get_rid()])
	p.collision_layer = 1
	_ajustar_colision()


# Baja un cuerpo hasta lo que tenga abajo (piso, camión, otro palet)
func _apoyar(n: Node3D, excluir: Array) -> void:
	var desde := n.global_position + Vector3(0, 0.3, 0)
	var q := PhysicsRayQueryParameters3D.create(desde, desde + Vector3(0, -6.0, 0))
	var ex: Array[RID] = []
	for r in excluir:
		ex.append(r)
	if paletera:
		ex.append(paletera.get_rid())
	q.exclude = ex
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		n.global_position.y = hit.position.y


# ======================================================================
#  Palets
# ======================================================================

# tipo: -1 = vacío, 0 = cajas, 1 = cajón con collar, 2 = film
func _crear_palet(pos: Vector3, giro: float, tipo: int, capas: int) -> StaticBody3D:
	var p := StaticBody3D.new()
	p.position = pos
	p.rotation_degrees.y = giro
	p.add_to_group("palets")
	_caja(p, Vector3(0, 0.13, 0), Vector3(1.2, 0.04, 1.0), m_madera)
	for sx in [-0.5, 0.0, 0.5]:
		_caja(p, Vector3(sx, 0.055, 0), Vector3(0.1, 0.11, 1.0), m_madera_osc)
	var h := 0.3 * capas
	match tipo:
		1:
			_caja(p, Vector3(0, 0.15 + h / 2.0, 0), Vector3(1.18, h, 0.98), m_madera)
			for i in capas:
				_caja(p, Vector3(0, 0.3 + 0.3 * i, 0), Vector3(1.21, 0.03, 1.01), m_madera_osc)
		2:
			_caja(p, Vector3(0, 0.15 + h / 2.0, 0), Vector3(1.1, h - 0.02, 0.9), m_carton_a)
			_caja(p, Vector3(0, 0.15 + h / 2.0, 0), Vector3(1.18, h, 0.98), m_film)
			_caja(p, Vector3(0, 0.15 + h * 0.5, 0), Vector3(1.19, 0.05, 0.99), m_banda)
		0:
			var yy := 0.15
			for _i in capas:
				for sx in [-0.3, 0.3]:
					for sz in [-0.24, 0.24]:
						_caja(p, Vector3(sx, yy + 0.15, sz), Vector3(0.56, 0.29, 0.46), m_carton_a if rng.randf() < 0.5 else m_carton_b)
				yy += 0.3
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	cs.name = "Col"
	bs.size = Vector3(1.2, 0.15 + h, 1.0)
	cs.shape = bs
	cs.position.y = (0.15 + h) / 2.0
	p.add_child(cs)
	p.set_meta("alto", 0.15 + h)
	return p


func _alto_palet(p: Node) -> float:
	return float(p.get_meta("alto", 1.0))


# Las cajas del pedido se apilan de a 4 por capa
func _agregar_caja_visual(p: StaticBody3D, i: int) -> void:
	var capa := i / 4
	var k := i % 4
	var sx := -0.3 if k % 2 == 0 else 0.3
	var sz := -0.24 if k < 2 else 0.24
	var c := _caja(p, Vector3(sx, 0.15 + 0.15 + 0.3 * capa, sz), Vector3(0.56, 0.29, 0.46), m_carton_a if i % 3 != 0 else m_carton_b)
	c.set_meta("caja", true)
	var alto := 0.15 + 0.3 * (capa + 1)
	p.set_meta("alto", alto)
	var cs: CollisionShape3D = p.get_node("Col")
	(cs.shape as BoxShape3D).size = Vector3(1.2, alto, 1.0)
	cs.position.y = alto / 2.0


func _envolver(p: StaticBody3D, calidad: float) -> void:
	var alto := _alto_palet(p) - 0.15
	var mf := m_film.duplicate() as StandardMaterial3D
	mf.albedo_color.a = 0.22 + 0.25 * calidad
	_caja(p, Vector3(0, 0.15 + alto / 2.0, 0), Vector3(1.2, alto + 0.02, 1.02), mf)
	if calidad > 0.4:
		_caja(p, Vector3(0, 0.15 + alto * 0.5, 0), Vector3(1.21, 0.04, 1.03), m_banda)
	var l := Label3D.new()
	l.text = "PED %04d\nEXPEDICIÓN" % int(p.get_meta("pedido", 0))
	l.font_size = 30
	l.pixel_size = 0.003
	l.modulate = Color(0.1, 0.07, 0.04)
	l.position = Vector3(0, 0.45, 0.53)
	p.add_child(l)


# ======================================================================
#  Edificio: huecos de los portones, patio, envolvedora, recepción
# ======================================================================

func _abrir_huecos() -> void:
	var paredes: Array = []
	var decoracion: Array = []
	for padre in [main, amp]:
		if padre == null:
			continue
		for c in padre.get_children():
			if c is CSGBox3D and absf(c.position.z - 0.1) < 0.06 and c.size.z <= 0.3 and c.size.y >= 3.5:
				paredes.append(c)
			elif c is MeshInstance3D and c.mesh is BoxMesh and c.position.z > -0.08 and c.position.z < 0.0:
				decoracion.append(c)
	for c in paredes:
		var xa: float = c.position.x - c.size.x / 2.0
		var xb: float = c.position.x + c.size.x / 2.0
		var arriba: float = c.position.y + c.size.y / 2.0
		var cortes: Array = []
		for p in PORTONES:
			if p["x"] - ANCHO_PORTON / 2.0 > xa and p["x"] + ANCHO_PORTON / 2.0 < xb:
				cortes.append(p["x"])
		if cortes.is_empty():
			continue
		cortes.sort()
		var x := xa
		var padre: Node = c.get_parent()
		for cx in cortes:
			var a: float = cx - ANCHO_PORTON / 2.0
			var b: float = cx + ANCHO_PORTON / 2.0
			_csg(padre, Vector3((x + a) / 2.0, c.position.y, c.position.z), Vector3(a - x, c.size.y, c.size.z), c.material)
			_csg(padre, Vector3(cx, (ALTO_PORTON + arriba) / 2.0, c.position.z), Vector3(ANCHO_PORTON, arriba - ALTO_PORTON, c.size.z), c.material)
			x = b
		_csg(padre, Vector3((x + xb) / 2.0, c.position.y, c.position.z), Vector3(xb - x, c.size.y, c.size.z), c.material)
		c.queue_free()
	# Zócalos y costillas pegados a la pared que tapan el hueco
	for m in decoracion:
		var tam: Vector3 = (m.mesh as BoxMesh).size
		var xa: float = m.position.x - tam.x / 2.0
		var xb: float = m.position.x + tam.x / 2.0
		if m.position.y - tam.y / 2.0 > ALTO_PORTON:
			continue
		for p in PORTONES:
			var a: float = p["x"] - ANCHO_PORTON / 2.0
			var b: float = p["x"] + ANCHO_PORTON / 2.0
			if xb <= a or xa >= b:
				continue
			var padre: Node = m.get_parent()
			if xa < a:
				_caja(padre, Vector3((xa + a) / 2.0, m.position.y, m.position.z), Vector3(a - xa, tam.y, tam.z), m.material_override)
			if xb > b:
				_caja(padre, Vector3((b + xb) / 2.0, m.position.y, m.position.z), Vector3(xb - b, tam.y, tam.z), m.material_override)
			m.queue_free()
			break


# El road-case y el cajón rojo de la ampliación quedaban en el carril del
# portón 2: los corremos un poco.
func _mover_utileria() -> void:
	if amp == null:
		return
	for c in amp.get_children():
		if c is MeshInstance3D and absf(c.position.z + 1.2) < 0.05:
			if c.position.x > 9.3 and c.position.x < 10.6:
				c.position.x -= 0.55
			elif absf(c.position.x - 14.0) < 0.05:
				c.position.x += 0.95


func _patio() -> void:
	# Losa del patio de maniobras
	_csg(self, Vector3(6.65, -0.1, 13.1), Vector3(20.7, 0.2, 25.8), m_hormigon)
	# Guías amarillas para estacionar
	for p in PORTONES:
		for sx in [-1.75, 1.75]:
			_caja(self, Vector3(p["x"] + sx, 0.006, 7.5), Vector3(0.12, 0.012, 13.0), m_amarillo)
	# Juntas
	var z := 4.0
	while z < 26.0:
		_caja(self, Vector3(6.65, 0.003, z), Vector3(20.7, 0.006, 0.04), m_gris)
		z += 4.0
	# Cerco (pared invisible + postes)
	_pared_invisible(Vector3(17.0, 1.5, 13.1), Vector3(0.2, 3.0, 25.8))
	_pared_invisible(Vector3(6.65, 1.5, 26.0), Vector3(20.7, 3.0, 0.2))
	_pared_invisible(Vector3(-3.7, 1.5, 18.0), Vector3(0.2, 3.0, 16.0))
	for i in 10:
		_caja(self, Vector3(17.0, 1.0, 1.0 + 2.8 * i), Vector3(0.06, 2.0, 0.06), m_metal)
		_caja(self, Vector3(-3.7 + 2.3 * i, 1.0, 26.0), Vector3(0.06, 2.0, 0.06), m_metal)
	_caja(self, Vector3(17.0, 1.9, 13.1), Vector3(0.03, 0.03, 25.8), m_metal)
	_caja(self, Vector3(6.65, 1.9, 26.0), Vector3(20.7, 0.03, 0.03), m_metal)
	# Columna de luz del patio
	_caja(self, Vector3(6.0, 2.75, 14.0), Vector3(0.12, 5.5, 0.12), m_metal)
	var luz := OmniLight3D.new()
	luz.position = Vector3(6.0, 5.3, 14.0)
	luz.omni_range = 15.0
	luz.light_energy = 0.9
	luz.light_color = Color(1.0, 0.82, 0.55)
	add_child(luz)


func _pared_invisible(pos: Vector3, tam: Vector3) -> void:
	var b := StaticBody3D.new()
	b.position = pos
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = tam
	cs.shape = bs
	b.add_child(cs)
	add_child(b)


func _crear_porton(i: int) -> void:
	var datos: Dictionary = PORTONES[i]
	var x: float = datos["x"]
	var p := {"nombre": datos["nombre"], "x": x, "abierto": false, "apertura": 0.0, "camion": null, "t_abierto": 0.0}

	# Cortina metálica enrollable: el nodo está arriba y se achica hacia arriba
	var cortina := Node3D.new()
	cortina.position = Vector3(x, ALTO_PORTON, 0.1)
	add_child(cortina)
	_caja(cortina, Vector3(0, -ALTO_PORTON / 2.0, 0), Vector3(ANCHO_PORTON, ALTO_PORTON, 0.06), m_cortina)
	var y := -0.2
	while y > -ALTO_PORTON:
		_caja(cortina, Vector3(0, y, 0), Vector3(ANCHO_PORTON, 0.03, 0.08), m_metal)
		y -= 0.25
	_caja(cortina, Vector3(0, -ALTO_PORTON + 0.05, 0), Vector3(ANCHO_PORTON, 0.1, 0.1), m_negro)
	p["cortina"] = cortina
	var cuerpo := StaticBody3D.new()
	cuerpo.position = Vector3(x, ALTO_PORTON / 2.0, 0.1)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(ANCHO_PORTON, ALTO_PORTON, 0.12)
	cs.shape = bs
	cuerpo.add_child(cs)
	add_child(cuerpo)
	p["col"] = cs

	# Tambor del enrollado, guías laterales y protectores
	var tambor := MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 0.22
	cil.bottom_radius = 0.22
	cil.height = ANCHO_PORTON + 0.2
	tambor.mesh = cil
	tambor.material_override = m_metal
	tambor.rotation_degrees.z = 90.0
	tambor.position = Vector3(x, ALTO_PORTON + 0.3, -0.2)
	add_child(tambor)
	for sx in [-1.0, 1.0]:
		_caja(self, Vector3(x + sx * (ANCHO_PORTON / 2.0 + 0.04), ALTO_PORTON / 2.0, -0.04), Vector3(0.08, ALTO_PORTON, 0.12), m_metal)
		_solido(self, Vector3(x + sx * (ANCHO_PORTON / 2.0 + 0.25), 0.5, -0.35), Vector3(0.18, 1.0, 0.18), m_amarillo)
		for j in 3:
			_caja(self, Vector3(x + sx * (ANCHO_PORTON / 2.0 + 0.25), 0.2 + 0.3 * j, -0.35), Vector3(0.19, 0.1, 0.19), m_negro)
		# Topes de goma afuera
		_solido(self, Vector3(x + sx * 1.25, 0.45, 0.28), Vector3(0.3, 0.4, 0.16), m_goma)
	# Franjas en el umbral (adentro)
	for j in 12:
		_caja(self, Vector3(x - ANCHO_PORTON / 2.0 + 0.125 + 0.25 * j, 0.008, -0.35), Vector3(0.25, 0.012, 0.5), m_amarillo if j % 2 == 0 else m_negro)

	# Rampa niveladora: se despliega sola cuando el portón está abierto y hay
	# un camión estacionado; si no, queda levantada (vertical) contra el muelle.
	var bisagra := Node3D.new()
	bisagra.position = Vector3(x, 0.0, 0.18)
	add_child(bisagra)
	var rampa := AnimatableBody3D.new()
	rampa.sync_to_physics = false
	rampa.position = Vector3(0, 0.0, 0.52)
	var rcs := CollisionShape3D.new()
	var rbs := BoxShape3D.new()
	rbs.size = Vector3(2.6, 0.06, 1.04)
	rcs.shape = rbs
	rampa.add_child(rcs)
	_caja(rampa, Vector3.ZERO, Vector3(2.6, 0.06, 1.04), m_metal)
	# Chapa antideslizante y borde amarillo
	for j in 5:
		_caja(rampa, Vector3(0, 0.035, -0.4 + 0.2 * j), Vector3(2.5, 0.01, 0.04), m_gris)
	_caja(rampa, Vector3(0, 0.0, 0.5), Vector3(2.6, 0.07, 0.06), m_amarillo)
	bisagra.add_child(rampa)
	bisagra.rotation.x = deg_to_rad(-88.0)
	p["bisagra"] = bisagra
	p["rampa_col"] = rcs
	p["rampa_t"] = 0.0

	# Botonera con luz verde/roja (adentro, a la derecha)
	p["control"] = Vector3(x + ANCHO_PORTON / 2.0 + 0.45, 1.0, -0.25)
	_caja(self, Vector3(x + ANCHO_PORTON / 2.0 + 0.45, 1.3, -0.08), Vector3(0.32, 0.46, 0.14), m_amarillo)
	_caja(self, Vector3(x + ANCHO_PORTON / 2.0 + 0.4, 1.35, -0.16), Vector3(0.07, 0.07, 0.03), m_verde_luz)
	_caja(self, Vector3(x + ANCHO_PORTON / 2.0 + 0.5, 1.35, -0.16), Vector3(0.07, 0.07, 0.03), m_rojo_luz)
	var luz := _caja(self, Vector3(x + ANCHO_PORTON / 2.0 + 0.45, 1.6, -0.12), Vector3(0.1, 0.1, 0.1), m_rojo_luz)
	p["luz"] = luz

	# Carteles adentro y afuera
	_rotulo("%s · %s" % [datos["nombre"], datos["uso"]], Vector3(x, ALTO_PORTON + 0.55, -0.02), 180.0, 44, Color(0.95, 0.85, 0.3))
	_rotulo("%s · %s" % [datos["nombre"], datos["uso"]], Vector3(x, ALTO_PORTON + 0.55, 0.22), 0.0, 44, Color(0.95, 0.85, 0.3))

	# Reflector sobre el portón, del lado de afuera
	var spot := SpotLight3D.new()
	spot.position = Vector3(x, 3.9, 0.5)
	spot.rotation_degrees.x = -70.0
	spot.spot_range = 12.0
	spot.spot_angle = 45.0
	spot.light_energy = 2.0
	spot.light_color = Color(1.0, 0.9, 0.7)
	add_child(spot)
	_caja(self, Vector3(x, 3.95, 0.35), Vector3(0.4, 0.15, 0.3), m_negro)
	portones.append(p)


func _alternar_porton(p: Dictionary) -> void:
	p["abierto"] = not p["abierto"]
	(p["luz"] as MeshInstance3D).material_override = m_verde_luz if p["abierto"] else m_rojo_luz


const ANG_RAMPA_ARRIBA := -88.0
var ANG_RAMPA_ABAJO := -rad_to_deg(atan2(0.2, 1.0))


func _animar_rampas(delta: float) -> void:
	for p in portones:
		if not p.has("bisagra"):
			continue
		var cam = p["camion"]
		var bajar: bool = p["apertura"] > 0.85 and cam != null and cam.get_meta("estado") == "estacionado"
		p["rampa_t"] = move_toward(p["rampa_t"], 1.0 if bajar else 0.0, delta / 1.4)
		var k: float = p["rampa_t"]
		k = k * k * (3.0 - 2.0 * k)
		(p["bisagra"] as Node3D).rotation.x = deg_to_rad(lerpf(ANG_RAMPA_ARRIBA, ANG_RAMPA_ABAJO, k))


func _animar_portones(delta: float) -> void:
	for p in portones:
		var meta := 1.0 if p["abierto"] else 0.0
		p["apertura"] = move_toward(p["apertura"], meta, delta / 3.5)
		(p["cortina"] as Node3D).scale.y = lerpf(1.0, 0.04, p["apertura"])
		(p["col"] as CollisionShape3D).disabled = p["apertura"] > 0.6


func _crear_envolvedora() -> void:
	var c := ENVOLVEDORA
	var plato := MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 0.85
	cil.bottom_radius = 0.85
	cil.height = 0.08
	plato.mesh = cil
	plato.material_override = m_metal
	plato.position = c + Vector3(0, 0.04, 0)
	add_child(plato)
	_solido(self, c + Vector3(0.98, 1.3, 0), Vector3(0.24, 2.6, 0.3), m_naranja)
	_caja(self, c + Vector3(0.82, 0.9, 0), Vector3(0.22, 0.4, 0.36), m_negro)
	var rollo := MeshInstance3D.new()
	var rc := CylinderMesh.new()
	rc.top_radius = 0.07
	rc.bottom_radius = 0.07
	rc.height = 0.5
	rollo.mesh = rc
	rollo.material_override = m_film
	rollo.position = c + Vector3(0.68, 0.9, 0)
	add_child(rollo)
	_solido(self, c + Vector3(0.98, 1.1, 0.5), Vector3(0.3, 0.4, 0.2), m_gris)
	_caja(self, c + Vector3(0.98, 1.2, 0.61), Vector3(0.16, 0.1, 0.02), m_verde_luz)
	# Recuadro amarillo en el piso
	for s in [-1.0, 1.0]:
		_caja(self, c + Vector3(s * 1.0, 0.006, 0), Vector3(0.08, 0.012, 2.0), m_amarillo)
		_caja(self, c + Vector3(0, 0.006, s * 1.0), Vector3(2.0, 0.012, 0.08), m_amarillo)
	_rotulo("ENVOLVEDORA", c + Vector3(0.84, 2.75, 0), -90.0, 40, Color(0.95, 0.94, 0.84))


func _crear_vacios() -> void:
	var pila := StaticBody3D.new()
	pila.position = VACIOS
	pila.rotation_degrees.y = 90.0
	add_child(pila)
	for i in 8:
		_caja(pila, Vector3(0, 0.075 + 0.15 * i, 0), Vector3(1.2, 0.14, 1.0), m_madera if i % 2 == 0 else m_madera_osc)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.2, 1.2, 1.0)
	cs.shape = bs
	cs.position.y = 0.6
	pila.add_child(cs)
	_rotulo("PALETS VACÍOS", VACIOS + Vector3(0.52, 1.45, 0), 90.0, 36, Color(0.95, 0.94, 0.84))


func _crear_recepcion() -> void:
	var r := ZONA_REC
	var y := 0.007
	_caja(self, Vector3(r.position.x + r.size.x / 2.0, y, r.position.y), Vector3(r.size.x, 0.012, 0.1), m_amarillo)
	_caja(self, Vector3(r.position.x + r.size.x / 2.0, y, r.end.y), Vector3(r.size.x, 0.012, 0.1), m_amarillo)
	_caja(self, Vector3(r.position.x, y, r.position.y + r.size.y / 2.0), Vector3(0.1, 0.012, r.size.y), m_amarillo)
	_caja(self, Vector3(r.end.x, y, r.position.y + r.size.y / 2.0), Vector3(0.1, 0.012, r.size.y), m_amarillo)
	var l := Label3D.new()
	l.text = "RECEPCIÓN"
	l.font_size = 96
	l.pixel_size = 0.006
	l.modulate = Color(0.95, 0.85, 0.3, 0.8)
	l.rotation_degrees.x = -90.0
	l.position = Vector3(r.position.x + r.size.x / 2.0, 0.015, r.position.y + r.size.y / 2.0)
	add_child(l)


# ======================================================================
#  Camiones y camioneros
# ======================================================================

func _llamar_camion(i: int) -> void:
	var p: Dictionary = portones[i]
	var cam := _crear_camion()
	cam.position = Vector3(p["x"], 0.0, 34.0)
	add_child(cam)
	cam.set_meta("estado", "llegando")
	cam.set_meta("salir", false)
	cam.set_meta("porton", i)
	p["camion"] = cam
	var t := create_tween()
	t.tween_property(cam, "position:z", Z_CAMION, 9.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_callback(_camion_llego.bind(cam))


func _camion_llego(cam: Node3D) -> void:
	cam.set_meta("estado", "estacionado")
	_puertas_camion(cam, true)
	var ch: Node3D = cam.get_meta("chofer")
	ch.visible = true
	if int(cam.get_meta("porton")) == 0 and not descarga.is_empty():
		# Carga para bajar: 4 palets en dos filas
		var tipos := [0, 1, 2, 0]
		var k := 0
		for fila in [1.2, 2.4]:
			for sx in [-0.65, 0.65]:
				var pal := _crear_palet(Vector3.ZERO, 0.0, tipos[k], rng.randi_range(2, 4))
				main.add_child(pal)
				pal.global_position = cam.to_global(Vector3(sx, 0.2, fila))
				pal.set_meta("descarga", descarga["id"])
				descarga["palets"].append(pal)
				k += 1
		descarga["estado"] = "bajando"
		descarga["tiempo"] = 0.0
		descarga["en_zona"] = 0
		_toast("El camión del PORTÓN 1 está listo para descargar", Color(0.94, 0.72, 0.29))
	else:
		_toast("El camión de expedición espera en el PORTÓN 2", Color(0.94, 0.72, 0.29))


func _revisar_camiones_salida() -> void:
	for p in portones:
		var cam = p["camion"]
		if cam == null or cam.get_meta("estado") != "estacionado" or not cam.get_meta("salir"):
			continue
		# No arranca mientras haya alguien adentro o en la rampa
		var libre := true
		for n in [jugador, mc]:
			if n == null:
				continue
			var l: Vector3 = cam.to_local(n.global_position)
			if absf(l.x) < 1.7 and l.z > -1.3 and l.z < 6.8:
				libre = false
		if not libre:
			continue
		cam.set_meta("estado", "saliendo")
		(cam.get_meta("chofer") as Node3D).visible = false
		_puertas_camion(cam, false)
		var t := create_tween()
		t.tween_interval(1.5)
		t.tween_property(cam, "position:z", 36.0, 8.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		t.tween_callback(cam.queue_free)
		p["camion"] = null


func _puertas_camion(cam: Node3D, abrir: bool) -> void:
	var t := create_tween().set_parallel(true)
	t.tween_property(cam.get_meta("hoja_i"), "rotation_degrees:y", -95.0 if abrir else 0.0, 1.2)
	t.tween_property(cam.get_meta("hoja_d"), "rotation_degrees:y", 95.0 if abrir else 0.0, 1.2)


# Semirremolque de piso bajo (la caja queda a 0,2 m) con la cola en z = 0
# del nodo y la trompa hacia +Z (entra de culata).
func _crear_camion() -> Node3D:
	var cam := Node3D.new()
	var cuerpo := StaticBody3D.new()
	cam.add_child(cuerpo)
	var piezas := [
		[Vector3(0, 0.1, 3.2), Vector3(2.8, 0.2, 6.4)],      # piso de la caja
		[Vector3(-1.42, 1.55, 3.2), Vector3(0.08, 2.7, 6.4)],
		[Vector3(1.42, 1.55, 3.2), Vector3(0.08, 2.7, 6.4)],
		[Vector3(0, 1.55, 6.42), Vector3(2.9, 2.7, 0.08)],
		[Vector3(0, 2.94, 3.2), Vector3(2.92, 0.08, 6.5)],
		[Vector3(0, 1.7, 7.8), Vector3(2.5, 2.4, 2.2)],     # cabina
	]
	for pz in piezas:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = pz[1]
		cs.shape = bs
		cs.position = pz[0]
		cuerpo.add_child(cs)
	# Caja
	_caja(cam, Vector3(0, 0.1, 3.2), Vector3(2.8, 0.2, 6.4), m_madera_osc)
	_caja(cam, Vector3(-1.42, 1.55, 3.2), Vector3(0.08, 2.7, 6.4), m_chapa_camion)
	_caja(cam, Vector3(1.42, 1.55, 3.2), Vector3(0.08, 2.7, 6.4), m_chapa_camion)
	_caja(cam, Vector3(0, 1.55, 6.42), Vector3(2.9, 2.7, 0.08), m_chapa_camion)
	_caja(cam, Vector3(0, 2.94, 3.2), Vector3(2.92, 0.08, 6.5), m_chapa_camion)
	for sx in [-1.47, 1.47]:
		_caja(cam, Vector3(sx, 0.25, 3.2), Vector3(0.04, 0.12, 6.4), m_rojo)
	_rotulo("TRANSPORTES DEL ESTE", Vector3(-1.48, 1.9, 3.4), -90.0, 72, Color(0.15, 0.25, 0.55), cam)
	_rotulo("TRANSPORTES DEL ESTE", Vector3(1.48, 1.9, 3.4), 90.0, 72, Color(0.15, 0.25, 0.55), cam)
	_rotulo("Pando · Rivera · Melo", Vector3(1.48, 1.45, 3.4), 90.0, 40, Color(0.15, 0.25, 0.55), cam)
	# Hojas traseras (bisagras a los costados)
	for lado in [-1, 1]:
		var bis := Node3D.new()
		bis.position = Vector3(lado * 1.45, 1.55, -0.02)
		cam.add_child(bis)
		_caja(bis, Vector3(-lado * 0.72, 0, 0), Vector3(1.44, 2.7, 0.05), m_chapa_camion)
		_caja(bis, Vector3(-lado * 0.35, 0, -0.04), Vector3(0.04, 2.5, 0.04), m_metal)
		cam.set_meta("hoja_i" if lado < 0 else "hoja_d", bis)
	# Paragolpes y luces traseras
	_caja(cam, Vector3(0, 0.12, -0.05), Vector3(2.4, 0.1, 0.1), m_negro)
	for sx in [-1.2, 1.2]:
		_caja(cam, Vector3(sx, 0.3, -0.06), Vector3(0.25, 0.12, 0.04), m_trasera)
	# Ruedas
	for z in [4.6, 5.6, 8.4]:
		for sx in [-1.5, 1.5]:
			var r := MeshInstance3D.new()
			var cil := CylinderMesh.new()
			cil.top_radius = 0.45
			cil.bottom_radius = 0.45
			cil.height = 0.32
			r.mesh = cil
			r.material_override = m_goma
			r.rotation_degrees.z = 90.0
			r.position = Vector3(sx, 0.45, z)
			cam.add_child(r)
	# Cabina
	_caja(cam, Vector3(0, 1.7, 7.8), Vector3(2.5, 2.4, 2.2), m_cabina)
	_caja(cam, Vector3(0, 0.55, 7.8), Vector3(2.4, 0.5, 2.3), m_negro)
	_caja(cam, Vector3(0, 2.05, 8.91), Vector3(2.2, 0.9, 0.03), m_vidrio)
	for sx in [-1.26, 1.26]:
		_caja(cam, Vector3(sx, 2.1, 8.1), Vector3(0.03, 0.7, 0.9), m_vidrio)
		_caja(cam, Vector3(sx * 1.08, 2.0, 8.85), Vector3(0.08, 0.4, 0.08), m_negro)   # espejos
	for sx in [-0.9, 0.9]:
		_caja(cam, Vector3(sx, 0.85, 8.92), Vector3(0.35, 0.18, 0.04), m_faro)
	_caja(cam, Vector3(0, 0.45, 8.95), Vector3(2.5, 0.3, 0.12), m_metal)
	# Luz interior de la caja (si no, adentro no se ve nada)
	var luz := OmniLight3D.new()
	luz.position = Vector3(0, 2.6, 3.0)
	luz.omni_range = 5.5
	luz.light_energy = 0.7
	luz.light_color = Color(1.0, 0.85, 0.6)
	cam.add_child(luz)
	# Camionero (se baja cuando estaciona)
	var ch := _crear_chofer()
	ch.position = Vector3(2.05, 0.0, 7.3)
	ch.rotation_degrees.y = 200.0
	ch.visible = false
	cam.add_child(ch)
	cam.set_meta("chofer", ch)
	return cam


func _crear_chofer() -> Node3D:
	var r := Node3D.new()
	# Piernas y botines
	for sx in [-0.11, 0.11]:
		_caja(r, Vector3(sx, 0.47, 0), Vector3(0.17, 0.86, 0.2), m_jean)
		_caja(r, Vector3(sx, 0.05, 0.04), Vector3(0.18, 0.1, 0.3), m_negro)
	# Torso con panza
	_caja(r, Vector3(0, 1.22, 0), Vector3(0.5, 0.62, 0.28), m_camisa)
	_caja(r, Vector3(0, 1.04, 0.07), Vector3(0.46, 0.32, 0.24), m_camisa)
	_caja(r, Vector3(0, 0.9, 0.02), Vector3(0.47, 0.06, 0.27), m_negro)   # cinto
	# Brazo izquierdo colgando, mano en el bolsillo
	var hi := Node3D.new()
	hi.position = Vector3(-0.31, 1.48, 0)
	hi.rotation_degrees.z = -8.0
	r.add_child(hi)
	_caja(hi, Vector3(0, -0.28, 0), Vector3(0.13, 0.58, 0.15), m_camisa)
	_caja(hi, Vector3(0, -0.62, 0), Vector3(0.1, 0.12, 0.1), m_piel)
	# Brazo derecho con el cigarro (hombro + codo)
	var hd := Node3D.new()
	hd.position = Vector3(0.31, 1.48, 0)
	r.add_child(hd)
	_caja(hd, Vector3(0, -0.15, 0), Vector3(0.13, 0.3, 0.15), m_camisa)
	var codo := Node3D.new()
	codo.position = Vector3(0, -0.3, 0)
	hd.add_child(codo)
	_caja(codo, Vector3(0, -0.14, 0), Vector3(0.12, 0.28, 0.13), m_piel)
	_caja(codo, Vector3(0, -0.32, 0), Vector3(0.1, 0.1, 0.1), m_piel)
	_caja(codo, Vector3(0, -0.34, 0.08), Vector3(0.016, 0.016, 0.09), m_blanco)
	var brasa_mat := StandardMaterial3D.new()
	brasa_mat.albedo_color = Color(1.0, 0.35, 0.1)
	brasa_mat.emission_enabled = true
	brasa_mat.emission = Color(1.0, 0.35, 0.05)
	brasa_mat.emission_energy_multiplier = 2.0
	var brasa := _caja(codo, Vector3(0, -0.34, 0.13), Vector3(0.02, 0.02, 0.02), brasa_mat)
	var humo := _humo(false)
	humo.position = Vector3(0, -0.34, 0.14)
	codo.add_child(humo)
	# Cabeza: cara, bigote, gorra con visera
	var cab := Node3D.new()
	cab.position = Vector3(0, 1.56, 0)
	r.add_child(cab)
	_caja(cab, Vector3(0, 0.06, 0), Vector3(0.1, 0.1, 0.1), m_piel)
	_caja(cab, Vector3(0, 0.2, 0), Vector3(0.23, 0.27, 0.25), m_piel)
	_caja(cab, Vector3(0, 0.14, 0.13), Vector3(0.13, 0.03, 0.02), m_negro)
	for sx in [-0.055, 0.055]:
		_caja(cab, Vector3(sx, 0.23, 0.126), Vector3(0.03, 0.02, 0.01), m_negro)
	_caja(cab, Vector3(0, 0.35, 0), Vector3(0.25, 0.08, 0.27), m_gorra)
	_caja(cab, Vector3(0, 0.32, 0.18), Vector3(0.22, 0.02, 0.13), m_gorra)
	var bocanada := _humo(true)
	bocanada.position = Vector3(0, 0.14, 0.16)
	cab.add_child(bocanada)
	r.set_meta("hombro", hd)
	r.set_meta("codo", codo)
	r.set_meta("cabeza", cab)
	r.set_meta("brasa", brasa_mat)
	r.set_meta("bocanada", bocanada)
	r.set_meta("t", rng.randf_range(0.0, 6.0))
	r.set_meta("echo", false)
	return r


# Humo: un hilito continuo de la brasa, o una bocanada al largar el humo
func _humo(bocanada: bool) -> CPUParticles3D:
	var h := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.08, 0.08)
	q.material = m_humo
	h.mesh = q
	h.gravity = Vector3(0, 0.22, 0)
	h.color = Color(0.75, 0.75, 0.75, 0.45)
	var rampa := Gradient.new()
	rampa.set_color(0, Color(0.8, 0.8, 0.8, 0.5))
	rampa.set_color(1, Color(0.6, 0.6, 0.6, 0.0))
	h.color_ramp = rampa
	var curva := Curve.new()
	curva.add_point(Vector2(0, 0.4))
	curva.add_point(Vector2(1, 2.5))
	h.scale_amount_curve = curva
	if bocanada:
		h.amount = 14
		h.lifetime = 1.8
		h.one_shot = true
		h.explosiveness = 0.7
		h.emitting = false
		h.direction = Vector3(0, 0.3, 1)
		h.spread = 25.0
		h.initial_velocity_min = 0.35
		h.initial_velocity_max = 0.7
		h.damping_min = 0.3
		h.damping_max = 0.5
	else:
		h.amount = 10
		h.lifetime = 2.0
		h.direction = Vector3(0, 1, 0)
		h.spread = 12.0
		h.initial_velocity_min = 0.08
		h.initial_velocity_max = 0.18
	return h


func _animar_choferes(delta: float) -> void:
	for p in portones:
		var cam = p["camion"]
		if cam == null:
			continue
		var ch: Node3D = cam.get_meta("chofer")
		if not ch.visible:
			continue
		var t: float = ch.get_meta("t") + delta
		var ciclo := fmod(t, 7.0)
		ch.set_meta("t", t)
		# 0-1: sube el cigarro / 1-2.4: pita / 2.4-3.2: baja / 3.3: larga el humo
		var subir := 0.0
		if ciclo < 1.0:
			subir = ciclo
		elif ciclo < 2.4:
			subir = 1.0
		elif ciclo < 3.2:
			subir = 1.0 - (ciclo - 2.4) / 0.8
		subir = smoothstep(0.0, 1.0, subir)
		var hombro: Node3D = ch.get_meta("hombro")
		var codo: Node3D = ch.get_meta("codo")
		hombro.rotation = Vector3(-0.35 * subir - 0.1, 0.0, -0.5 * subir)
		codo.rotation = Vector3(-2.35 * subir - 0.25, 0.0, 0.0)
		var brasa: StandardMaterial3D = ch.get_meta("brasa")
		brasa.emission_energy_multiplier = 2.0 + (4.0 if ciclo > 1.0 and ciclo < 2.4 else 0.0)
		var echo: bool = ch.get_meta("echo")
		if ciclo > 3.3 and not echo:
			(ch.get_meta("bocanada") as CPUParticles3D).restart()
			ch.set_meta("echo", true)
		elif ciclo < 3.3 and echo:
			ch.set_meta("echo", false)
		# Te mira si te acercás
		var cab: Node3D = ch.get_meta("cabeza")
		var d := ch.global_position.distance_to(jugador.global_position)
		var objetivo := 0.0
		if d < 7.0:
			var l := ch.to_local(jugador.global_position)
			objetivo = clampf(atan2(l.x, l.z), -1.1, 1.1)
		cab.rotation.y = lerp_angle(cab.rotation.y, objetivo, minf(1.0, delta * 3.0))


# ======================================================================
#  HUD
# ======================================================================

func _crear_hud() -> void:
	var capa := CanvasLayer.new()
	capa.layer = 3
	add_child(capa)
	var panel := ColorRect.new()
	panel.color = Color(0.0, 0.0, 0.0, 0.5)
	panel.position = Vector2(20, 20)
	panel.size = Vector2(380, 220)
	capa.add_child(panel)
	var titulo := _label("DESEMPEÑO", 16, Color(0.75, 0.75, 0.7))
	titulo.position = Vector2(34, 28)
	capa.add_child(titulo)
	hud_valor = _label("60", 16, Color(0.95, 0.94, 0.84))
	hud_valor.position = Vector2(330, 28)
	capa.add_child(hud_valor)
	hud_barra_fondo = ColorRect.new()
	hud_barra_fondo.color = Color(0.2, 0.2, 0.2, 0.9)
	hud_barra_fondo.position = Vector2(34, 54)
	hud_barra_fondo.size = Vector2(340, 12)
	capa.add_child(hud_barra_fondo)
	hud_barra = ColorRect.new()
	hud_barra.position = Vector2(34, 54)
	hud_barra.size = Vector2(204, 12)
	capa.add_child(hud_barra)
	hud_nivel = _label("BUEN EMPLEADO", 18, Color(0.45, 0.9, 0.45))
	hud_nivel.position = Vector2(34, 70)
	capa.add_child(hud_nivel)
	hud_tareas = _label("", 15, Color(0.95, 0.94, 0.84))
	hud_tareas.position = Vector2(34, 100)
	capa.add_child(hud_tareas)
	panel.set_meta("tareas", true)
	hud_tareas.set_meta("panel", panel)

	hud_toast = _label("", 22, Color.WHITE)
	hud_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hud_toast.offset_left = -450
	hud_toast.offset_right = 450
	hud_toast.offset_top = 90
	hud_toast.offset_bottom = 130
	hud_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_toast.add_theme_constant_override("outline_size", 6)
	hud_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	capa.add_child(hud_toast)

	hud_prompt = _label("", 22, Color(0.94, 0.72, 0.29))
	hud_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hud_prompt.offset_left = -400
	hud_prompt.offset_right = 400
	hud_prompt.offset_top = -255
	hud_prompt.offset_bottom = -215
	hud_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_prompt.add_theme_constant_override("outline_size", 5)
	hud_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	capa.add_child(hud_prompt)

	var ayuda := _label("F paletera | G enganchar palet | Q interactuar", 14, Color(0.95, 0.94, 0.84))
	ayuda.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ayuda.offset_left = -640
	ayuda.offset_right = -20
	ayuda.offset_top = -64
	ayuda.offset_bottom = -42
	ayuda.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	capa.add_child(ayuda)


func _label(texto: String, tam: int, color: Color) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	return l


func _toast(texto: String, color: Color) -> void:
	if hud_toast == null:
		return
	hud_toast.text = texto
	hud_toast.add_theme_color_override("font_color", color)
	hud_toast.modulate.a = 1.0
	toast_t = 4.0


func _reloj(seg: float, limite: float) -> String:
	var resto := limite - seg
	if resto < 0.0:
		return "ATRASADO"
	return "%d:%02d" % [int(resto) / 60, int(resto) % 60]


func _actualizar_hud(delta: float) -> void:
	# Barra
	var v := desempeno / 100.0
	hud_barra.size.x = 340.0 * v
	var col := Color(0.9, 0.3, 0.25).lerp(Color(0.95, 0.8, 0.25), clampf(v * 2.0, 0.0, 1.0))
	if v > 0.5:
		col = Color(0.95, 0.8, 0.25).lerp(Color(0.35, 0.85, 0.4), (v - 0.5) * 2.0)
	hud_barra.color = col
	hud_valor.text = str(roundi(desempeno))
	hud_nivel.text = _nivel()
	hud_nivel.add_theme_color_override("font_color", col)

	# Lista de tareas
	var lineas: Array[String] = []
	if pedido.is_empty():
		lineas.append("Sin pedidos por ahora")
	else:
		lineas.append("PEDIDO %04d   %s" % [pedido["id"], _reloj(pedido["tiempo"], LIMITE_PEDIDO)])
		var tiene: bool = pedido["palet"] != null
		lineas.append(" [%s] paletera + palet vacío" % ("x" if tiene else " "))
		for it in pedido["items"]:
			var ok: bool = it["hechos"] >= it["cant"]
			lineas.append(" [%s] %s  (%s)   %d/%d" % ["x" if ok else " ", it["loc"], PASILLO_DE[it["rack"]], it["hechos"], it["cant"]])
		lineas.append(" [%s] acondicionar (envolvedora)" % ("x" if pedido["estado"] == "cargar" else " "))
		lineas.append(" [ ] cargar en PORTÓN 2")
	if not descarga.is_empty():
		lineas.append("")
		if descarga["estado"] == "esperando":
			lineas.append("DESCARGA: camión llegando al PORTÓN 1")
		else:
			lineas.append("DESCARGA PORTÓN 1   %s" % _reloj(descarga["tiempo"], LIMITE_DESCARGA))
			lineas.append(" palets en RECEPCIÓN  %d/%d" % [descarga.get("en_zona", 0), descarga["palets"].size()])
	hud_tareas.text = "\n".join(lineas)
	var panel: ColorRect = hud_tareas.get_meta("panel")
	panel.size.y = 100.0 + 21.0 * lineas.size()

	# Mensajes
	if toast_t > 0.0:
		toast_t -= delta
		hud_toast.modulate.a = clampf(toast_t, 0.0, 1.0)

	# Qué podés hacer acá
	if minijuego == null:
		var acc := _accion_q()
		var txt: String = acc.get("texto", "")
		if txt == "" and not _manejando():
			if paletera == null and _paletera_cercana():
				txt = "[F] agarrar paletera"
			elif paletera and palet_mano == null and _palet_adelante():
				txt = "[G] enganchar palet"
			elif paletera and palet_mano:
				txt = "[G] soltar palet   [F] soltar paletera"
		hud_prompt.text = txt
		hud_prompt.visible = txt != ""


# ======================================================================
#  Materiales y helpers
# ======================================================================

func _mat(color: Color, rugosidad := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rugosidad
	return m


func _emisivo(color: Color, energia: float) -> StandardMaterial3D:
	var m := _mat(color, 0.5)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energia
	return m


func _materiales() -> void:
	m_naranja = _mat(Color(0.92, 0.45, 0.08), 0.6)
	m_negro = _mat(Color(0.07, 0.07, 0.08), 0.7)
	m_metal = _mat(Color(0.55, 0.57, 0.6), 0.45)
	m_metal.metallic = 0.6
	m_amarillo = _mat(Color(0.95, 0.78, 0.1), 0.6)
	m_gris = _mat(Color(0.35, 0.35, 0.34), 0.95)
	m_madera = _mat(Color(0.72, 0.58, 0.38), 0.95)
	m_madera_osc = _mat(Color(0.5, 0.38, 0.24), 0.95)
	m_carton_a = _mat(Color(0.66, 0.5, 0.32), 0.95)
	m_carton_b = _mat(Color(0.58, 0.43, 0.27), 0.95)
	m_film = _mat(Color(0.85, 0.9, 0.95, 0.35), 0.15)
	m_film.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_banda = _mat(Color(0.2, 0.35, 0.75), 0.6)
	m_blanco = _mat(Color(0.92, 0.92, 0.9), 0.6)
	m_rojo = _mat(Color(0.75, 0.1, 0.08), 0.6)
	m_verde_luz = _emisivo(Color(0.2, 1.0, 0.3), 2.5)
	m_rojo_luz = _emisivo(Color(1.0, 0.15, 0.1), 2.5)
	m_cortina = _mat(Color(0.62, 0.64, 0.66), 0.5)
	m_cortina.metallic = 0.4
	m_hormigon = _mat(Color(0.5, 0.5, 0.48), 0.95)
	m_chapa_camion = _mat(Color(0.88, 0.88, 0.86), 0.5)
	m_cabina = _mat(Color(0.6, 0.08, 0.07), 0.4)
	m_vidrio = _mat(Color(0.05, 0.07, 0.1), 0.1)
	m_goma = _mat(Color(0.05, 0.05, 0.05), 0.9)
	m_faro = _emisivo(Color(1.0, 0.95, 0.8), 3.0)
	m_trasera = _emisivo(Color(1.0, 0.1, 0.05), 2.0)
	m_piel = _mat(Color(0.78, 0.6, 0.47), 0.8)
	m_jean = _mat(Color(0.18, 0.24, 0.38), 0.9)
	m_camisa = _mat(Color(0.55, 0.15, 0.12), 0.9)
	m_gorra = _mat(Color(0.1, 0.2, 0.45), 0.8)
	m_humo = StandardMaterial3D.new()
	m_humo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_humo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_humo.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m_humo.vertex_color_use_as_albedo = true
	m_humo.albedo_color = Color(1, 1, 1, 1)


func _caja(padre: Node, pos: Vector3, tam: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)
	return mi


func _solido(padre: Node, pos: Vector3, tam: Vector3, mat: Material) -> void:
	var mi := _caja(padre, pos, tam, mat)
	var cuerpo := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = tam
	cs.shape = bs
	cuerpo.add_child(cs)
	mi.add_child(cuerpo)


func _csg(padre: Node, pos: Vector3, tam: Vector3, mat: Material) -> void:
	var b := CSGBox3D.new()
	b.size = tam
	b.position = pos
	b.material = mat
	b.use_collision = true
	padre.add_child(b)


func _rotulo(texto: String, pos: Vector3, giro: float, tam: int, color: Color, padre: Node = null) -> void:
	var l := Label3D.new()
	l.text = texto
	l.font_size = tam
	l.pixel_size = 0.005
	l.modulate = color
	l.outline_size = 8
	l.position = pos
	l.rotation_degrees.y = giro
	if padre == null:
		padre = self
	padre.add_child(l)
