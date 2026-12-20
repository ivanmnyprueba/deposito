extends Node3D
# NAVE ALTA: el depósito crece hacia el fondo (z < -30). Es un galpón de 8,5 m
# de alto con racks de palets de 4 niveles, donde el montacargas sí importa.
#
# Vista desde arriba (x hacia la derecha, z más negativo = más al fondo):
#
#   depósito viejo (techo de 4 m)        pared del fondo con 2 huecos
#   ----[N1]------[N2]-------------------------------------------------
#   W |N1| D1 |N2| D2 |N3| D3 |N4| D4 |N5| E     (filas de racks)
#   ...16 módulos por fila...
#   -------------- pasillo de cabecera + PLAYA DE INGRESO -------------
#
# Ubicaciones: N2-07D-C = pasillo N2, módulo 07, lado D (derecho mirando al
# fondo), nivel C. Niveles: A piso (picking), B 1,9 m, C 3,8 m, D 5,7 m.
# Lo que está en A lo usan los pickers; B, C y D son el pulmón.
#
# Tareas de la nave:
#   REPOSICIÓN  una ubicación de picking (A) se queda sin stock: sacás el
#               palet vacío y bajás el pulmón del mismo módulo.
#   UBICACIÓN   llega un palet a la PLAYA DE INGRESO: lo subís a la ubicación
#               libre que te piden.
#   CANAL       en recepción, los palets recibidos se mandan al canal (Q) y
#               los elevadoristas (Elevadorista.gd) los estiban arriba.
#   PICKERS     van sacando cajas de los palets del nivel A; cuando uno se
#               vacía hay que reponerlo bajando el pulmón (de arriba hacia abajo).
#   EXPEDICIÓN  Tareas.gd pide palets completos de la nave para los pedidos
#               (reservar_para_pedido); se cargan en el camión.

const XA := -3.6
const XB := 29.5
const Z0 := -30.2            # cara de la nave de la pared vieja del fondo
const ZF := -67.0
const H := 8.5
const HUECOS := [Vector2(-2.1, 1.9), Vector2(5.4, 8.5)]   # pasos desde el depósito viejo
const ALTO_HUECO := 3.6
const Z_INI := -34.6
const PASO := 1.6
const NB := 16
const NIVELES := [0.0, 1.9, 3.8, 5.7]
const LETRAS := ["A", "B", "C", "D"]
const ALTO_RACK := 7.0
const FONDO := 1.1
const FILAS := [
	{"x": -2.95, "dir": 1, "p": 1, "lado": "I"},
	{"x": 2.75, "dir": -1, "p": 1, "lado": "D"},
	{"x": 3.95, "dir": 1, "p": 2, "lado": "I"},
	{"x": 9.95, "dir": -1, "p": 2, "lado": "D"},
	{"x": 11.15, "dir": 1, "p": 3, "lado": "I"},
	{"x": 16.25, "dir": -1, "p": 3, "lado": "D"},
	{"x": 17.45, "dir": 1, "p": 4, "lado": "I"},
	{"x": 22.55, "dir": -1, "p": 4, "lado": "D"},
	{"x": 23.75, "dir": 1, "p": 5, "lado": "I"},
	{"x": 28.85, "dir": -1, "p": 5, "lado": "D"},
]
const PASILLOS_X := [-0.1, 6.95, 13.7, 20.0, 26.3]
const INGRESO := Vector3(13.7, 0.0, -64.2)
const LIMITE_REPO := 240.0
const Elev := preload("res://Elevadorista.gd")
const Y_SUR := -32.4          # pasillo de cabecera (sur)
const Y_NORTE := -62.0        # pasillo de cabecera (norte)
const ESPERA_CORREDOR := Vector3(9.6, 0.0, -32.4)
const LIMITE_UBIC := 300.0
const TOPE_NAVE := 6.2       # horquillas dentro de la nave
const TOPE_VIEJO := 2.4      # en el depósito viejo (techo de 4 m)
const PRODUCTOS := ["Aceite 15W40", "Filtro de aire", "Rodamiento 6205", "Grasa EP2",
	"Correa B-52", "Pintura epoxi", "Tornillería M12", "Cable 3x2,5", "Guantes nitrilo",
	"Film stretch", "Precinto", "Repuesto bomba", "Agua 6x2L", "Detergente 5L",
	"Arandelas", "Mangueras 1/2", "Etiquetas", "Rollos térmicos", "Fajas", "Juntas tóricas"]

var main: Node3D
var amp: Node
var tareas: Node
var mc: Node3D
var rng := RandomNumberGenerator.new()
var listo := false

var slots := {}              # código -> {code, fila, bahia, nivel, pos, sku, cara}
var repo := {}               # tarea de reposición en curso
var ubic := {}               # tarea de ubicación en curso
var t_repo := 45.0
var t_ubic := 90.0
var t_tick := 0.0
var cooldown := 0.0
var marcadores: Array = []   # {nodo, code, pal (opcional), tipo}
var canal: Array = []        # palets mandados desde recepción: {pal, dest}
var elevadoristas: Array = []
var corredor: Node = null    # el pasillo 2 del depósito viejo es angosto: de a uno
var sin_stock: Array = []    # ubicaciones A que vaciaron los pickers
var t_pickers := 6.0
var hud_nivel: Label
var aviso_techo := 0.0

var m_piso: StandardMaterial3D
var m_pared: StandardMaterial3D
var m_costilla: StandardMaterial3D
var m_zocalo: StandardMaterial3D
var m_techo: StandardMaterial3D
var m_cercha: StandardMaterial3D
var m_claraboya: StandardMaterial3D
var m_lampara: StandardMaterial3D
var m_poste: StandardMaterial3D
var m_viga: StandardMaterial3D
var m_deck: StandardMaterial3D
var m_amarillo: StandardMaterial3D
var m_negro: StandardMaterial3D
var m_blanco: StandardMaterial3D
var m_madera: StandardMaterial3D
var m_cargas: Array[StandardMaterial3D] = []
var m_marcador: StandardMaterial3D
var m_marcador_azul: StandardMaterial3D
var m_ingreso: StandardMaterial3D


func _ready() -> void:
	rng.seed = 7311
	main = get_parent()
	_materiales()
	_crear_hud()
	# main.gd arma sus paredes en su propio _ready (después de los hijos)
	await get_tree().process_frame
	amp = main.get_node_or_null("Ampliacion")
	tareas = main.get_node_or_null("Tareas")
	mc = main.get_node_or_null("Montacargas")
	_abrir_fondo()
	_galpon()
	_racks()
	_luces()
	_carteles()
	_playa_ingreso()
	_llenar()
	_crear_elevadoristas()
	rng.randomize()
	listo = true


