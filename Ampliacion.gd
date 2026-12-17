extends Node3D
# Amplía el depósito hacia la derecha (este): 2 pasillos más con racks,
# palets que se mueven con el montacargas (tecla G) y una senda peatonal.

const LARGO := 30.0
const ALTO := 4.0
const X0 := 3.5      # hasta acá llegaba el depósito original
const X1 := 13.7     # nueva pared del fondo (este)

var rng := RandomNumberGenerator.new()
var mc: CharacterBody3D          # el montacargas
var carga: StaticBody3D = null   # palet que llevás en las horquillas
var aviso: Label
var n_palet := 0

var mat_piso: StandardMaterial3D
var mat_pared: StandardMaterial3D
var mat_techo: StandardMaterial3D
var mat_poste: StandardMaterial3D
var mat_tabla: StandardMaterial3D
var mat_carton_a: StandardMaterial3D
var mat_carton_b: StandardMaterial3D
var mat_madera: StandardMaterial3D
var mat_lampara: StandardMaterial3D
var mat_verde: StandardMaterial3D
var mat_blanco: StandardMaterial3D


func _ready() -> void:
	rng.seed = 9137
	_materiales()
	_hall()
	_racks()
	_luces()
	_senda()
	_carteles()
	_palets()
	_crear_aviso()
	# Esperamos un cuadro para que main.gd y el montacargas ya existan
	await get_tree().process_frame
	_limpiar_original()
	mc = get_parent().get_node("Montacargas")


func _process(_delta: float) -> void:
	if mc == null:
		return
	var conduciendo: bool = mc.get("conduciendo")
	if not conduciendo:
		aviso.visible = false
		return
	if carga:
		aviso.visible = true
		aviso.text = "[G] soltar palet"
	elif _palet_cercano() != null:
		aviso.visible = true
		aviso.text = "[G] agarrar palet"
	else:
		aviso.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if mc == null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_G:
		var conduciendo: bool = mc.get("conduciendo")
		if not conduciendo:
			return
		if carga:
			_soltar()
		else:
			var p := _palet_cercano()
			if p:
				_agarrar(p)


# ---------- Agarrar / soltar palets ----------

func _palet_cercano() -> StaticBody3D:
	var mejor: StaticBody3D = null
	var mejor_d := 99.0
	var alt: float = mc.get("altura")
	for p: StaticBody3D in get_tree().get_nodes_in_group("palets"):
		if p == carga:
			continue
		var l: Vector3 = mc.to_local(p.global_position)
		# Tiene que estar adelante, entre las horquillas y a la altura de las horquillas
		if absf(l.x) < 0.7 and l.z < -0.9 and l.z > -2.6 and absf(l.y - alt) < 0.3:
			var d := absf(l.x) + absf(l.z + 1.5)
			if d < mejor_d:
				mejor_d = d
				mejor = p
	return mejor


func _agarrar(p: StaticBody3D) -> void:
	carga = p
	mc.add_collision_exception_with(p)
	var carro: Node3D = mc.get("carro")
	p.reparent(carro)
	p.position = Vector3(0.0, 0.07, -0.5)
	p.rotation = Vector3.ZERO
	# Hacemos más larga la colisión del montacargas, así el palet no atraviesa paredes
	var col: CollisionShape3D = mc.get_child(0)
	(col.shape as BoxShape3D).size = Vector3(1.3, 1.0, 3.65)
	col.position = Vector3(0.0, 0.5, -0.225)


