extends Node3D
# Exterior del depósito: explanada de hormigón, fachada de la oficina con su
# puerta de entrada, techito, estacionamiento cubierto, contenedor, generador,
# pallets apilados y el cerco del predio. Ahí arranca el jugador (de noche).
#
# Vista desde arriba (x hacia la derecha, z hacia abajo = más negativo):
#
#     cerco ----------------------------------+
#     |   estacionamiento      explanada       |
#     |   cubierto                 (inicio)    |  <- cerco este
#     |                                 |  hall (pared de chapa)
#     |   contenedor      pallets    [ENTRADA]---+
#     |                          pared de la oficina (fachada)
#     +--------+  oficina (se entra por la puerta de la fachada)

const X_PUERTA := -8.4        # centro de la puerta de entrada
const X_VENTANA := -9.9       # centro de la ventana
const Z_FACHADA := -11.1      # eje de la pared norte de la oficina
const H_OFICINA := 3.0

var rng := RandomNumberGenerator.new()

var mat_hormigon: StandardMaterial3D
var mat_junta: StandardMaterial3D
var mat_mancha: StandardMaterial3D
var mat_pasto: StandardMaterial3D
var mat_fachada: StandardMaterial3D
var mat_marco: StandardMaterial3D
var mat_ladrillo: StandardMaterial3D
var mat_techito: StandardMaterial3D
var mat_chapa: StandardMaterial3D
var mat_chapa_osc: StandardMaterial3D
var mat_zocalo: StandardMaterial3D
var mat_costilla: StandardMaterial3D
var mat_linea: StandardMaterial3D
var mat_blanco: StandardMaterial3D
var mat_negro: StandardMaterial3D
var mat_azul: StandardMaterial3D
var mat_rojo: StandardMaterial3D
var mat_amarillo: StandardMaterial3D
var mat_contenedor: StandardMaterial3D
var mat_madera: StandardMaterial3D
var mat_madera_osc: StandardMaterial3D
var mat_naranja: StandardMaterial3D
var mat_alambre: StandardMaterial3D
var mat_malla: StandardMaterial3D
var mat_lampara: StandardMaterial3D


func _ready() -> void:
	rng.seed = 5521
	_materiales()
	_suelo()
	_cerco()
	_fachada()
	_pared_deposito()
	_estacionamiento()
	_objetos()
	_luces()


# ---------- Materiales y helpers ----------