# ======================================================================
#  Bucle
# ======================================================================

func _process(delta: float) -> void:
	if not listo:
		return
	_tope_horquillas(delta)
	_animar_marcadores(delta)
	cooldown = maxf(0.0, cooldown - delta)
	if not repo.is_empty():
		repo["t"] += delta
	if not ubic.is_empty():
		ubic["t"] += delta
	t_tick -= delta
	if t_tick > 0.0:
		return
	t_tick = 0.5
	_programar(0.5)
	_pickers(0.5)
	_asignar_canal()
	_revisar_repo()
	_revisar_ubic()
	_limpiar_marcadores()


func _programar(dt: float) -> void:
	if repo.is_empty():
		t_repo -= dt
		if t_repo <= 0.0:
			_nueva_repo()
			t_repo = rng.randf_range(20.0, 35.0)
	if ubic.is_empty():
		t_ubic -= dt
		if t_ubic <= 0.0:
			_nueva_ubic()
			t_ubic = rng.randf_range(90.0, 140.0)


# El techo del depósito viejo es de 4 m: ahí las horquillas no suben tanto.
func _tope_horquillas(delta: float) -> void:
	aviso_techo = maxf(0.0, aviso_techo - delta)
	var manejado: Node3D = null
	for v in [mc, main.get_node_or_null("Retractil")]:
		if v == null:
			continue
		var g: Vector3 = v.global_position
		var en_nave := g.z < Z0 - 0.3 and g.x > XA and g.x < XB
		v.set("altura_tope", (TOPE_NAVE if v == mc else 7.0) if en_nave else TOPE_VIEJO)
		if bool(v.get("conduciendo")):
			if not en_nave and float(v.get("altura")) > TOPE_VIEJO + 0.05 and aviso_techo <= 0.0:
				aviso_techo = 5.0
				_toast("¡Uñas altas! Afuera de la nave el techo es bajo", Color(0.95, 0.55, 0.3))
			if en_nave:
				manejado = v
	if manejado == null:
		hud_nivel.visible = false
		return
	# Indicador de nivel mientras manejás en la nave
	var alt := float(manejado.get("altura"))
	var txt := ""
	for i in range(1, NIVELES.size()):
		var n: float = NIVELES[i]
		if alt > n - 0.32 and alt < n - 0.08:
			txt = "NIVEL %s · altura para SACAR" % LETRAS[i]
		elif alt >= n - 0.08 and alt < n + 0.3:
			txt = "NIVEL %s · altura para DEJAR" % LETRAS[i]
	if txt == "" and alt < 0.3:
		txt = "NIVEL A (piso)"
	hud_nivel.visible = txt != ""
	hud_nivel.text = txt


# ======================================================================
#  Reposición
# ======================================================================

func _nueva_repo() -> void:
	# Ubicaciones de picking vacías (o con el palet vacío) que tengan pulmón arriba.
	# Primero las que acaban de vaciar los pickers.
	var orden: Array = sin_stock.duplicate()
	for code in slots:
		if slots[code]["nivel"] == 0 and not orden.has(code):
			orden.append(code)
	var cands: Array = []
	for code in orden:
		var s: Dictionary = slots[code]
		var a := ocupante(code)
		if a != null and not a.has_meta("vacio"):
			continue
		if a != null and a.has_meta("reservado"):
			continue
		for nv in [3, 2, 1]:
			var arriba := _code(s["fila"], s["bahia"], nv)
			var pa := ocupante(arriba)
			if pa and not pa.has_meta("reservado") and not pa.has_meta("vacio"):
				cands.append([code, arriba, pa])
				break
		if cands.size() >= (1 if sin_stock.has(code) else 6):
			break
	if cands.is_empty():
		return
	var c: Array = cands[0] if sin_stock.has(cands[0][0]) else cands[rng.randi_range(0, cands.size() - 1)]
	sin_stock.erase(c[0])
	var pa: StaticBody3D = c[2]
	pa.set_meta("reservado", "repo")
	repo = {"destino": c[0], "origen": c[1], "sku": slots[c[0]]["sku"], "t": 0.0, "atrasado": false, "pal": pa}
	_marcador(c[1], "BAJAR\n%s" % c[1], m_marcador_azul, pa)
	_marcador(c[0], "REPONER\n%s" % c[0], m_marcador, null)
	_toast("REPOSICIÓN: los pickers no tienen %s en %s. Bajá el pulmón de %s" % [slots[c[0]]["producto"], c[0], c[1]], Color(0.94, 0.72, 0.29))


# Los pickers van sacando cajas del nivel A
func _pickers(dt: float) -> void:
	t_pickers -= dt
	if t_pickers > 0.0:
		return
	t_pickers = rng.randf_range(4.0, 8.0)
	var lista: Array = []
	for code in slots:
		if slots[code]["nivel"] != 0:
			continue
		var p := ocupante(code)
		if p and not p.has_meta("vacio") and not p.has_meta("reservado") and int(p.get_meta("stock", 0)) > 0:
			lista.append([code, p])
	if lista.is_empty():
		return
	var c: Array = lista[rng.randi_range(0, lista.size() - 1)]
	var p: StaticBody3D = c[1]
	var st := int(p.get_meta("stock", 0)) - rng.randi_range(1, 3)
	p.set_meta("stock", maxi(st, 0))
	if st <= 0:
		_vaciar(p)
		if not sin_stock.has(c[0]):
			sin_stock.append(c[0])
	else:
		_actualizar_carga(p)


func _actualizar_carga(p: StaticBody3D) -> void:
	var carga: MeshInstance3D = p.get_meta("malla_carga", null)
	if carga == null:
		return
	var maxi_st := maxf(1.0, float(p.get_meta("stock_max", 1)))
	var frac := clampf(float(p.get_meta("stock", 0)) / maxi_st, 0.15, 1.0)
	var ac: float = float(p.get_meta("alto_carga", 1.0)) * frac
	carga.scale.y = frac
	carga.position.y = 0.14 + ac / 2.0
	_alto(p, 0.14 + ac)
	_etiqueta_palet(p)