func _soltar() -> void:
	var p := carga
	carga = null
	p.reparent(mc.get_parent())
	mc.remove_collision_exception_with(p)
	# Lo bajamos hasta que se apoye en el piso o arriba de otro palet
	var desde := p.global_position + Vector3(0.0, 0.1, 0.0)
	var q := PhysicsRayQueryParameters3D.create(desde, desde + Vector3(0.0, -8.0, 0.0))
	q.exclude = [p.get_rid(), mc.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		p.global_position.y = hit.position.y
	var col: CollisionShape3D = mc.get_child(0)
	(col.shape as BoxShape3D).size = Vector3(1.1, 1.0, 3.3)
	col.position = Vector3(0.0, 0.5, -0.05)


# ---------- Quitar lo viejo que molesta ----------

func _limpiar_original() -> void:
	for c in get_parent().get_children():
		# La pared derecha del pasillo original (ahora es un hueco hacia la ampliación)
		if c is CSGBox3D and absf(c.position.x - 3.6) < 0.05 and absf(c.size.z - LARGO) < 0.05:
			c.queue_free()
		# El pallet fijo viejo (estorbaba la senda peatonal)
		elif c is Node3D and not c is CSGShape3D and c.position.distance_to(Vector3(0.6, 0.0, -12.5)) < 0.01:
			c.queue_free()


# ---------- Materiales y helpers ----------

func _mat(color: Color, rugosidad := 0.9) -> StandardMaterial3D:
	var mt := StandardMaterial3D.new()
	mt.albedo_color = color
	mt.roughness = rugosidad
	return mt


func _materiales() -> void:
	mat_piso = _mat(Color(0.30, 0.30, 0.31))
	mat_pared = _mat(Color(0.42, 0.44, 0.46))
	mat_techo = _mat(Color(0.20, 0.21, 0.23))
	mat_poste = _mat(Color(0.85, 0.50, 0.15), 0.6)
	mat_tabla = _mat(Color(0.18, 0.36, 0.65), 0.6)
	mat_carton_a = _mat(Color(0.72, 0.54, 0.35))
	mat_carton_b = _mat(Color(0.60, 0.44, 0.28))
	mat_madera = _mat(Color(0.45, 0.32, 0.18))
	mat_verde = _mat(Color(0.10, 0.45, 0.22), 0.8)
	mat_blanco = _mat(Color(0.85, 0.85, 0.82))
	mat_lampara = _mat(Color(0.95, 0.93, 0.78))
	mat_lampara.emission_enabled = true
	mat_lampara.emission = Color(0.95, 0.93, 0.78)
	mat_lampara.emission_energy_multiplier = 3.0


func _csg(pos: Vector3, tam: Vector3, mat: Material) -> void:
	var b := CSGBox3D.new()
	b.size = tam
	b.position = pos
	b.material = mat
	b.use_collision = true
	add_child(b)


func _caja(padre: Node3D, pos: Vector3, tam: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)


func _cartel(texto: String, pos: Vector3, color: Color) -> void:
	var l := Label3D.new()
	l.text = texto
	l.font_size = 64
	l.pixel_size = 0.006
	l.modulate = color
	l.position = pos
	add_child(l)


# ---------- El galpón nuevo ----------

func _hall() -> void:
	var cx := (X0 + X1) / 2.0
	var ancho := X1 - X0
	_csg(Vector3(cx, -0.1, -15.0), Vector3(ancho, 0.2, LARGO), mat_piso)                      # piso
	_csg(Vector3(cx, ALTO + 0.1, -15.0), Vector3(ancho, 0.2, LARGO), mat_techo)               # techo
	_csg(Vector3(X1 + 0.1, ALTO / 2.0, -15.0), Vector3(0.2, ALTO, LARGO + 0.4), mat_pared)    # pared este
	_csg(Vector3(cx, ALTO / 2.0, 0.1), Vector3(ancho + 0.2, ALTO, 0.2), mat_pared)            # pared de atrás
	_csg(Vector3(cx, ALTO / 2.0, -LARGO - 0.1), Vector3(ancho + 0.2, ALTO, 0.2), mat_pared)   # pared del fondo


func _racks() -> void:
	var z := -3.0
	var i := 0
	while z > -LARGO + 2.0:
		if i != 4:   # hueco para la senda peatonal
			_estante(Vector3(8.0, 0.0, z))
			_estante(Vector3(13.0, 0.0, z))
		z -= 2.6
		i += 1


func _estante(centro: Vector3) -> void:
	var raiz := Node3D.new()
	raiz.position = centro
	add_child(raiz)

	var cuerpo := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.0, 3.2, 2.4)
	cs.shape = bs
	cs.position.y = 1.6
	cuerpo.add_child(cs)
	raiz.add_child(cuerpo)

	for sx in [-0.46, 0.46]:
		for sz in [-1.16, 1.16]:
			_caja(raiz, Vector3(sx, 1.6, sz), Vector3(0.08, 3.2, 0.08), mat_poste)

	for y in [0.3, 1.3, 2.3]:
		_caja(raiz, Vector3(0, y, 0), Vector3(1.0, 0.06, 2.4), mat_tabla)
		var zc := -1.0
		while zc < 0.9:
			var ancho := rng.randf_range(0.45, 0.8)
			var alto := rng.randf_range(0.3, 0.7)
			var fondo := rng.randf_range(0.5, 0.85)
			if zc + ancho > 1.15:
				ancho = 1.15 - zc
			if ancho < 0.2:
				break
			if rng.randf() < 0.8:
				var mat := mat_carton_a if rng.randf() < 0.5 else mat_carton_b
				_caja(raiz, Vector3(0, y + 0.03 + alto / 2.0, zc + ancho / 2.0), Vector3(fondo, alto, ancho), mat)
			zc += ancho + 0.1


func _luces() -> void:
	# Sin sombras para no hacer lento el juego (podés probar con true)
	for x in [5.5, 10.5]:
		var z := -2.0
		while z > -LARGO:
			_caja(self, Vector3(x, ALTO - 0.05, z), Vector3(0.3, 0.08, 1.4), mat_lampara)
			var luz := OmniLight3D.new()
			luz.position = Vector3(x, ALTO - 0.6, z)
			luz.omni_range = 8.0
			luz.light_energy = 1.4
			luz.light_color = Color(1.0, 0.95, 0.8)
			luz.shadow_enabled = false
			add_child(luz)
			z -= 6.0