func _mat(color: Color, rugosidad := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rugosidad
	return m


func _materiales() -> void:
	mat_hormigon = _mat(Color(0.55, 0.55, 0.53), 0.95)
	mat_junta = _mat(Color(0.38, 0.38, 0.36), 0.95)
	mat_mancha = _mat(Color(0.42, 0.42, 0.40), 0.95)
	mat_pasto = _mat(Color(0.12, 0.17, 0.09), 1.0)
	mat_fachada = _mat(Color(0.45, 0.50, 0.60), 0.8)
	mat_marco = _mat(Color(0.85, 0.86, 0.86), 0.4)
	mat_ladrillo = _mat(Color(0.70, 0.65, 0.55), 0.9)
	mat_techito = _mat(Color(0.12, 0.13, 0.15), 0.6)
	mat_chapa = _mat(Color(0.72, 0.68, 0.58), 0.7)
	mat_chapa_osc = _mat(Color(0.60, 0.56, 0.47), 0.7)
	mat_zocalo = _mat(Color(0.40, 0.45, 0.58), 0.8)
	mat_costilla = _mat(Color(0.60, 0.56, 0.47), 0.7)
	mat_linea = _mat(Color(0.95, 0.80, 0.10), 0.6)
	mat_blanco = _mat(Color(0.88, 0.88, 0.86), 0.5)
	mat_negro = _mat(Color(0.05, 0.05, 0.06), 0.8)
	mat_azul = _mat(Color(0.10, 0.35, 0.70), 0.6)
	mat_rojo = _mat(Color(0.80, 0.12, 0.08), 0.6)
	mat_amarillo = _mat(Color(0.95, 0.75, 0.05), 0.6)
	mat_contenedor = _mat(Color(0.15, 0.30, 0.55), 0.6)
	mat_madera = _mat(Color(0.55, 0.40, 0.25), 0.9)
	mat_madera_osc = _mat(Color(0.45, 0.32, 0.20), 0.9)
	mat_naranja = _mat(Color(0.92, 0.45, 0.08), 0.6)
	mat_alambre = _mat(Color(0.40, 0.40, 0.42), 0.5)
	mat_malla = _mat(Color(0.50, 0.50, 0.52, 0.12), 0.9)
	mat_malla.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_lampara = _mat(Color(1.0, 0.95, 0.8), 0.5)
	mat_lampara.emission_enabled = true
	mat_lampara.emission = Color(1.0, 0.95, 0.8)
	mat_lampara.emission_energy_multiplier = 3.0


func _csg(pos: Vector3, tam: Vector3, mat: Material) -> void:
	var b := CSGBox3D.new()
	b.size = tam
	b.position = pos
	b.material = mat
	b.use_collision = true
	add_child(b)


func _caja(padre: Node3D, pos: Vector3, tam: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)
	return mi


# Caja visual con colisión
func _solido(pos: Vector3, tam: Vector3, mat: Material) -> void:
	var mi := _caja(self, pos, tam, mat)
	var cuerpo := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = tam
	cs.shape = bs
	cuerpo.add_child(cs)
	mi.add_child(cuerpo)


func _cilindro(pos: Vector3, radio_sup: float, radio_inf: float, alto: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radio_sup
	cm.bottom_radius = radio_inf
	cm.height = alto
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


func _rotulo(texto: String, pos: Vector3, color: Color, tam := 32, giro := 0.0) -> void:
	var l := Label3D.new()
	l.text = texto
	l.font_size = tam
	l.pixel_size = 0.004
	l.modulate = color
	l.position = pos
	l.rotation_degrees.y = giro
	add_child(l)


# ---------- Piso y cerco ----------

func _suelo() -> void:
	# Tres losas de hormigón que rodean la oficina (no pisan los pisos de adentro)
	_csg(Vector3(-17.45, -0.1, -6.25), Vector3(13.1, 0.2, 32.5), mat_hormigon)   # oeste
	_csg(Vector3(-9.15, -0.1, -0.5), Vector3(3.5, 0.2, 21.0), mat_hormigon)      # frente de la oficina
	_csg(Vector3(-5.55, -0.1, 1.6), Vector3(3.7, 0.2, 16.8), mat_hormigon)       # al lado del hall
	# Pasto alrededor (sin colisión, queda debajo del piso de todo lo demás)
	_caja(self, Vector3(-10.0, -0.1, -5.0), Vector3(240.0, 0.1, 240.0), mat_pasto)
	# Juntas de dilatación cada 4 m
	var x := -24.0
	while x < -3.7:
		_caja(self, Vector3(x, 0.003, -6.25), Vector3(0.04, 0.006, 32.5), mat_junta)
		x += 4.0
	var z := -20.0
	while z < 10.0:
		_caja(self, Vector3(-13.9, 0.003, z), Vector3(20.3, 0.006, 0.04), mat_junta)
		z += 4.0
	# Manchas de uso
	for _i in 25:
		var px := rng.randf_range(-23.0, -4.5)
		var pz := rng.randf_range(-21.5, 9.0)
		_caja(self, Vector3(px, 0.004, pz), Vector3(rng.randf_range(0.4, 2.0), 0.006, rng.randf_range(0.4, 1.6)), mat_mancha)


func _cerco() -> void:
	_tramo_cerco(Vector2(-24.0, -22.5), Vector2(-24.0, 10.0))     # oeste
	_tramo_cerco(Vector2(-24.0, 10.0), Vector2(-3.7, 10.0))       # norte
	# Este (junto al hall), con un portón abierto de 4 m hacia el patio de camiones
	_tramo_cerco(Vector2(-3.7, 10.0), Vector2(-3.7, 7.0))
	_tramo_cerco(Vector2(-3.7, 3.0), Vector2(-3.7, 0.2))
	_porton_patio(3.0, 7.0)


# Portón corredizo del cerco, abierto (corrido hacia el norte, por afuera)
func _porton_patio(z0: float, z1: float) -> void:
	var x := -3.7
	for z in [z0, z1]:
		_solido(Vector3(x, 1.25, z), Vector3(0.14, 2.5, 0.14), mat_alambre)
	# Hoja corrida, paralela al cerco y del lado de la explanada
	var hoja := Node3D.new()
	hoja.position = Vector3(x + 0.25, 0.0, z1 + 2.0)
	add_child(hoja)
	_caja(hoja, Vector3(0, 0.15, 0), Vector3(0.06, 0.08, 4.0), mat_alambre)
	_caja(hoja, Vector3(0, 2.1, 0), Vector3(0.06, 0.08, 4.0), mat_alambre)
	for dz in [-2.0, 0.0, 2.0]:
		_caja(hoja, Vector3(0, 1.12, dz), Vector3(0.06, 2.0, 0.06), mat_alambre)
	_caja(hoja, Vector3(0, 1.12, 0), Vector3(0.01, 1.95, 4.0), mat_malla)
	# Riel en el piso y cartel
	_caja(self, Vector3(x, 0.01, (z0 + z1) / 2.0), Vector3(0.08, 0.02, z1 - z0), mat_alambre)
	_rotulo("PATIO DE CAMIONES", Vector3(x - 0.1, 2.75, (z0 + z1) / 2.0), Color(0.95, 0.85, 0.3), 40, -90.0)
	_tramo_cerco(Vector2(-24.0, -22.5), Vector2(-10.9, -22.5))    # sur


# a y b son puntos (x, z). Hace una pared invisible + postes y alambres.
func _tramo_cerco(a: Vector2, b: Vector2) -> void:
	var largo := a.distance_to(b)
	var dir := (b - a).normalized()
	var raiz := Node3D.new()
	raiz.position = Vector3((a.x + b.x) / 2.0, 0.0, (a.y + b.y) / 2.0)
	raiz.rotation.y = atan2(dir.x, dir.y)
	add_child(raiz)

	var cuerpo := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.2, 3.0, largo)
	cs.shape = bs
	cs.position.y = 1.5
	cuerpo.add_child(cs)
	raiz.add_child(cuerpo)

	var n := int(ceil(largo / 3.0))
	for i in n + 1:
		_caja(raiz, Vector3(0, 1.1, -largo / 2.0 + largo * i / n), Vector3(0.08, 2.2, 0.08), mat_alambre)
	for y in [0.4, 0.9, 1.4, 1.9, 2.2]:
		_caja(raiz, Vector3(0, y, 0), Vector3(0.015, 0.015, largo), mat_alambre)
	_caja(raiz, Vector3(0, 1.1, 0), Vector3(0.01, 2.2, largo), mat_malla)


# ---------- Fachada de la oficina ----------

# Paneles gris azulado que cubren la cara exterior de la pared norte de la oficina,
# dejando libres el hueco de la puerta y el de la ventana.
func _panel(x0: float, x1: float, y0: float, y1: float) -> void:
	_caja(self, Vector3((x0 + x1) / 2.0, (y0 + y1) / 2.0, Z_FACHADA + 0.115), Vector3(x1 - x0, y1 - y0, 0.03), mat_fachada)


func _marco(x0: float, x1: float, y0: float, y1: float, con_base := true) -> void:
	var g := 0.06
	var z := Z_FACHADA + 0.13
	var cx := (x0 + x1) / 2.0
	var cy := (y0 + y1) / 2.0
	_caja(self, Vector3(cx, y1, z), Vector3(x1 - x0 + g, g, 0.05), mat_marco)
	if con_base:
		_caja(self, Vector3(cx, y0, z), Vector3(x1 - x0 + g, g, 0.05), mat_marco)
	_caja(self, Vector3(x0, cy, z), Vector3(g, y1 - y0, 0.05), mat_marco)
	_caja(self, Vector3(x1, cy, z), Vector3(g, y1 - y0, 0.05), mat_marco)


func _fachada() -> void:
	var h := H_OFICINA
	var zf := Z_FACHADA + 0.13
	# Paneles (ventana: x -10.5 a -9.3, y 0.9 a 2.0 | puerta: x -8.9 a -7.9, hasta y 2.2)
	_panel(-10.9, -10.5, 0.0, h)
	_panel(-10.5, -9.3, 0.0, 0.9)
	_panel(-10.5, -9.3, 2.0, h)
	_panel(-9.3, -8.9, 0.0, h)
	_panel(-8.9, -7.9, 2.2, h)
	_panel(-7.9, -7.4, 0.0, h)
	# Marcos de aluminio
	_marco(-10.5, -9.3, 0.9, 2.0)
	_caja(self, Vector3(X_VENTANA, 1.45, zf), Vector3(0.04, 1.1, 0.05), mat_marco)       # travesaño
	_marco(-8.9, -7.9, 0.0, 2.2, false)
	# Cartel azul "Entrada oficina"
	_caja(self, Vector3(-7.65, 1.55, zf), Vector3(0.32, 0.42, 0.02), mat_azul)
	_rotulo("ENTRADA\nOFICINA", Vector3(-7.65, 1.55, zf + 0.015), Color(0.95, 0.95, 0.95), 20)
	# Aire acondicionado exterior arriba de la ventana
	_caja(self, Vector3(X_VENTANA, 2.5, Z_FACHADA + 0.28), Vector3(0.85, 0.5, 0.3), mat_blanco)
	var ventilador := _cilindro(Vector3(X_VENTANA, 2.5, Z_FACHADA + 0.44), 0.2, 0.2, 0.02, mat_negro)
	ventilador.rotation_degrees.x = 90.0

	# Techito oscuro sobre la entrada, apoyado en un pilar de ladrillo
	_caja(self, Vector3(-8.6, 2.75, Z_FACHADA + 0.85), Vector3(2.4, 0.12, 1.5), mat_techito)
	_solido(Vector3(-7.6, 1.35, Z_FACHADA + 1.45), Vector3(0.3, 2.7, 0.3), mat_ladrillo)
	_caja(self, Vector3(-7.6, 1.7, Z_FACHADA + 1.61), Vector3(0.24, 0.34, 0.02), mat_rojo)
	_rotulo("EXTINTOR", Vector3(-7.6, 1.7, Z_FACHADA + 1.625), Color(0.95, 0.95, 0.95), 16)
	_caja(self, Vector3(X_PUERTA, 2.66, Z_FACHADA + 0.85), Vector3(0.5, 0.05, 0.2), mat_lampara)   # lámpara bajo el techito


# ---------- Pared de chapa del depósito (cara exterior, lado oeste) ----------

func _pared_deposito() -> void:
	# Zócalo gris azulado y chapa beige con costillas (z de 0 a -12.8, igual que la pared real)
	_caja(self, Vector3(-3.715, 0.75, -6.4), Vector3(0.03, 1.5, 12.8), mat_zocalo)
	_caja(self, Vector3(-3.715, 2.75, -6.4), Vector3(0.03, 2.5, 12.8), mat_chapa)
	var z := -0.3
	while z > -12.6:
		_caja(self, Vector3(-3.735, 2.75, z), Vector3(0.05, 2.5, 0.06), mat_costilla)
		z -= 0.6
	# Dos caños blancos de bajada
	for dz in [-5.0, -5.25]:
		_cilindro(Vector3(-3.8, 2.0, dz), 0.07, 0.07, 4.0, mat_blanco)
	# Cámara de seguridad y reflector
	_caja(self, Vector3(-3.82, 3.4, -2.5), Vector3(0.3, 0.14, 0.14), mat_blanco)
	_caja(self, Vector3(-3.97, 3.4, -2.5), Vector3(0.04, 0.08, 0.08), mat_negro)
	_caja(self, Vector3(-3.8, 3.6, -1.0), Vector3(0.12, 0.3, 0.4), mat_blanco)


# ---------- Estacionamiento cubierto ----------

func _estacionamiento() -> void:
	# Techo de chapa gris sobre cuatro postes de acero
	_caja(self, Vector3(-18.0, 2.9, 4.0), Vector3(9.0, 0.1, 5.0), mat_techito)
	for sx in [-4.3, 4.3]:
		for sz in [-2.3, 2.3]:
			_solido(Vector3(-18.0 + sx, 1.4, 4.0 + sz), Vector3(0.15, 2.8, 0.15), mat_alambre)
	# Líneas amarillas de los lugares
	for i in 5:
		_caja(self, Vector3(-22.0 + 2.6 * i, 0.011, 4.0), Vector3(0.1, 0.012, 4.8), mat_linea)
	_caja(self, Vector3(-18.0, 0.011, 1.6), Vector3(10.5, 0.012, 0.1), mat_linea)


# ---------- Objetos sueltos ----------

func _objetos() -> void:
	# Contenedor marítimo azul con costillas
	_solido(Vector3(-19.0, 1.3, -16.0), Vector3(6.0, 2.6, 2.4), mat_contenedor)
	var x := -21.8
	while x < -16.2:
		_caja(self, Vector3(x, 1.3, -14.78), Vector3(0.06, 2.5, 0.05), mat_negro)
		_caja(self, Vector3(x, 1.3, -17.22), Vector3(0.06, 2.5, 0.05), mat_negro)
		x += 0.5
	# Generador blanco con base negra
	_solido(Vector3(-12.0, 0.1, 6.5), Vector3(1.2, 0.2, 2.0), mat_negro)
	_solido(Vector3(-12.0, 1.1, 6.5), Vector3(1.2, 1.6, 1.9), mat_blanco)
	# Pilas de pallets de madera
	for pz in [-3.0, -4.4]:
		var pila := StaticBody3D.new()
		pila.position = Vector3(-13.0, 0.0, pz)
		add_child(pila)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.2, 1.2, 1.0)
		cs.shape = bs
		cs.position.y = 0.6
		pila.add_child(cs)
		for i in 8:
			var m := mat_madera if i % 2 == 0 else mat_madera_osc
			_caja(pila, Vector3(0, 0.075 + 0.15 * i, 0), Vector3(1.2, 0.14, 1.0), m)
	# Cajón de madera con frente de chapa
	_solido(Vector3(-12.6, 0.4, -7.0), Vector3(1.2, 0.8, 0.8), mat_madera)
	_caja(self, Vector3(-12.6, 0.4, -6.59), Vector3(1.0, 0.6, 0.02), mat_alambre)
	# Conos
	_cono(Vector3(-9.6, 0.0, -7.0))
	_cono(Vector3(-5.6, 0.0, -4.0))
	_cono(Vector3(-5.0, 0.0, -3.2))
	_cono(Vector3(-12.0, 0.0, 0.5))
	# Bolardos amarillos junto al hall
	for bz in [2.0, 4.0, 6.0]:
		_cilindro(Vector3(-4.4, 0.5, bz), 0.09, 0.09, 1.0, mat_amarillo)
		_cilindro(Vector3(-4.4, 0.7, bz), 0.095, 0.095, 0.2, mat_negro)