func _revisar_repo() -> void:
	if repo.is_empty():
		return
	if not repo["atrasado"] and repo["t"] > LIMITE_REPO:
		repo["atrasado"] = true
		_sumar(-3.0, "Pickers parados en %s" % repo["destino"])
	var p := ocupante(repo["destino"])
	if p == null:
		return
	if p.has_meta("vacio"):
		return
	if str(p.get_meta("sku", "")) != repo["sku"]:
		if cooldown <= 0.0:
			cooldown = 5.0
			_toast("Ese palet no es de %s: va el pulmón del mismo módulo" % repo["destino"], Color(0.95, 0.45, 0.35))
		return
	p.remove_meta("reservado")
	var st := rng.randi_range(18, 36)
	p.set_meta("stock", st)
	p.set_meta("stock_max", st)
	_actualizar_carga(p)
	_quitar_marcadores(repo["destino"])
	_quitar_marcadores(repo["origen"])
	_sumar(3.0 if repo["atrasado"] else 6.0, "Reposición %s" % repo["destino"])
	repo = {}


func _vaciar(p: StaticBody3D) -> void:
	p.set_meta("vacio", true)
	p.set_meta("stock", 0)
	var carga: Node3D = p.get_meta("malla_carga", null)
	if carga:
		carga.visible = false
	for c in p.get_children():
		if c is Label3D:
			c.queue_free()
	_alto(p, 0.14)
	_rotulo_palet(p, "VACÍO", Color(0.9, 0.3, 0.25))


# ======================================================================
#  Ubicación (de la playa de ingreso al rack)
# ======================================================================

func _nueva_ubic() -> void:
	var libres: Array = []
	for code in slots:
		var s: Dictionary = slots[code]
		if s["nivel"] < 2 or s.has("reservado_por"):
			continue
		if ocupante(code) == null:
			libres.append(code)
	if libres.is_empty():
		return
	# La playa tiene que estar libre
	for p in get_tree().get_nodes_in_group("palets"):
		if _dist_xz(p.global_position, INGRESO) < 1.3:
			return
	var dest: String = libres[rng.randi_range(0, libres.size() - 1)]
	var s: Dictionary = slots[dest]
	s["reservado_por"] = "ubic"
	var p := _crear_palet(s["sku"], rng.randi_range(0, 3), rng.randf_range(0.9, 1.4))
	main.add_child(p)
	p.global_position = INGRESO
	p.rotation_degrees.y = 90.0
	p.set_meta("reservado", "ubic")
	_rotulo_palet(p, "INGRESO\n%s\n→ %s" % [s["sku"], dest], Color(0.15, 0.25, 0.6))
	ubic = {"pal": p, "destino": dest, "t": 0.0, "atrasado": false}
	_marcador(dest, "UBICAR\n%s" % dest, m_marcador, null)
	_toast("UBICACIÓN: palet en la PLAYA DE INGRESO → %s" % dest, Color(0.94, 0.72, 0.29))


func _revisar_ubic() -> void:
	if ubic.is_empty():
		return
	var p: StaticBody3D = ubic["pal"]
	if not is_instance_valid(p):
		(slots[ubic["destino"]] as Dictionary).erase("reservado_por")
		_quitar_marcadores(ubic["destino"])
		ubic = {}
		return
	if not ubic["atrasado"] and ubic["t"] > LIMITE_UBIC:
		ubic["atrasado"] = true
		_sumar(-2.0, "Palet olvidado en la playa de ingreso")
	var code := slot_de(p)
	if code == "":
		return
	if code != ubic["destino"]:
		if cooldown <= 0.0:
			cooldown = 5.0
			_toast("Ubicación equivocada: ese palet va en %s" % ubic["destino"], Color(0.95, 0.45, 0.35))
		return
	p.remove_meta("reservado")
	for c in p.get_children():
		if c is Label3D:
			c.queue_free()
	(slots[code] as Dictionary).erase("reservado_por")
	_quitar_marcadores(code)
	_sumar(3.0 if ubic["atrasado"] else 5.0, "Palet ubicado en %s" % code)
	ubic = {}


# ======================================================================
#  Para los pedidos (lo llama Tareas.gd)
# ======================================================================

# Reserva n palets completos del pulmón (niveles B-D) para un pedido.
func reservar_para_pedido(id: int, n: int) -> Array:
	var res: Array = []
	if not listo:
		return res
	var cands: Array = []
	for code in slots:
		if slots[code]["nivel"] == 0:
			continue
		var p := ocupante(code)
		if p and not p.has_meta("reservado") and not p.has_meta("vacio"):
			cands.append([code, p])
	for _i in n:
		if cands.is_empty():
			break
		var k := rng.randi_range(0, cands.size() - 1)
		var c: Array = cands[k]
		cands.remove_at(k)
		var p: StaticBody3D = c[1]
		p.set_meta("reservado", "pedido")
		p.set_meta("pedido", id)
		_rotulo_palet(p, "PED %04d\n%s" % [id, c[0]], Color(0.75, 0.1, 0.08))
		_marcador(c[0], "PED %04d\n%s" % [id, c[0]], m_marcador_azul, p)
		res.append({"pal": p, "loc": c[0]})
	return res


func lineas_hud() -> Array[String]:
	var l: Array[String] = []
	if not repo.is_empty():
		l.append("REPOSICIÓN %s   %s" % [repo["destino"], _reloj(repo["t"], LIMITE_REPO)])
		var pa: StaticBody3D = repo["pal"]
		var bajado: bool = is_instance_valid(pa) and slot_de(pa) != repo["origen"]
		var vac := ocupante(repo["destino"])
		var libre: bool = vac == null or not vac.has_meta("vacio") or str(vac.get_meta("sku", "")) == ""
		l.append(" [%s] sacar el palet vacío de %s" % ["x" if libre else " ", repo["destino"]])
		l.append(" [%s] bajar el pulmón de %s" % ["x" if bajado else " ", repo["origen"]])
		l.append(" [ ] dejarlo en %s" % repo["destino"])
	var en_camino := 0
	for e in elevadoristas:
		if not e.libre():
			en_camino += 1
	if not canal.is_empty() or en_camino > 0:
		if not l.is_empty():
			l.append("")
		l.append("CANAL: %d esperando · %d elevadorista%s trabajando" % [canal.size(), en_camino, "" if en_camino == 1 else "s"])
	if not ubic.is_empty():
		if not l.is_empty():
			l.append("")
		l.append("UBICACIÓN   %s" % _reloj(ubic["t"], LIMITE_UBIC))
		l.append(" [ ] PLAYA DE INGRESO → %s" % ubic["destino"])
	return l