# ---------- Senda peatonal (cruza los 3 pasillos, en z = -13.4) ----------

func _senda() -> void:
	_caja(self, Vector3(5.1, 0.006, -13.4), Vector3(17.0, 0.012, 2.0), mat_verde)
	for dz in [-0.95, 0.95]:
		_caja(self, Vector3(5.1, 0.011, -13.4 + dz), Vector3(17.0, 0.02, 0.1), mat_blanco)
	var x := -2.9
	while x < 13.4:
		_caja(self, Vector3(x, 0.011, -13.4), Vector3(0.45, 0.02, 1.7), mat_blanco)
		x += 0.9


func _carteles() -> void:
	var xs := [0.0, 5.5, 10.5]
	for i in 3:
		_cartel("PASILLO %d" % (i + 1), Vector3(xs[i], 3.3, -3.2), Color(0.94, 0.72, 0.29))
		_cartel("SENDA PEATONAL", Vector3(xs[i], 3.0, -13.4), Color(0.3, 0.9, 0.45))


# ---------- Palets con mercadería ----------

# pos = centro de la base del palet. "capas" = cuántas filas de cajas lleva (cada una mide 0.3).
func _palet(pos: Vector3, giro: float, capas: int) -> void:
	var p := StaticBody3D.new()
	p.position = pos
	p.rotation_degrees.y = giro
	p.add_to_group("palets")
	add_child(p)

	# Base de madera
	_caja(p, Vector3(0, 0.13, 0), Vector3(1.2, 0.04, 1.0), mat_madera)
	for sx in [-0.5, 0.0, 0.5]:
		_caja(p, Vector3(sx, 0.055, 0), Vector3(0.1, 0.11, 1.0), mat_madera)

	# Cajas apiladas (4 por capa)
	var y := 0.15
	for _i in capas:
		for sx in [-0.3, 0.3]:
			for sz in [-0.24, 0.24]:
				var mat := mat_carton_a if rng.randf() < 0.5 else mat_carton_b
				_caja(p, Vector3(sx, y + 0.15, sz), Vector3(0.56, 0.29, 0.46), mat)
		y += 0.3

	# Colisión de todo el palet
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.2, y, 1.0)
	cs.shape = bs
	cs.position.y = y / 2.0
	p.add_child(cs)

	# Etiqueta con el número de palet
	n_palet += 1
	var l := Label3D.new()
	l.text = "P-%04d" % (1000 + n_palet)
	l.font_size = 32
	l.pixel_size = 0.003
	l.modulate = Color(0.10, 0.07, 0.04)
	l.position = Vector3(0, 0.3, 0.485)
	p.add_child(l)


func _palets() -> void:
	# Pasillo 1 (el original)
	_palet(Vector3(1.6, 0.0, -6.0), 0.0, 2)
	_palet(Vector3(1.6, 0.0, -9.0), 180.0, 3)
	_palet(Vector3(1.6, 0.0, -18.0), 0.0, 2)
	_palet(Vector3(1.6, 0.0, -22.0), 0.0, 2)
	_palet(Vector3(1.6, 0.75, -22.0), 0.0, 2)    # apilado arriba del anterior
	_palet(Vector3(1.6, 0.0, -26.0), 180.0, 2)
	# Pasillo 2
	_palet(Vector3(4.3, 0.0, -5.0), 0.0, 3)
	_palet(Vector3(4.3, 0.0, -8.0), 180.0, 2)
	_palet(Vector3(4.3, 0.0, -17.0), 0.0, 2)
	_palet(Vector3(4.3, 0.0, -20.0), 0.0, 3)
	_palet(Vector3(6.7, 0.0, -23.0), 180.0, 2)
	_palet(Vector3(6.7, 0.0, -26.0), 0.0, 2)
	_palet(Vector3(6.7, 0.75, -26.0), 0.0, 2)    # apilado
	# Pasillo 3
	_palet(Vector3(9.3, 0.0, -6.0), 0.0, 2)
	_palet(Vector3(9.3, 0.0, -9.0), 180.0, 3)
	_palet(Vector3(9.3, 0.0, -18.0), 0.0, 2)
	_palet(Vector3(9.3, 0.0, -21.0), 180.0, 2)
	_palet(Vector3(11.7, 0.0, -24.0), 0.0, 3)
	_palet(Vector3(11.7, 0.0, -27.0), 180.0, 2)


func _crear_aviso() -> void:
	var capa := CanvasLayer.new()
	capa.layer = 2
	add_child(capa)
	aviso = Label.new()
	aviso.add_theme_font_size_override("font_size", 22)
	aviso.add_theme_color_override("font_color", Color(0.94, 0.72, 0.29))
	aviso.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	aviso.offset_left = -330
	aviso.offset_right = 330
	aviso.offset_top = -210
	aviso.offset_bottom = -170
	aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aviso.visible = false
	capa.add_child(aviso)
