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
#   ---------------------- pasillo de cabecera norte -----------------
#
# Ubicaciones: N2-07D-C = pasillo N2, módulo 07, lado D (derecho mirando al
# fondo), nivel C. Niveles: A piso (picking), B 1,9 m, C 3,8 m, D 5,7 m.
# Lo que está en A lo usan los pickers; B, C y D son el pulmón.
#
# Tareas de la nave:
#   UBICACIÓN   los palets que recepcionás en el CANAL (pasillo 1, al lado del
#               portón 1) van a una posición ALTA (C o D) con el retráctil.
#   PICKERS     van sacando cajas del nivel A; cuando un palet se vacía se lo
#               llevan y hay que REPONER bajando el pulmón del mismo módulo.
#   PEDIDOS     sacan cajas sueltas y palets completos del nivel A.
#   COMPAÑEROS  si una tarea espera mucho, la hace Gonzalo o Richard
#               (Elevadorista.gd).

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
const APOYO_VIGA := 0.1      # escalón de apoyo del larguero (m hacia adentro); tolerancia de profundidad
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
const MAX_REPOS := 3
const ESPERA_COMPANERO := 90.0   # segundos que espera una tarea antes de que la haga un compañero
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
var repos: Array = []        # reposiciones en curso (arriba → A)
var ubics: Array = []        # palets del canal que van a una posición alta
var t_repo := 30.0
var t_tick := 0.0
var cooldown := 0.0
var marcadores: Array = []   # {nodo, code, pal (opcional), tipo}
var elevadoristas: Array = []
var corredor: Node = null    # el pasillo 1 (canal) es angosto: de a un elevadorista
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
	for r in repos:
		r["t"] += delta
	for u in ubics:
		u["t"] += delta
	t_tick -= delta
	if t_tick > 0.0:
		return
	t_tick = 0.5
	t_repo -= 0.5
	if t_repo <= 0.0 and repos.size() < MAX_REPOS:
		_nueva_repo()
		t_repo = rng.randf_range(25.0, 45.0)
	_pickers(0.5)
	_revisar_repos()
	_revisar_ubics()
	_companeros()
	_limpiar_marcadores()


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
#  Reposición: del pulmón (arriba) al picking (A, abajo)
# ======================================================================

func _ocupado_por_tarea(code: String) -> bool:
	for r in repos:
		if r["destino"] == code or r["origen"] == code:
			return true
	return false


func _nueva_repo() -> void:
	# Ubicaciones de picking vacías que tengan pulmón arriba (primero las que vaciaron los pickers)
	var orden: Array = sin_stock.duplicate()
	var resto: Array = []
	for code in slots:
		if slots[code]["nivel"] == 0 and not orden.has(code):
			resto.append(code)
	resto.shuffle()
	orden.append_array(resto)
	for code in orden:
		if _ocupado_por_tarea(code) or ocupante(code) != null:
			continue
		var s: Dictionary = slots[code]
		if s.has("reservado_por"):
			continue
		for nv in [1, 2, 3]:
			var arriba := _code(s["fila"], s["bahia"], nv)
			var pa := ocupante(arriba)
			if pa and not pa.has_meta("reservado"):
				sin_stock.erase(code)
				pa.set_meta("reservado", "repo")
				s["reservado_por"] = "repo"
				var r := {"destino": code, "origen": arriba, "sku": s["sku"], "t": 0.0, "atrasado": false, "pal": pa, "quien": null}
				repos.append(r)
				_marcador(arriba, "BAJAR\n%s" % arriba, m_marcador_azul, pa)
				_marcador(code, "REPONER\n%s" % code, m_marcador, null)
				_toast("REPOSICIÓN: sin %s en %s. Bajá el pulmón de %s" % [s["producto"], code, arriba], Color(0.94, 0.72, 0.29))
				return