# ======================================================================
#  Canal de recepción y elevadoristas
# ======================================================================

func _crear_elevadoristas() -> void:
	var datos := [
		["Gonzalo", Vector3(28.9, 0.0, -32.3), 0.0, Color(0.95, 0.75, 0.1)],
		["Richard", Vector3(28.9, 0.0, -64.8), 0.0, Color(0.85, 0.2, 0.15)],
	]
	for d in datos:
		var e := Node3D.new()
		e.set_script(Elev)
		main.add_child(e)
		e.iniciar(self, d[0], d[1], d[2], d[3])
		elevadoristas.append(e)


# Lo llama Tareas.gd cuando en recepción apretás Q sobre un palet recibido.
func mandar_al_canal(p: StaticBody3D) -> String:
	var libres: Array = []
	for code in slots:
		var s: Dictionary = slots[code]
		if s["nivel"] == 0 or s.has("reservado_por"):
			continue
		if ocupante(code) == null:
			libres.append(code)
	if libres.is_empty():
		return ""
	var dest: String = libres[rng.randi_range(0, libres.size() - 1)]
	(slots[dest] as Dictionary)["reservado_por"] = "canal"
	p.set_meta("canal", dest)
	p.set_meta("reservado", "canal")
	for c in p.get_children():
		if c is Label3D:
			c.queue_free()
	_rotulo_palet(p, "CANAL\n→ %s" % dest, Color(0.15, 0.25, 0.6))
	canal.append({"pal": p, "dest": dest})
	return dest


func _asignar_canal() -> void:
	while not canal.is_empty():
		var libre: Node = null
		for e in elevadoristas:
			if e.libre():
				libre = e
				break
		if libre == null:
			return
		var t: Dictionary = canal.pop_front()
		if not is_instance_valid(t["pal"]):
			(slots[t["dest"]] as Dictionary).erase("reservado_por")
			continue
		libre.asignar(t)
		_toast("%s va a buscar el palet del canal" % libre.nombre, Color(0.8, 0.85, 0.95))


func tomar_corredor(e: Node) -> bool:
	if corredor == null or corredor == e or not is_instance_valid(corredor):
		corredor = e
		return true
	return false


func soltar_corredor(e: Node) -> void:
	if corredor == e:
		corredor = null


func estibar(p: Node3D, dest: String) -> void:
	var s: Dictionary = slots[dest]
	p.reparent(main)
	p.global_position = s["pos"]
	p.global_rotation = Vector3(0.0, PI / 2.0, 0.0)
	(p as CollisionObject3D).collision_layer = 1
	p.remove_meta("reservado")
	p.remove_meta("canal")
	p.set_meta("sku", s["sku"])
	p.set_meta("nave", true)
	for c in p.get_children():
		if c is Label3D:
			c.queue_free()
	s.erase("reservado_por")


func trabajo_perdido(e: Node, t: Dictionary) -> void:
	soltar_corredor(e)
	if slots.has(t.get("dest", "")):
		(slots[t["dest"]] as Dictionary).erase("reservado_por")
	var p = t.get("pal")
	if p != null and is_instance_valid(p):
		p.remove_meta("canal")
		p.remove_meta("reservado")


# Ruta completa: casa → corredor → recepción (toma el palet) → nave → ubicación → casa
func ruta_elevador(e: Node3D, t: Dictionary) -> Array:
	var r: Array = []
	var pal: Node3D = t["pal"]
	var s: Dictionary = slots[t["dest"]]
	var desde: Vector3 = e.position
	if desde.z < -50.0:
		r.append({"p": Vector3(desde.x - 2.0, 0, Y_NORTE)})
		r.append({"p": Vector3(PASILLOS_X[2], 0, Y_NORTE)})
		r.append({"p": Vector3(PASILLOS_X[2], 0, Y_SUR)})
	r.append({"p": ESPERA_CORREDOR})
	r.append({"lock": true})
	r.append({"p": Vector3(6.95, 0, Y_SUR)})
	r.append({"p": Vector3(6.95, 0, -30.9)})
	r.append({"p": Vector3(6.0, 0, -29.2)})
	var frente := Vector3(6.0, 0, -3.2)
	r.append({"p": frente})
	# Acercarse al palet de frente, por el lado más cómodo
	var g := pal.global_position
	g.y = 0.0
	var zb := pal.global_transform.basis.z
	zb.y = 0.0
	zb = zb.normalized()
	var lado := 1.0 if (g + zb * 1.55).distance_to(frente) < (g - zb * 1.55).distance_to(frente) else -1.0
	var ap := g + zb * lado * 1.55
	var pre := g + zb * lado * 2.9
	r.append({"p": pre})
	r.append({"p": ap})
	r.append({"tomar": true})
	r.append({"p": pre, "rev": true})
	r.append({"p": frente})
	r.append({"p": Vector3(6.0, 0, -29.2)})
	r.append({"p": Vector3(6.95, 0, -30.9)})
	r.append({"p": Vector3(6.95, 0, Y_SUR)})
	# A la ubicación
	var f: Dictionary = FILAS[s["fila"]]
	var dir: int = f["dir"]
	var ax: float = PASILLOS_X[int(f["p"]) - 1]
	var pos: Vector3 = s["pos"]
	r.append({"p": Vector3(ax, 0, Y_SUR)})
	r.append({"unlock": true})
	r.append({"p": Vector3(ax, 0, pos.z)})
	r.append({"yaw": dir * PI / 2.0})
	r.append({"h": pos.y + 0.03})
	r.append({"p": Vector3(pos.x + dir * 1.55, 0, pos.z)})
	r.append({"dejar": true})
	r.append({"p": Vector3(ax, 0, pos.z), "rev": true})
	r.append({"h": 0.0})
	if e.get("casa").z < -50.0:
		r.append({"p": Vector3(ax, 0, Y_NORTE)})
	else:
		r.append({"p": Vector3(ax, 0, Y_SUR)})
	r.append_array(_tramo_casa(e))
	return r


func ruta_a_casa(e: Node3D) -> Array:
	var r: Array = []
	if float(e.get("altura")) > 0.0:
		r.append({"h": 0.0})
	if e.position.z > -30.5:
		# Está en el depósito viejo: vuelve por el pasillo 2
		r.append({"p": Vector3(6.0, 0, -3.2)})
		r.append({"p": Vector3(6.0, 0, -29.2)})
		r.append({"p": Vector3(6.95, 0, -30.9)})
		r.append({"p": Vector3(6.95, 0, Y_SUR)})
	r.append({"unlock": true})
	r.append_array(_tramo_casa(e))
	return r


