extends Node3D
# Empleados extra del depósito: le dan vida al lugar.
# Cada uno es una variante del modelo de Blender (ver Empleado.gd).
#
#  - Nacho, el cafetero: vive en la oficina (compu, cafetera, teléfono, pizarra).
#  - Ramiro, pedidos: hace picking en los racks de la ampliación, como vos.
#  - Beto, el barrendero: barrer los pasillos y apoyarse en la escoba.
#  - Márquez, el supervisor: recorre mirando y anotando.
# Más abajo está la rincón del café (mesada, cafetera, bidón) y el carro de pedidos.

const Destr := preload("res://Destruccion.gd")
const Empleado := preload("res://Empleado.gd")


func _ready() -> void:
	_rincon_cafe()
	_carro_pedidos()
	_empleado(_nacho())
	_empleado(_ramiro())
	_empleado(_beto())
	_empleado(_marquez())


func _empleado(cfg: Dictionary) -> void:
	var e := Node3D.new()
	e.set_script(Empleado)
	e.set("config", cfg)
	e.name = String(cfg["nombre"]).replace(" ", "_").replace("é", "e")
	add_child(e)


# ---------- Configuración de cada empleado ----------

func _nacho() -> Dictionary:
	return {
		"nombre": "Nacho", "dialogo": "cafetero", "escala": 0.70, "ancho": 1.12, "vel": 0.95,
		"piel": Color(0.86, 0.62, 0.55), "camisa": Color(0.55, 0.72, 0.88), "pantalon": Color(0.24, 0.24, 0.28),
		"botas": Color(0.12, 0.10, 0.09), "pelo": Color(0.78, 0.78, 0.76), "peinado": "lados", "lentes": true,
		"credencial": false, "items": ["taza", "telefono"],
		"rutina": [
			{"accion": "sentado_compu", "pos": Vector2(-9.40, -14.7), "mira": -90.0, "seg": 18.0},
			{"ir": Vector2(-9.4, -15.1)},
			{"ir": Vector2(-7.5, -15.1)},
			{"accion": "cafetera", "pos": Vector2(-6.3, -15.25), "mira": 180.0, "seg": 8.0},
			{"accion": "cafe", "pos": Vector2(-6.3, -15.25), "mira": 90.0, "seg": 11.0},
			{"ir": Vector2(-6.5, -13.6)},
			{"accion": "telefono", "pos": Vector2(-6.5, -13.4), "mira": 0.0, "seg": 10.0},
			{"ir": Vector2(-8.5, -15.0)},
			{"ir": Vector2(-8.5, -17.0)},
			{"ir": Vector2(-10.0, -17.4)},
			{"accion": "pizarra", "pos": Vector2(-10.1, -18.4), "mira": -90.0, "seg": 9.0},
			{"ir": Vector2(-10.0, -17.4)},
			{"ir": Vector2(-8.5, -17.0)},
			{"ir": Vector2(-8.5, -15.1)},
			{"ir": Vector2(-9.4, -15.1)},
		]}


func _ramiro() -> Dictionary:
	return {
		"nombre": "Ramiro", "dialogo": "pedidos", "escala": 0.73, "ancho": 0.95, "vel": 1.35,
		"piel": Color(0.62, 0.42, 0.33), "camisa": Color(0.38, 0.40, 0.42), "pantalon": Color(0.25, 0.35, 0.52),
		"botas": Color(0.45, 0.32, 0.18), "chaleco": true, "chaleco_color": Color(0.95, 0.45, 0.08),
		"casco": Color(0.95, 0.85, 0.15), "items": ["tablet", "caja"], "generador": "pedidos",
		"rutina": [{"accion": "tablet", "pos": Vector2(6.0, -13.4), "mira": 90.0, "seg": 2.0}]}


func _beto() -> Dictionary:
	return {
		"nombre": "Beto", "dialogo": "barrendero", "escala": 0.69, "ancho": 1.05, "vel": 0.6,
		"piel": Color(0.74, 0.5, 0.40), "camisa": Color(0.80, 0.38, 0.10), "pantalon": Color(0.70, 0.32, 0.08),
		"botas": Color(0.10, 0.10, 0.11), "gorra": Color(0.80, 0.38, 0.10), "bigote": true, "pelo": Color(0.15, 0.12, 0.1),
		"credencial": false, "items": ["escoba"],
		"rutina": [
			{"accion": "apoyado", "pos": Vector2(0.4, -4.0), "mira": 0.0, "seg": 6.0},
			{"ir": Vector2(0.4, -12.0)},
			{"ir": Vector2(-1.1, -12.0)},
			{"ir": Vector2(-1.1, -6.0)},
			{"accion": "apoyado", "pos": Vector2(-1.1, -6.0), "mira": 180.0, "seg": 7.0},
			{"ir": Vector2(-1.1, -16.0)},
			{"ir": Vector2(0.4, -16.0)},
			{"ir": Vector2(0.4, -26.0)},
			{"accion": "apoyado", "pos": Vector2(0.4, -26.0), "mira": 180.0, "seg": 8.0},
			{"ir": Vector2(0.4, -16.0)},
			{"ir": Vector2(0.4, -5.0)},
		]}