func _cono(pos: Vector3) -> void:
	_caja(self, pos + Vector3(0, 0.015, 0), Vector3(0.32, 0.03, 0.32), mat_negro)
	_cilindro(pos + Vector3(0, 0.33, 0), 0.025, 0.13, 0.6, mat_naranja)


# ---------- Luces de la noche ----------

func _luces() -> void:
	# Bajo el techito de la entrada
	_luz(Vector3(X_PUERTA, 2.5, Z_FACHADA + 1.0), 7.0, 1.6, Color(1.0, 0.92, 0.75))
	# Postes de luz de la explanada
	for p in [Vector3(-14.0, 0.0, 0.0), Vector3(-20.0, 0.0, -11.0), Vector3(-6.0, 0.0, 3.0)]:
		_caja(self, p + Vector3(0, 2.1, 0), Vector3(0.12, 4.2, 0.12), mat_alambre)
		_caja(self, p + Vector3(0, 4.15, 0), Vector3(0.6, 0.1, 0.3), mat_lampara)
		_luz(p + Vector3(0, 3.8, 0), 14.0, 1.6, Color(1.0, 0.95, 0.8))
	# Bajo el estacionamiento cubierto
	_luz(Vector3(-18.0, 2.6, 4.0), 9.0, 1.2, Color(0.9, 0.95, 1.0))


func _luz(pos: Vector3, rango: float, energia: float, color: Color) -> void:
	var luz := OmniLight3D.new()
	luz.position = pos
	luz.omni_range = rango
	luz.light_energy = energia
	luz.light_color = color
	luz.shadow_enabled = false
	add_child(luz)