func _tramo_casa(e: Node3D) -> Array:
	var casa: Vector3 = e.get("casa")
	return [{"p": Vector3(casa.x - 2.0, 0, casa.z)}, {"p": casa}, {"yaw": float(e.get("casa_yaw"))}, {"fin": true}]


# ======================================================================
#  Ubicaciones
# ======================================================================

func _code(fila: int, bahia: int, nivel: int) -> String:
	var f: Dictionary = FILAS[fila]
	return "N%d-%02d%s-%s" % [f["p"], bahia, f["lado"], LETRAS[nivel]]


func _z_bahia(b: int) -> float:
	return Z_INI - PASO * (b - 0.5)


# Código de la ubicación donde está apoyado un palet ("" si no está bien puesto)
func slot_de(p: Node3D) -> String:
	if p == null or not is_instance_valid(p) or p.get_parent() != main:
		return ""
	var g := p.global_position
	if g.z > Z_INI + 0.3 or g.z < Z_INI - PASO * NB - 0.3:
		return ""
	var fila := -1
	for i in FILAS.size():
		if absf(g.x - float(FILAS[i]["x"])) < 0.3:
			fila = i
			break
	if fila < 0:
		return ""
	var b := floori((Z_INI - g.z) / PASO) + 1
	if b < 1 or b > NB or absf(g.z - _z_bahia(b)) > 0.28:
		return ""
	var nivel := -1
	for i in NIVELES.size():
		if absf(g.y - float(NIVELES[i])) < 0.25:
			nivel = i
	if nivel < 0:
		return ""
	# El lado largo (1,2 m) va a lo largo del rack
	var d := fposmod(p.global_rotation.y - PI / 2.0, PI)
	if d > 0.3 and d < PI - 0.3:
		return ""
	return _code(fila, b, nivel)


func ocupante(code: String) -> StaticBody3D:
	if not slots.has(code):
		return null
	var pos: Vector3 = slots[code]["pos"]
	for p in get_tree().get_nodes_in_group("palets"):
		if p is StaticBody3D and absf(p.global_position.x - pos.x) < 0.45 and absf(p.global_position.z - pos.z) < 0.6 and absf(p.global_position.y - pos.y) < 0.4:
			if p.get_parent() == main:
				return p
	return null


# ======================================================================
#  Construcción
# ======================================================================

# Saca la pared vieja del fondo (de main.gd y Ampliacion.gd) y lo que tenía pegado
func _abrir_fondo() -> void:
	for padre in [main, amp]:
		if padre == null:
			continue
		for c in padre.get_children():
			if c is CSGBox3D and absf(c.position.z + 30.1) < 0.06 and c.size.z <= 0.3 and c.size.y >= 3.5:
				c.queue_free()
			elif c is MeshInstance3D and c.position.z < -29.85 and c.position.z > -30.06:
				c.queue_free()
	# Pared nueva, de alto completo, con los dos pasos
	var zw := -30.1
	var x := XA - 0.2
	for hv in HUECOS:
		var h: Vector2 = hv
		_csg(Vector3((x + h.x) / 2.0, H / 2.0, zw), Vector3(h.x - x, H, 0.2), m_pared)
		_csg(Vector3((h.x + h.y) / 2.0, (ALTO_HUECO + H) / 2.0, zw), Vector3(h.y - h.x, H - ALTO_HUECO, 0.2), m_pared)
		# Marco amarillo y negro del paso
		for xx in [h.x + 0.06, h.y - 0.06]:
			for j in 6:
				var m := m_amarillo if j % 2 == 0 else m_negro
				_caja(self, Vector3(xx, 0.3 + 0.6 * j, zw + 0.12), Vector3(0.1, 0.6, 0.04), m)
				_caja(self, Vector3(xx, 0.3 + 0.6 * j, zw - 0.12), Vector3(0.1, 0.6, 0.04), m)
		x = h.y
	_csg(Vector3((x + XB + 0.2) / 2.0, H / 2.0, zw), Vector3(XB + 0.2 - x, H, 0.2), m_pared)
	# Zócalo de los dos lados, salvo en los pasos
	var tramos: Array = []
	var xa := XA
	for hv in HUECOS:
		tramos.append(Vector2(xa, hv.x))
		xa = hv.y
	tramos.append(Vector2(xa, XB))
	for t in tramos:
		var a: float = t.x
		var b: float = t.y
		if a < 15.7:
			_caja(self, Vector3((a + minf(b, 15.7)) / 2.0, 0.9, -29.98), Vector3(minf(b, 15.7) - a, 1.8, 0.04), m_zocalo)
		_caja(self, Vector3((a + b) / 2.0, 0.9, -30.22), Vector3(b - a, 1.8, 0.04), m_zocalo)