func _marquez() -> Dictionary:
	return {
		"nombre": "Márquez", "dialogo": "supervisor", "escala": 0.74, "ancho": 0.92, "vel": 1.05,
		"piel": Color(0.90, 0.68, 0.60), "camisa": Color(0.93, 0.93, 0.95), "pantalon": Color(0.10, 0.10, 0.12),
		"botas": Color(0.06, 0.06, 0.07), "pelo": Color(0.06, 0.05, 0.05), "peinado": "jopo", "bigote": true,
		"corbata": Color(0.55, 0.08, 0.10), "cordon": Color(0.55, 0.08, 0.10), "items": ["planilla"],
		"rutina": [
			{"accion": "reloj", "pos": Vector2(-5.2, -13.4), "mira": 90.0, "seg": 4.0},
			{"ir": Vector2(-2.0, -13.4)},
			{"ir": Vector2(0.0, -13.4)},
			{"ir": Vector2(0.4, -16.5)},
			{"accion": "vigilar", "pos": Vector2(0.4, -16.5), "mira": 180.0, "seg": 9.0},
			{"accion": "anotar", "pos": Vector2(0.4, -16.5), "mira": 90.0, "seg": 6.0},
			{"ir": Vector2(0.0, -13.4)},
			{"ir": Vector2(6.0, -13.4)},
			{"accion": "vigilar", "pos": Vector2(6.0, -13.4), "mira": 90.0, "seg": 10.0},
			{"accion": "anotar", "pos": Vector2(6.0, -13.4), "mira": 0.0, "seg": 6.0},
			{"ir": Vector2(0.0, -13.4)},
			{"ir": Vector2(0.4, -6.0)},
			{"accion": "vigilar", "pos": Vector2(0.4, -6.0), "mira": 0.0, "seg": 8.0},
			{"ir": Vector2(0.0, -13.4)},
			{"ir": Vector2(-5.5, -13.4)},
			{"ir": Vector2(-6.5, -12.5)},
			{"accion": "reloj", "pos": Vector2(-6.5, -12.5), "mira": 180.0, "seg": 4.0},
		]}


# ---------- Props ----------

func _mat(c: Color, rug := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rug
	return m


# Caja con malla y colisión; tipo "" = decorado sin colisión ni destrucción
func _caja(padre: Node3D, pos: Vector3, tam: Vector3, mat: Material, tipo := "mueble", masa := 40.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)
	if tipo != "":
		var cuerpo := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = tam
		cs.shape = bs
		cuerpo.add_child(cs)
		mi.add_child(cuerpo)
		Destr.marcar(cuerpo, tipo, 2.5, masa)
	return mi


func _rincon_cafe() -> void:
	var raiz := Node3D.new()
	raiz.name = "RinconCafe"
	raiz.position = Vector3(-6.3, 0.0, -15.92)
	add_child(raiz)
	_caja(raiz, Vector3(0, 0.45, 0), Vector3(1.4, 0.9, 0.5), _mat(Color(0.82, 0.80, 0.74), 0.6))          # mesada
	_caja(raiz, Vector3(0, 0.91, 0), Vector3(1.42, 0.03, 0.52), _mat(Color(0.25, 0.25, 0.27), 0.4), "")  # tapa
	# Cafetera: base, cuerpo, jarra con café
	_caja(raiz, Vector3(-0.35, 0.99, 0.0), Vector3(0.28, 0.12, 0.30), _mat(Color(0.08, 0.08, 0.09)), "caja", 5.0)
	_caja(raiz, Vector3(-0.35, 1.17, 0.08), Vector3(0.26, 0.28, 0.12), _mat(Color(0.10, 0.10, 0.11)), "")
	_caja(raiz, Vector3(-0.35, 1.04, -0.04), Vector3(0.14, 0.12, 0.14), _mat(Color(0.2, 0.1, 0.05), 0.2), "")
	# Tazas, pote de azúcar, microondas
	_caja(raiz, Vector3(0.05, 0.98, -0.1), Vector3(0.08, 0.09, 0.08), _mat(Color(0.93, 0.93, 0.9)), "")
	_caja(raiz, Vector3(0.18, 0.98, -0.1), Vector3(0.08, 0.09, 0.08), _mat(Color(0.8, 0.2, 0.2)), "")
	_caja(raiz, Vector3(0.45, 1.09, 0.0), Vector3(0.38, 0.26, 0.32), _mat(Color(0.75, 0.75, 0.78), 0.4), "caja", 8.0)
	# Bidón de agua al lado
	_caja(raiz, Vector3(1.0, 0.45, 0.0), Vector3(0.35, 0.9, 0.35), _mat(Color(0.85, 0.88, 0.92), 0.5), "caja", 15.0)
	_caja(raiz, Vector3(1.0, 1.08, 0.0), Vector3(0.28, 0.3, 0.28), _mat(Color(0.5, 0.75, 0.95, 1.0), 0.2), "")


# Carro donde Ramiro deja las cajas de los pedidos. Se llena y se "despacha".
func _carro_pedidos() -> void:
	var raiz := Node3D.new()
	raiz.name = "CarroPedidos"
	raiz.position = Vector3(5.2, 0.0, -12.5)
	raiz.set_script(preload("res://CarroPedidos.gd"))
	add_child(raiz)