func _revisar_repos() -> void:
	for r in repos.duplicate():
		var pa = r["pal"]
		if pa == null or not is_instance_valid(pa):
			_cerrar_repo(r)
			continue
		if r["quien"] == null and not r["atrasado"] and r["t"] > LIMITE_REPO:
			r["atrasado"] = true
			_sumar(-2.0, "Pickers esperando en %s" % r["destino"])
		var p := ocupante(r["destino"])
		if p == null:
			continue
		if str(p.get_meta("sku", "")) != r["sku"]:
			if cooldown <= 0.0 and r["quien"] == null:
				cooldown = 5.0
				_toast("Ese palet no es de %s: va el pulmón del mismo módulo" % r["destino"], Color(0.95, 0.45, 0.35))
			continue
		_a_picking(p)
		if r["quien"] == null:
			_sumar(3.0 if r["atrasado"] else 5.0, "Reposición %s" % r["destino"])
		else:
			_toast("%s repuso %s" % [r["quien"].nombre, r["destino"]], Color(0.8, 0.85, 0.95))
		_cerrar_repo(r)


func _cerrar_repo(r: Dictionary) -> void:
	var pa = r["pal"]
	if pa != null and is_instance_valid(pa) and str(pa.get_meta("reservado", "")) == "repo":
		pa.remove_meta("reservado")
	(slots[r["destino"]] as Dictionary).erase("reservado_por")
	_quitar_marcadores(r["destino"])
	_quitar_marcadores(r["origen"])
	repos.erase(r)


# Un palet que llega al nivel A pasa a ser de picking
func _a_picking(p: StaticBody3D) -> void:
	p.remove_meta("reservado")
	var st := rng.randi_range(18, 36)
	p.set_meta("stock", st)
	p.set_meta("stock_max", st)
	_actualizar_carga(p)


# Los pickers van sacando cajas del nivel A; el palet vacío se lo llevan ellos
func _pickers(dt: float) -> void:
	t_pickers -= dt
	if t_pickers > 0.0:
		return
	t_pickers = rng.randf_range(4.0, 7.0)
	var lista: Array = []
	for code in slots:
		if slots[code]["nivel"] != 0:
			continue
		var p := ocupante(code)
		if p and not p.has_meta("reservado") and not p.has_meta("pedido_cajas") and int(p.get_meta("stock", 0)) > 0:
			lista.append([code, p])
	if lista.is_empty():
		return
	var c: Array = lista[rng.randi_range(0, lista.size() - 1)]
	sacar_cajas(c[0], rng.randi_range(1, 3))


# Saca cajas de la ubicación A (pickers o pedidos). Devuelve cuántas sacó.
func sacar_cajas(code: String, n: int) -> int:
	var p := ocupante(code)
	if p == null:
		return 0
	var st := int(p.get_meta("stock", 0))
	var k := mini(n, st)
	st -= k
	p.set_meta("stock", st)
	if st <= 0:
		_vaciar(p, code)
	else:
		_actualizar_carga(p)
	return k


func _vaciar(p: StaticBody3D, code: String) -> void:
	p.set_meta("vacio", true)
	var carga: Node3D = p.get_meta("malla_carga", null)
	if carga:
		carga.visible = false
	for c in p.get_children():
		if c is Label3D:
			c.queue_free()
	_alto(p, 0.14)
	_rotulo_palet(p, "VACÍO", Color(0.9, 0.3, 0.25))
	if not sin_stock.has(code):
		sin_stock.append(code)
	# El picker se lleva el palet vacío con la carretilla
	get_tree().create_timer(3.0).timeout.connect(func():
		if is_instance_valid(p) and p.get_parent() == main:
			p.queue_free())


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


# ======================================================================
#  Ubicación: del canal de recepción a una posición ALTA
# ======================================================================