func _galpon() -> void:
	var cx := (XA + XB) / 2.0
	var cz := (-30.0 + ZF) / 2.0
	var largo := -30.0 - ZF
	var ancho := XB - XA
	_csg(Vector3(cx, -0.1, cz), Vector3(ancho + 0.4, 0.2, largo), m_piso)
	_csg(Vector3(cx, H + 0.1, cz), Vector3(ancho + 0.4, 0.2, largo + 0.2), m_techo)
	_csg(Vector3(XA - 0.1, H / 2.0, cz), Vector3(0.2, H, largo), m_pared)
	_csg(Vector3(XB + 0.1, H / 2.0, cz), Vector3(0.2, H, largo), m_pared)
	_csg(Vector3(cx, H / 2.0, ZF - 0.1), Vector3(ancho + 0.4, H, 0.2), m_pared)
	# Zócalo
	_caja(self, Vector3(XA + 0.02, 0.9, cz), Vector3(0.04, 1.8, largo), m_zocalo)
	_caja(self, Vector3(XB - 0.02, 0.9, cz), Vector3(0.04, 1.8, largo), m_zocalo)
	_caja(self, Vector3(cx, 0.9, ZF + 0.02), Vector3(ancho, 1.8, 0.04), m_zocalo)
	# Costillas de la chapa
	var z := -30.6
	while z > ZF + 0.3:
		_caja(self, Vector3(XA + 0.03, 5.1, z), Vector3(0.05, 6.6, 0.07), m_costilla)
		_caja(self, Vector3(XB - 0.03, 5.1, z), Vector3(0.05, 6.6, 0.07), m_costilla)
		z -= 0.9
	var x := XA + 0.4
	while x < XB - 0.2:
		_caja(self, Vector3(x, 5.1, ZF + 0.03), Vector3(0.07, 6.6, 0.05), m_costilla)
		x += 0.9
	# Cerchas y claraboyas
	var zz := -33.0
	while zz > ZF:
		_caja(self, Vector3(cx, H - 0.35, zz), Vector3(ancho, 0.2, 0.2), m_cercha)
		for xx in PASILLOS_X:
			_caja(self, Vector3(xx, H - 0.02, zz - 3.0), Vector3(1.0, 0.03, 2.6), m_claraboya)
		zz -= 6.0
	# Líneas del piso: pasillo de cabecera y la cara de cada rack
	for f in FILAS:
		var cara: float = f["x"] + f["dir"] * 0.55
		var xl: float = cara + f["dir"] * 0.12
		_caja(self, Vector3(xl, 0.008, Z_INI - PASO * NB / 2.0), Vector3(0.1, 0.012, PASO * NB), m_amarillo)
	for zl in [Z_INI + 0.25, Z_INI - PASO * NB - 0.25]:
		_caja(self, Vector3(cx, 0.008, zl), Vector3(ancho - 0.4, 0.012, 0.1), m_amarillo)


func _racks() -> void:
	var largo := PASO * NB
	var zc := Z_INI - largo / 2.0
	for i in FILAS.size():
		var f: Dictionary = FILAS[i]
		var xc: float = f["x"]
		var dir: int = f["dir"]
		var cara: float = xc + dir * 0.55
		var atras: float = xc - dir * 0.55
		var cuerpo := StaticBody3D.new()
		add_child(cuerpo)
		# Marcos (parantes azules) en el borde de cada módulo
		for j in NB + 1:
			var z := Z_INI - PASO * j
			for xx in [cara - dir * 0.04, atras + dir * 0.04]:
				_caja(self, Vector3(xx, ALTO_RACK / 2.0, z), Vector3(0.08, ALTO_RACK, 0.08), m_poste)
			_caja(self, Vector3(cara - dir * 0.04, 0.25, z), Vector3(0.14, 0.5, 0.14), m_amarillo)   # protector
			for y in [0.6, 2.6, 4.6, 6.6]:
				_caja(self, Vector3(xc, y, z), Vector3(FONDO - 0.1, 0.04, 0.04), m_poste)
			_col(cuerpo, Vector3(xc, ALTO_RACK / 2.0, z), Vector3(FONDO, ALTO_RACK, 0.1))
		# Largueros naranjas y piso de malla en B, C y D
		for nv in range(1, NIVELES.size()):
			var y: float = NIVELES[nv]
			for xx in [cara - dir * 0.03, atras + dir * 0.03]:
				_caja(self, Vector3(xx, y - 0.07, zc), Vector3(0.06, 0.14, largo), m_viga)
			_caja(self, Vector3(xc, y - 0.015, zc), Vector3(FONDO - 0.12, 0.03, largo), m_deck)
			_col(cuerpo, Vector3(xc, y - 0.03, zc), Vector3(FONDO, 0.06, largo))
		# Defensas en las puntas
		for zp in [Z_INI + 0.2, Z_INI - largo - 0.2]:
			_caja(self, Vector3(xc, 0.4, zp), Vector3(FONDO, 0.8, 0.12), m_amarillo)
			_col(cuerpo, Vector3(xc, 0.4, zp), Vector3(FONDO, 0.8, 0.12))
		# Ubicaciones
		for b in range(1, NB + 1):
			var zb := _z_bahia(b)
			for nv in NIVELES.size():
				var code := _code(i, b, nv)
				slots[code] = {"code": code, "fila": i, "bahia": b, "nivel": nv,
					"pos": Vector3(xc, NIVELES[nv], zb), "sku": "", "cara": cara}
			# Chapa del módulo en el larguero de B, del lado del pasillo
			var l := Label3D.new()
			l.text = "N%d-%02d%s" % [f["p"], b, f["lado"]]
			l.font_size = 48
			l.pixel_size = 0.004
			l.modulate = Color(0.05, 0.05, 0.05)
			l.outline_size = 0
			l.position = Vector3(cara + dir * 0.005, NIVELES[1] - 0.07, zb)
			l.rotation_degrees.y = 90.0 if dir > 0 else -90.0
			l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(l)
			_caja(self, Vector3(cara + dir * 0.002, NIVELES[1] - 0.07, zb), Vector3(0.004, 0.13, 0.5), m_blanco)
		# Letras de nivel al principio de cada fila
		for nv in range(1, NIVELES.size()):
			var ln := Label3D.new()
			ln.text = "%s  %.1f m" % [LETRAS[nv], NIVELES[nv]]
			ln.font_size = 56
			ln.pixel_size = 0.004
			ln.modulate = Color(0.95, 0.8, 0.2)
			ln.position = Vector3(cara + dir * 0.06, NIVELES[nv] + 0.15, Z_INI - 0.25)
			ln.rotation_degrees.y = 90.0 if dir > 0 else -90.0
			add_child(ln)


func _luces() -> void:
	var puntos: Array = []
	for x in PASILLOS_X:
		for z in [-37.0, -45.0, -53.0, -61.0]:
			puntos.append(Vector3(x, H - 0.4, z))
	for x in [3.0, 13.7, 24.0]:
		puntos.append(Vector3(x, H - 0.4, -31.9))
		puntos.append(Vector3(x, H - 0.4, -64.0))
	for p: Vector3 in puntos:
		_caja(self, p + Vector3(0, 0.25, 0), Vector3(0.5, 0.1, 0.5), m_lampara)
		var luz := OmniLight3D.new()
		luz.position = p
		luz.omni_range = 11.0
		luz.light_energy = 1.5
		luz.light_color = Color(1.0, 0.95, 0.82)
		luz.shadow_enabled = false
		add_child(luz)


