extends Node3D
# Estiba del palet mientras armás el pedido, vista desde arriba.
#
# Cada caja que tomás del rack la acomodás sobre el palet:
#   Mouse          mover la caja
#   Rueda          girar 15°  (Shift + rueda: 5°)    R  girar 90°
#   Clic izquierdo apoyar
#   Clic derecho   sacar una caja de arriba (para meter una HEAVY abajo)
#   Tab            cambiar qué caja tenés en la mano (si sacaste alguna)
#
# Física simple pero honesta: la caja se apoya sobre lo más alto que tenga
# debajo. Si el centro queda en el aire o se apoya en menos de la mitad,
# se cae. Torcida, saliendo del palet o mal apoyada suma RIESGO: si después
# frenás o doblás fuerte con la paletera, esa caja se te puede caer.
# Una caja HEAVY arriba de una liviana la aplasta.

signal terminado(colocadas: Array, caidas: Array)

const TOPE := 0.15            # altura de la tabla del palet
const MEDIO_X := 0.6
const MEDIO_Z := 0.5
const N_MUESTRAS := 6

var tareas: Node
var palet: StaticBody3D
var mano: Array = []          # cajas por acomodar (la primera es la activa)
var colocadas: Array = []     # las que se apoyaron en esta sesión
var caidas: Array = []        # las que se cayeron
var cam: Camera3D
var cam_anterior: Camera3D
var fantasma: MeshInstance3D
var mat_ok: StandardMaterial3D
var mat_riesgo: StandardMaterial3D
var mat_mal: StandardMaterial3D
var ang := 0.0
var pos_local := Vector2.ZERO
var eval := {}
var hud: Label
var hud_info: Label
var capa: CanvasLayer
var cerrando := false


func iniciar(t: Node, p: StaticBody3D, cajas: Array) -> void:
	tareas = t
	palet = p
	mano = cajas.duplicate()
	if not palet.has_meta("estiba"):
		palet.set_meta("estiba", [])
	cam_anterior = get_viewport().get_camera_3d()
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.0
	cam.near = 0.05
	cam.far = 12.0
	add_child(cam)
	var centro := palet.global_position + Vector3(0, TOPE, 0)
	var frente := -palet.global_transform.basis.z
	# El techo está a 4 m: la cámara va por debajo (y de las luminarias)
	var alto := float(palet.get_meta("alto", 0.15))
	cam.global_position = centro + Vector3(0, clampf(alto + 1.4, 2.1, 3.2) - TOPE, 0)
	cam.look_at(centro, frente)
	cam.current = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	mat_ok = _mat_fantasma(Color(0.3, 1.0, 0.4, 0.55))
	mat_riesgo = _mat_fantasma(Color(1.0, 0.8, 0.2, 0.55))
	mat_mal = _mat_fantasma(Color(1.0, 0.25, 0.2, 0.55))
	fantasma = MeshInstance3D.new()
	fantasma.mesh = BoxMesh.new()
	add_child(fantasma)
	ang = 0.0
	_crear_hud()
	_preparar_fantasma()