# Lo llama Tareas.gd cuando recepcionás un palet en el canal.
func asignar_ubicacion(p: StaticBody3D) -> String:
	var libres: Array = []
	for code in slots:
		var s: Dictionary = slots[code]
		if s["nivel"] < 2 or s.has("reservado_por"):
			continue
		if ocupante(code) == null:
			libres.append(code)
	if libres.is_empty():
		return ""
	var dest: String = libres[rng.randi_range(0, libres.size() - 1)]
	var s: Dictionary = slots[dest]
	s["reservado_por"] = "ubic"
	p.set_meta("reservado", "ubic")
	p.set_meta("sku", s["sku"])
	p.set_meta("producto", s["producto"])
	var u := {"pal": p, "destino": dest, "t": 0.0, "atrasado": false, "quien": null}
	ubics.append(u)
	_rotulo_palet(p, "UBICAR\n→ %s" % dest, Color(0.15, 0.25, 0.6))
	_marcador(dest, "UBICAR\n%s" % dest, m_marcador, null)
	return dest


func _revisar_ubics() -> void:
	for u in ubics.duplicate():
		var p = u["pal"]
		if p == null or not is_instance_valid(p):
			_cerrar_ubic(u)
			continue
		if u["quien"] == null and not u["atrasado"] and u["t"] > LIMITE_UBIC:
			u["atrasado"] = true
			_sumar(-2.0, "Palet olvidado en el canal")
		var code := slot_de(p)
		if code == "":
			continue
		if code != u["destino"]:
			if cooldown <= 0.0 and u["quien"] == null:
				cooldown = 5.0
				_toast("Ubicación equivocada: ese palet va en %s" % u["destino"], Color(0.95, 0.45, 0.35))
			continue
		p.remove_meta("reservado")
		for c in p.get_children():
			if c is Label3D:
				c.queue_free()
		if u["quien"] == null:
			_sumar(3.0 if u["atrasado"] else 5.0, "Palet ubicado en %s" % code)
		else:
			_toast("%s ubicó un palet en %s" % [u["quien"].nombre, code], Color(0.8, 0.85, 0.95))
		_cerrar_ubic(u)


func _cerrar_ubic(u: Dictionary) -> void:
	(slots[u["destino"]] as Dictionary).erase("reservado_por")
	_quitar_marcadores(u["destino"])
	ubics.erase(u)


# ======================================================================
#  Para los pedidos (lo llama Tareas.gd)
# ======================================================================

# Palets completos para un pedido: salen del nivel A (el picker los saca con
# la carretilla y los carga en el camión).
func reservar_para_pedido(id: int, n: int) -> Array:
	var res: Array = []
	if not listo:
		return res
	var cands: Array = []
	for code in slots:
		if slots[code]["nivel"] != 0 or _ocupado_por_tarea(code):
			continue
		var p := ocupante(code)
		if p and not p.has_meta("reservado") and not p.has_meta("pedido_cajas") and int(p.get_meta("stock", 0)) >= 8:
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
		p.remove_meta("stock")
		for l in p.get_children():
			if l is Label3D:
				l.queue_free()
		_rotulo_palet(p, "PED %04d\n%s" % [id, c[0]], Color(0.75, 0.1, 0.08))
		_marcador(c[0], "PED %04d\n%s" % [id, c[0]], m_marcador_azul, p)
		if not sin_stock.has(c[0]):
			sin_stock.append(c[0])
		res.append({"pal": p, "loc": c[0]})
	return res


# Ubicaciones A con stock para sacar cajas sueltas de un pedido
func ubicaciones_picking(n: int, minimo: int) -> Array:
	var res: Array = []
	for code in slots:
		if slots[code]["nivel"] != 0 or _ocupado_por_tarea(code):
			continue
		var p := ocupante(code)
		if p and not p.has_meta("reservado") and not p.has_meta("pedido_cajas") and int(p.get_meta("stock", 0)) >= minimo:
			res.append(code)
	res.shuffle()
	return res.slice(0, n)


# Punto en el pasillo frente a una ubicación (para el picking a pie)
func frente_de(code: String) -> Vector3:
	var s: Dictionary = slots[code]
	var f: Dictionary = FILAS[s["fila"]]
	return Vector3(float(s["cara"]) + int(f["dir"]) * 0.05, 0.0, (s["pos"] as Vector3).z)