func _carteles() -> void:
	for i in PASILLOS_X.size():
		var x: float = PASILLOS_X[i]
		_colgante("PASILLO N%d" % (i + 1), Vector3(x, 5.0, -32.2), 2.2)
		_colgante("PASILLO N%d" % (i + 1), Vector3(x, 5.0, Z_INI - PASO * NB - 1.0), 2.2)
	# Del lado del depósito viejo, arriba de los pasos
	for hv in HUECOS:
		var h: Vector2 = hv
		var l := Label3D.new()
		l.text = "NAVE ALTA ▲  montacargas: horquillas abajo"
		l.font_size = 40
		l.pixel_size = 0.005
		l.modulate = Color(0.95, 0.85, 0.3)
		l.position = Vector3((h.x + h.y) / 2.0, 3.78, -29.96)
		add_child(l)


func _colgante(texto: String, pos: Vector3, ancho: float) -> void:
	_caja(self, pos, Vector3(ancho, 0.45, 0.04), m_amarillo)
	for k in [-1, 1]:
		var l := Label3D.new()
		l.text = texto
		l.font_size = 64
		l.pixel_size = 0.005
		l.modulate = Color(0.08, 0.06, 0.03)
		l.outline_size = 0
		l.position = pos + Vector3(0, 0, 0.03 * k)
		l.rotation_degrees.y = 0.0 if k > 0 else 180.0
		add_child(l)
	for sx in [-ancho / 2.0 + 0.1, ancho / 2.0 - 0.1]:
		_caja(self, pos + Vector3(sx, (H - pos.y) / 2.0, 0), Vector3(0.02, H - pos.y - 0.2, 0.02), m_negro)


func _playa_ingreso() -> void:
	var r := Vector2(3.2, 2.4)
	_caja(self, INGRESO + Vector3(0, 0.006, 0), Vector3(r.x, 0.012, r.y), m_ingreso)
	for sx in [-r.x / 2.0, r.x / 2.0]:
		_caja(self, INGRESO + Vector3(sx, 0.01, 0), Vector3(0.1, 0.014, r.y), m_amarillo)
	for sz in [-r.y / 2.0, r.y / 2.0]:
		_caja(self, INGRESO + Vector3(0, 0.01, sz), Vector3(r.x, 0.014, 0.1), m_amarillo)
	_colgante("PLAYA DE INGRESO", INGRESO + Vector3(0, 4.2, -1.6), 3.0)


# Llena los racks: A casi completo (picking), el pulmón a medias.
func _llenar() -> void:
	var n := 0
	for i in FILAS.size():
		for b in range(1, NB + 1):
			var sku := "%02d-%03d" % [i + 10, b * 7 + i]
			var prod: String = PRODUCTOS[(i * 7 + b) % PRODUCTOS.size()]
			var tipo := rng.randi_range(0, 3)
			for nv in NIVELES.size():
				var code := _code(i, b, nv)
				slots[code]["sku"] = sku
				slots[code]["producto"] = prod
				var prob := 0.55 if nv == 0 else 0.6
				if rng.randf() > prob:
					continue
				var p := _crear_palet(sku, tipo, rng.randf_range(0.9, 1.45))
				p.set_meta("producto", prod)
				main.add_child(p)
				p.global_position = slots[code]["pos"]
				p.rotation_degrees.y = 90.0
				if nv == 0:
					var st := rng.randi_range(4, 30)
					p.set_meta("stock", st)
					p.set_meta("stock_max", 30)
					_actualizar_carga(p)
				n += 1
	print("Nave: %d palets en %d ubicaciones" % [n, slots.size()])


# ======================================================================
#  Palets livianos (pocas mallas, para que la nave no pese)
# ======================================================================

func _crear_palet(sku: String, tipo: int, alto_carga: float) -> StaticBody3D:
	var p := StaticBody3D.new()
	p.add_to_group("palets")
	p.set_meta("sku", sku)
	p.set_meta("nave", true)
	var base := MeshInstance3D.new()
	base.mesh = _malla_base()
	base.material_override = m_madera
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(base)
	var carga := _caja(p, Vector3(0, 0.14 + alto_carga / 2.0, 0), Vector3(1.12, alto_carga, 0.94), m_cargas[tipo % m_cargas.size()])
	carga.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.set_meta("malla_carga", carga)
	p.set_meta("alto_carga", alto_carga)
	var cs := CollisionShape3D.new()
	cs.name = "Col"
	cs.shape = BoxShape3D.new()
	p.add_child(cs)
	_alto(p, 0.14 + alto_carga)
	return p


# Base del palet con los huecos para las uñas (una sola malla compartida)
var _base_cache: ArrayMesh = null
func _malla_base() -> ArrayMesh:
	if _base_cache:
		return _base_cache
	var st := SurfaceTool.new()
	var piezas := [[Vector3(0, 0.13, 0), Vector3(1.2, 0.04, 1.0)]]
	for sx in [-0.55, 0.0, 0.55]:
		piezas.append([Vector3(sx, 0.055, 0), Vector3(0.1, 0.11, 1.0)])
	for pz in piezas:
		var bm := BoxMesh.new()
		bm.size = pz[1]
		st.append_from(bm, 0, Transform3D(Basis(), pz[0]))
	_base_cache = st.commit()
	return _base_cache


func _alto(p: StaticBody3D, alto: float) -> void:
	p.set_meta("alto", alto)
	var cs: CollisionShape3D = p.get_node("Col")
	(cs.shape as BoxShape3D).size = Vector3(1.2, alto, 1.0)
	cs.position = Vector3(0, alto / 2.0, 0)


func _etiqueta_palet(p: StaticBody3D) -> void:
	for c in p.get_children():
		if c is Label3D:
			c.queue_free()
	var txt := "%s\n%s" % [p.get_meta("sku", ""), p.get_meta("producto", "")]
	if p.has_meta("stock"):
		txt += "\nstock %d" % int(p.get_meta("stock"))
	_rotulo_palet(p, txt)


# Rótulo en las dos caras del lado de 1 m (las que dan al pasillo)
func _rotulo_palet(p: StaticBody3D, texto: String, color := Color(0.08, 0.06, 0.04)) -> void:
	for k in [-1, 1]:
		var l := Label3D.new()
		l.text = texto
		l.font_size = 32
		l.pixel_size = 0.0035
		l.modulate = color
		l.outline_size = 4
		l.position = Vector3(0, 0.55, 0.48 * k)
		l.rotation_degrees.y = 0.0 if k > 0 else 180.0
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.add_child(l)


# ======================================================================
#  Marcadores (flecha y marco verde en la ubicación)
# ======================================================================