func _mat_fantasma(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _crear_hud() -> void:
	capa = CanvasLayer.new()
	capa.layer = 8
	add_child(capa)
	hud = Label.new()
	hud.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hud.offset_left = -480
	hud.offset_right = 480
	hud.offset_top = 18
	hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.add_theme_font_size_override("font_size", 22)
	hud.add_theme_color_override("font_color", Color(0.95, 0.94, 0.84))
	hud.add_theme_constant_override("outline_size", 6)
	hud.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	capa.add_child(hud)
	hud_info = Label.new()
	hud_info.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hud_info.offset_left = -520
	hud_info.offset_right = 520
	hud_info.offset_top = -120
	hud_info.offset_bottom = -20
	hud_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_info.add_theme_font_size_override("font_size", 18)
	hud_info.add_theme_color_override("font_color", Color(0.85, 0.85, 0.8))
	hud_info.add_theme_constant_override("outline_size", 5)
	hud_info.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	hud_info.text = "Mouse mover · Rueda girar (Shift fino) · R 90° · Clic apoyar · Clic der. sacar caja de arriba · Tab cambiar caja"
	capa.add_child(hud_info)


func _preparar_fantasma() -> void:
	if mano.is_empty():
		return
	var c: Dictionary = mano[0]
	(fantasma.mesh as BoxMesh).size = Vector3(c["w"], c["h"], c["d"])


# ---------- Geometría ----------

# ¿El punto local p (x,z) cae dentro de la caja e?
func _contiene(e: Dictionary, p: Vector2) -> bool:
	var l := Transform2D(float(e["ang"]), Vector2(e["cx"], e["cz"])).affine_inverse() * p
	return absf(l.x) <= float(e["w"]) / 2.0 and absf(l.y) <= float(e["d"]) / 2.0


func _muestras(cx: float, cz: float, w: float, d: float, a: float) -> Array[Vector2]:
	var tr := Transform2D(a, Vector2(cx, cz))
	var res: Array[Vector2] = []
	for i in N_MUESTRAS:
		for j in N_MUESTRAS:
			var u := (float(i) + 0.5) / N_MUESTRAS - 0.5
			var v := (float(j) + 0.5) / N_MUESTRAS - 0.5
			res.append(tr * Vector2(u * w * 0.96, v * d * 0.96))
	return res


func _dentro_palet(p: Vector2) -> bool:
	return absf(p.x) <= MEDIO_X and absf(p.y) <= MEDIO_Z


# Altura de apoyo en un punto (sobre la tabla). -1 = aire. Devuelve [altura, caja]
func _altura_en(p: Vector2, ignorar = null) -> Array:
	var h := 0.0 if _dentro_palet(p) else -1.0
	var quien = null
	for e in palet.get_meta("estiba"):
		if e == ignorar:
			continue
		var top: float = float(e["y0"]) + float(e["h"])
		if top > h and _contiene(e, p):
			h = top
			quien = e
	return [h, quien]


func evaluar(c: Dictionary, cx: float, cz: float, a: float, ignorar = null) -> Dictionary:
	var ms := _muestras(cx, cz, c["w"], c["d"], a)
	var alturas: Array = []
	var nivel := -1.0
	for m in ms:
		var r := _altura_en(m, ignorar)
		alturas.append(r)
		nivel = maxf(nivel, r[0])
	var apoyo := 0
	var fuera := 0
	var debajo := {}
	for i in ms.size():
		var r: Array = alturas[i]
		if not _dentro_palet(ms[i]):
			fuera += 1
		if r[0] >= 0.0 and r[0] >= nivel - 0.025:
			apoyo += 1
			if r[1] != null:
				debajo[r[1]] = true
	var ratio := float(apoyo) / ms.size()
	var centro := _altura_en(Vector2(cx, cz), ignorar)
	var centro_ok: bool = centro[0] >= 0.0 and centro[0] >= nivel - 0.025
	var desvio := absf(wrapf(a, -PI / 4.0, PI / 4.0))
	var diagonal := desvio > deg_to_rad(8.0)
	var aplasta: Array = []
	if c["pesada"]:
		for e in debajo:
			if not e["pesada"]:
				aplasta.append(e)
	var riesgo := (1.0 - ratio) * 0.9 + float(fuera) / ms.size() * 1.2
	if diagonal:
		riesgo += 0.25 + desvio * 0.4
	if nivel > 0.55:
		riesgo += 0.1
	riesgo = clampf(riesgo, 0.0, 1.0)
	var cae: bool = nivel < 0.0 or not centro_ok or ratio < 0.45
	return {"nivel": maxf(nivel, 0.0), "ratio": ratio, "cae": cae, "riesgo": riesgo,
		"diagonal": diagonal, "fuera": fuera > 0, "aplasta": aplasta, "debajo": debajo.keys()}


# ---------- Bucle ----------

func _process(_delta: float) -> void:
	if cerrando or mano.is_empty() or not is_instance_valid(palet):
		return
	var c: Dictionary = mano[0]
	var vp := get_viewport()
	var mp := vp.get_mouse_position()
	var y_plano := palet.global_position.y + TOPE
	var o := cam.project_ray_origin(mp)
	var dir := cam.project_ray_normal(mp)
	if absf(dir.y) > 0.001:
		var hit := o + dir * ((y_plano - o.y) / dir.y)
		var l := palet.to_local(hit)
		pos_local = Vector2(clampf(l.x, -1.0, 1.0), clampf(l.z, -0.9, 0.9))
	eval = evaluar(c, pos_local.x, pos_local.y, ang)
	fantasma.position = Vector3.ZERO
	fantasma.global_transform = palet.global_transform * Transform3D(Basis(Vector3.UP, -ang), Vector3(pos_local.x, TOPE + eval["nivel"] + float(c["h"]) / 2.0 + 0.005, pos_local.y))
	var estado := "ESTABLE"
	if eval["cae"]:
		fantasma.material_override = mat_mal
		estado = "SE CAE: el centro queda en el aire"
	elif eval["aplasta"].size() > 0:
		fantasma.material_override = mat_mal
		estado = "APLASTA una caja liviana · sacala con clic derecho"
	elif eval["riesgo"] > 0.3:
		fantasma.material_override = mat_riesgo
		var por: Array[String] = []
		if eval["diagonal"]:
			por.append("torcida")
		if eval["fuera"]:
			por.append("sale del palet")
		if eval["ratio"] < 0.85:
			por.append("mal apoyada")
		estado = "RIESGO %d%% (%s)" % [roundi(eval["riesgo"] * 100.0), ", ".join(por)]
	else:
		fantasma.material_override = mat_ok
	var tipo := "HEAVY" if c["pesada"] else "liviana"
	var extra := ""
	if mano.size() > 1:
		extra = "   ·   en la mano: %d más [Tab]" % (mano.size() - 1)
	hud.text = "ESTIBA  ·  caja de %s (%s)%s\n%s" % [c["loc"], tipo, extra, estado]


func _input(event: InputEvent) -> void:
	if cerrando or mano.is_empty():
		return
	if event is InputEventMouseButton and event.pressed:
		get_viewport().set_input_as_handled()
		var paso := deg_to_rad(5.0 if event.shift_pressed else 15.0)
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				ang = wrapf(ang + paso, -PI, PI)
			MOUSE_BUTTON_WHEEL_DOWN:
				ang = wrapf(ang - paso, -PI, PI)
			MOUSE_BUTTON_LEFT:
				_apoyar()
			MOUSE_BUTTON_RIGHT:
				_sacar()
	elif event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		match event.keycode:
			KEY_R:
				ang = wrapf(snappedf(ang, PI / 2.0) + PI / 2.0, -PI, PI)
			KEY_TAB:
				if mano.size() > 1:
					mano.append(mano.pop_front())
					_preparar_fantasma()
	elif event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()


func _apoyar() -> void:
	if eval.is_empty():
		return
	var c: Dictionary = mano.pop_front()
	var e := c.duplicate()
	e["cx"] = pos_local.x
	e["cz"] = pos_local.y
	e["ang"] = ang
	e["y0"] = eval["nivel"]
	e["riesgo"] = eval["riesgo"]
	e["diagonal"] = eval["diagonal"]
	if eval["cae"]:
		var tr := fantasma.global_transform
		caidas.append(c)
		tareas.caja_cae(tr, c, palet.global_transform.basis * Vector3(signf(pos_local.x) * 0.6, 0.0, signf(pos_local.y) * 0.4))
	else:
		for v in eval["aplasta"]:
			if not v.get("aplastada", false):
				v["aplastada"] = true
				tareas.marcar_aplastada(palet, v)
		e["nodo"] = tareas.caja_visual(palet, e)
		palet.get_meta("estiba").append(e)
		colocadas.append(e)
	tareas.recalcular_palet(palet)
	if mano.is_empty():
		_cerrar()
	else:
		_preparar_fantasma()


# Saca la caja de más arriba bajo el mouse (si no tiene nada encima)
func _sacar() -> void:
	var mejor = null
	var mejor_top := -1.0
	for e in palet.get_meta("estiba"):
		if _contiene(e, pos_local):
			var top: float = float(e["y0"]) + float(e["h"])
			if top > mejor_top:
				mejor_top = top
				mejor = e
	if mejor == null:
		return
	for e in palet.get_meta("estiba"):
		if e != mejor and float(e["y0"]) >= mejor_top - 0.03:
			for m in _muestras(e["cx"], e["cz"], e["w"], e["d"], e["ang"]):
				if _contiene(mejor, m):
					hud.text = "Esa caja tiene otra encima"
					return
	palet.get_meta("estiba").erase(mejor)
	if is_instance_valid(mejor.get("nodo")):
		mejor["nodo"].queue_free()
	var c: Dictionary = mejor.duplicate()
	c.erase("nodo")
	c["nueva"] = false
	mano.append(c)
	tareas.recalcular_palet(palet)


func _cerrar() -> void:
	cerrando = true
	fantasma.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED   # dentro del clic: el navegador lo permite
	await get_tree().create_timer(0.35).timeout
	if is_instance_valid(cam_anterior):
		cam_anterior.current = true
	terminado.emit(colocadas, caidas)
	queue_free()