func dir_de(code: String) -> int:
	return int(FILAS[slots[code]["fila"]]["dir"])


func lineas_hud() -> Array[String]:
	var l: Array[String] = []
	for r in repos:
		var quien := "" if r["quien"] == null else "  (%s)" % r["quien"].nombre
		l.append("REPONER %s ← %s  %s%s" % [r["destino"], r["origen"], _reloj(r["t"], LIMITE_REPO), quien])
	for u in ubics:
		var quien := "" if u["quien"] == null else "  (%s)" % u["quien"].nombre
		l.append("UBICAR canal → %s  %s%s" % [u["destino"], _reloj(u["t"], LIMITE_UBIC), quien])
	return l


# ======================================================================
#  Compañeros elevadoristas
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


# Si una tarea queda esperando, la agarra un compañero libre
func _companeros() -> void:
	var libre: Node = null
	for e in elevadoristas:
		if e.libre():
			libre = e
			break
	if libre == null:
		return
	for u in ubics:
		var p = u["pal"]
		if u["quien"] == null and u["t"] > ESPERA_COMPANERO and is_instance_valid(p) and p.get_parent() == main and _en_canal(p) >= 0:
			u["quien"] = libre
			libre.asignar({"pal": p, "desde": {"canal": _en_canal(p)}, "dest": u["destino"]})
			_toast("%s va a ubicar un palet del canal" % libre.nombre, Color(0.8, 0.85, 0.95))
			return
	for r in repos:
		var pa = r["pal"]
		if r["quien"] == null and r["t"] > ESPERA_COMPANERO * 0.8 and is_instance_valid(pa) and slot_de(pa) == r["origen"] and ocupante(r["destino"]) == null:
			r["quien"] = libre
			libre.asignar({"pal": pa, "desde": {"slot": r["origen"]}, "dest": r["destino"]})
			_toast("%s va a bajar el pulmón de %s" % [libre.nombre, r["origen"]], Color(0.8, 0.85, 0.95))
			return


# Índice del lugar del canal donde está el palet (-1 si no está en el canal)
func _en_canal(p: Node3D) -> int:
	if tareas == null or not tareas.has_method("lugar_canal"):
		return -1
	return int(tareas.call("lugar_canal", p.global_position))


func tomar_corredor(e: Node) -> bool:
	if corredor == null or corredor == e or not is_instance_valid(corredor):
		corredor = e
		return true
	return false


func soltar_corredor(e: Node) -> void:
	if corredor == e:
		corredor = null


# Un compañero deja el palet en su lugar
func estibar(p: Node3D, dest: String) -> void:
	var s: Dictionary = slots[dest]
	p.reparent(main)
	p.global_position = s["pos"]
	p.global_rotation = Vector3(0.0, PI / 2.0, 0.0)
	(p as CollisionObject3D).collision_layer = 1


# Un palet se cayó del rack (fisica/PaletTemporal.gd): ya no es de ninguna
# ubicación (salió del grupo "palets"). Queda en el piso como objeto con física.
func palet_caido(code: String, _rb: Node3D, cajas: int) -> void:
	var donde := (" de " + code) if code != "" else ""
	var txt := "¡Se cayó un palet%s!" % donde
	if cajas > 0:
		txt += " %d cajas al piso" % cajas
	_toast(txt, Color(0.95, 0.4, 0.3))
	_sumar(-3.0, "Palet caído")


func trabajo_perdido(e: Node, t: Dictionary) -> void:
	soltar_corredor(e)
	for u in ubics:
		if u["quien"] == e:
			u["quien"] = null
	for r in repos:
		if r["quien"] == e:
			r["quien"] = null


func trabajo_terminado(e: Node) -> void:
	soltar_corredor(e)