func _marcador(code: String, texto: String, mat: StandardMaterial3D, pal: Node3D) -> void:
	var s: Dictionary = slots[code]
	var pos: Vector3 = s["pos"]
	var f: Dictionary = FILAS[s["fila"]]
	var dir: int = f["dir"]
	var m := Node3D.new()
	m.add_to_group("no_unir")
	add_child(m)
	m.global_position = Vector3(s["cara"], pos.y, pos.z)
	# Marco brillante en la boca de la ubicación
	var marco := _caja(m, Vector3(dir * 0.02, 0.8, 0), Vector3(0.03, 1.6, 1.45), mat)
	marco.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flecha := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.22
	cm.bottom_radius = 0.0
	cm.height = 0.4
	flecha.mesh = cm
	flecha.material_override = mat
	flecha.position = Vector3(dir * 0.9, 2.0, 0)
	m.add_child(flecha)
	var l := Label3D.new()
	l.text = texto
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 56
	l.pixel_size = 0.006
	l.outline_size = 12
	l.modulate = Color(0.6, 1.0, 0.7) if mat == m_marcador else Color(0.6, 0.8, 1.0)
	l.no_depth_test = true
	l.position = Vector3(dir * 0.9, 2.55, 0)
	m.add_child(l)
	marcadores.append({"nodo": m, "code": code, "pal": pal, "flecha": flecha})


func _animar_marcadores(delta: float) -> void:
	var t := Time.get_ticks_msec() / 250.0
	for mk in marcadores:
		var fl: Node3D = mk["flecha"]
		if is_instance_valid(fl):
			fl.position.y = 2.0 + sin(t) * 0.08
			fl.rotation.y += delta * 2.0


# Un marcador con palet se va cuando ese palet sale de su ubicación
func _limpiar_marcadores() -> void:
	for mk in marcadores.duplicate():
		var pal = mk["pal"]
		if pal == null:
			continue
		if not is_instance_valid(pal) or slot_de(pal) != mk["code"]:
			(mk["nodo"] as Node3D).queue_free()
			marcadores.erase(mk)


func _quitar_marcadores(code: String) -> void:
	for mk in marcadores.duplicate():
		if mk["code"] == code:
			if is_instance_valid(mk["nodo"]):
				(mk["nodo"] as Node3D).queue_free()
			marcadores.erase(mk)


# ======================================================================
#  HUD y helpers
# ======================================================================

func _crear_hud() -> void:
	var capa := CanvasLayer.new()
	add_child(capa)
	hud_nivel = Label.new()
	hud_nivel.add_theme_font_size_override("font_size", 24)
	hud_nivel.add_theme_color_override("font_color", Color(0.95, 0.85, 0.3))
	hud_nivel.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_nivel.add_theme_constant_override("outline_size", 6)
	hud_nivel.anchor_left = 0.5
	hud_nivel.anchor_right = 0.5
	hud_nivel.anchor_top = 1.0
	hud_nivel.anchor_bottom = 1.0
	hud_nivel.offset_left = -260.0
	hud_nivel.offset_right = 260.0
	hud_nivel.offset_top = -150.0
	hud_nivel.offset_bottom = -118.0
	hud_nivel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_nivel.visible = false
	capa.add_child(hud_nivel)


func _toast(texto: String, color: Color) -> void:
	if tareas and tareas.has_method("_toast"):
		tareas.call("_toast", texto, color)
	else:
		print(texto)


func _sumar(d: float, motivo: String) -> void:
	if tareas and tareas.has_method("_sumar"):
		tareas.call("_sumar", d, motivo)


func _reloj(seg: float, limite: float) -> String:
	if tareas and tareas.has_method("_reloj"):
		return tareas.call("_reloj", seg, limite)
	return "%d s" % int(seg)


func _dist_xz(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _mat(color: Color, rugosidad := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rugosidad
	return m


func _emisivo(color: Color, energia: float, alfa := 1.0) -> StandardMaterial3D:
	var m := _mat(color, 0.5)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energia
	if alfa < 1.0:
		m.albedo_color.a = alfa
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _materiales() -> void:
	m_piso = _mat(Color(0.40, 0.42, 0.40), 0.75)
	m_pared = _mat(Color(0.62, 0.64, 0.63), 0.7)
	m_costilla = _mat(Color(0.52, 0.54, 0.53), 0.7)
	m_zocalo = _mat(Color(0.82, 0.82, 0.78), 0.9)
	m_techo = _mat(Color(0.32, 0.33, 0.34), 0.8)
	m_cercha = _mat(Color(0.08, 0.08, 0.09), 0.7)
	m_claraboya = _emisivo(Color(0.55, 0.62, 0.70), 0.25)
	m_lampara = _emisivo(Color(1.0, 0.96, 0.85), 3.0)
	m_poste = _mat(Color(0.10, 0.28, 0.62), 0.5)
	m_viga = _mat(Color(0.95, 0.45, 0.08), 0.5)
	m_deck = _mat(Color(0.55, 0.57, 0.58), 0.6)
	m_amarillo = _mat(Color(0.95, 0.78, 0.10), 0.6)
	m_negro = _mat(Color(0.05, 0.05, 0.05), 0.9)
	m_blanco = _mat(Color(0.95, 0.95, 0.92), 0.9)
	m_madera = _mat(Color(0.62, 0.47, 0.30), 0.95)
	m_cargas.append(_mat(Color(0.71, 0.55, 0.36), 0.95))     # cartón
	m_cargas.append(_mat(Color(0.60, 0.46, 0.30), 0.95))     # cartón oscuro
	m_cargas.append(_mat(Color(0.80, 0.78, 0.70), 0.3))      # envuelto en film
	m_cargas.append(_mat(Color(0.25, 0.40, 0.65), 0.6))      # bidones azules
	m_marcador = _emisivo(Color(0.2, 1.0, 0.4), 1.5, 0.45)
	m_marcador_azul = _emisivo(Color(0.3, 0.6, 1.0), 1.5, 0.45)
	m_ingreso = _mat(Color(0.20, 0.32, 0.50), 0.8)


func _csg(pos: Vector3, tam: Vector3, mat: Material) -> void:
	var c := CSGBox3D.new()
	c.position = pos
	c.size = tam
	c.material = mat
	c.use_collision = true
	add_child(c)


func _caja(padre: Node, pos: Vector3, tam: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)
	return mi


func _col(cuerpo: StaticBody3D, pos: Vector3, tam: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = tam
	cs.shape = bs
	cs.position = pos
	cuerpo.add_child(cs)