# Rutas por el depósito. Red de pasillos: cabecera sur de la nave, pasillos
# N1..N5, paso 1 y pasillo 1 del depósito viejo (donde está el canal).
func ruta_elevador(e: Node3D, t: Dictionary) -> Array:
	var r: Array = []
	var c: Vector3 = e.position
	c = _salir_de_casa(e, r, c)
	var desde: Dictionary = t["desde"]
	if desde.has("canal"):
		var z: float = tareas.call("z_canal", int(desde["canal"]))
		c = _a_pasillo1(r, c, z)
		var cx: float = tareas.get("CANAL_X")
		r.append({"yaw": PI / 2.0})                       # mira al oeste, al canal
		r.append({"p": Vector3(cx + 1.55, 0, z)})
		r.append({"tomar": true})
		r.append({"h": 0.12})
		r.append({"p": Vector3(0.0, 0, z), "rev": true})
		c = Vector3(0.0, 0, z)
		c = _de_pasillo1(r, c)
	else:
		c = _a_ubicacion(r, c, desde["slot"], true)
	c = _a_ubicacion(r, c, t["dest"], false)
	r.append_array(_tramo_casa(e, c))
	return r


func _salir_de_casa(e: Node3D, r: Array, c: Vector3) -> Vector3:
	var casa: Vector3 = e.get("casa")
	if absf(c.x - casa.x) < 0.5 and absf(c.z - casa.z) < 0.5:
		r.append({"p": Vector3(casa.x - 2.0, 0, casa.z)})
		var zc := Y_NORTE if casa.z < -50.0 else Y_SUR
		r.append({"p": Vector3(casa.x - 2.0, 0, zc)})
		return Vector3(casa.x - 2.0, 0, zc)
	return c


# Lleva hasta la cabecera (norte o sur) del pasillo donde estás
func _a_cabecera(r: Array, c: Vector3, z_cab: float) -> Vector3:
	if absf(c.z - z_cab) > 0.05:
		r.append({"p": Vector3(c.x, 0, z_cab)})
	return Vector3(c.x, 0, z_cab)


func _a_pasillo1(r: Array, c: Vector3, z: float) -> Vector3:
	if c.z < Y_SUR - 0.5 and c.z > Y_NORTE - 3.0:
		pass
	if c.z <= Y_NORTE + 0.1:
		# Desde la cabecera norte bajamos por el pasillo N3
		r.append({"p": Vector3(PASILLOS_X[2], 0, Y_NORTE)})
		r.append({"p": Vector3(PASILLOS_X[2], 0, Y_SUR)})
		c = Vector3(PASILLOS_X[2], 0, Y_SUR)
	c = _a_cabecera(r, c, Y_SUR)
	r.append({"p": Vector3(PASILLOS_X[0], 0, Y_SUR)})
	r.append({"lock": true})
	r.append({"p": Vector3(PASILLOS_X[0], 0, -30.9)})
	r.append({"p": Vector3(0.0, 0, -29.2)})
	r.append({"p": Vector3(0.0, 0, z)})
	return Vector3(0.0, 0, z)


func _de_pasillo1(r: Array, c: Vector3) -> Vector3:
	r.append({"p": Vector3(0.0, 0, -29.2)})
	r.append({"p": Vector3(PASILLOS_X[0], 0, -30.9)})
	r.append({"p": Vector3(PASILLOS_X[0], 0, Y_SUR)})
	r.append({"unlock": true})
	return Vector3(PASILLOS_X[0], 0, Y_SUR)


# Va a una ubicación, toma (tomar=true) o deja el palet, y vuelve a la cabecera
func _a_ubicacion(r: Array, c: Vector3, code: String, tomar: bool) -> Vector3:
	var s: Dictionary = slots[code]
	var f: Dictionary = FILAS[s["fila"]]
	var dir: int = f["dir"]
	var ax: float = PASILLOS_X[int(f["p"]) - 1]
	var pos: Vector3 = s["pos"]
	if absf(c.x - ax) > 0.05:
		var zc := Y_NORTE if c.z < (Y_SUR + Y_NORTE) / 2.0 else Y_SUR
		c = _a_cabecera(r, c, zc)
		r.append({"p": Vector3(ax, 0, zc)})
	r.append({"p": Vector3(ax, 0, pos.z)})
	r.append({"yaw": dir * PI / 2.0})
	if tomar:
		r.append({"h": maxf(0.0, pos.y - 0.05)})
		r.append({"p": Vector3(pos.x + dir * 1.55, 0, pos.z)})
		r.append({"tomar": true})
		r.append({"h": pos.y + 0.1})
		r.append({"p": Vector3(ax, 0, pos.z), "rev": true})
		r.append({"h": 0.12})
	else:
		r.append({"h": pos.y + 0.03})
		r.append({"p": Vector3(pos.x + dir * 1.55, 0, pos.z)})
		r.append({"dejar": true})
		r.append({"p": Vector3(ax, 0, pos.z), "rev": true})
		r.append({"h": 0.0})
	return Vector3(ax, 0, pos.z)


func ruta_a_casa(e: Node3D) -> Array:
	var r: Array = []
	if float(e.get("altura")) > 0.0:
		r.append({"h": 0.0})
	var c: Vector3 = e.position
	if c.z > -30.5:
		r.append({"p": Vector3(0.0, 0, c.z)})
		c = _de_pasillo1(r, Vector3(0.0, 0, c.z))
	r.append({"unlock": true})
	r.append_array(_tramo_casa(e, c))
	return r


func _tramo_casa(e: Node3D, c: Vector3) -> Array:
	var r: Array = []
	var casa: Vector3 = e.get("casa")
	var zc := Y_NORTE if casa.z < -50.0 else Y_SUR
	if c.z < Y_SUR - 0.5 and c.z > Y_NORTE + 0.5:
		r.append({"p": Vector3(c.x, 0, zc)})
	elif absf(c.z - zc) > 0.5:
		# Está en la otra cabecera: cruza por su pasillo
		r.append({"p": Vector3(c.x, 0, zc)})
	r.append({"p": Vector3(casa.x - 2.0, 0, zc)})
	r.append({"p": Vector3(casa.x - 2.0, 0, casa.z)})
	r.append({"p": casa})
	r.append({"yaw": float(e.get("casa_yaw"))})
	r.append({"fin": true})
	return r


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
	if p.has_meta("en_prueba"):
		return ""        # recién apoyado: la física todavía decide si queda (fisica/PaletTemporal.gd)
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
		# Largueros naranjas en B, C y D. Física (Hark): SIN piso de malla, el
		# palet se apoya solo en los dos largueros (adelante y atrás). Bien
		# puesto queda; muy adentro / muy afuera (más de ~11 cm) se cae.
		# La colisión de cada larguero tiene el escalón de apoyo (APOYO_VIGA).
		for nv in range(1, NIVELES.size()):
			var y: float = NIVELES[nv]
			for k in 2:
				var borde: float = cara if k == 0 else atras
				var hacia: float = -dir if k == 0 else dir      # hacia adentro del rack
				_caja(self, Vector3(borde + hacia * 0.03, y - 0.07, zc), Vector3(0.06, 0.14, largo), m_viga)
				_caja(self, Vector3(borde + hacia * (0.06 + APOYO_VIGA / 2.0), y - 0.012, zc), Vector3(APOYO_VIGA, 0.024, largo), m_viga)   # escalón
				_col(cuerpo, Vector3(borde + hacia * (0.06 + APOYO_VIGA) / 2.0, y - 0.07, zc), Vector3(0.06 + APOYO_VIGA, 0.14, largo))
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
	# Física (fisica/PaletTemporal.gd): cartón = cajas sueltas; film / bidones = un bloque
	p.set_meta("carga_tipo", ["suelta", "suelta", "bloque", "bidones"][tipo % 4])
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
