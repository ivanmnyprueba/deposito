extends Node3D
# Ciclo de día y noche. Sol, luna, cielo, niebla y luz ambiente cambian con
# la hora del juego. Arranca a las 22:00 (turno noche).
# MINUTOS_REALES_POR_HORA = cuánto dura una hora del juego (1.0 = el día entero
# dura 24 minutos reales). Mantené apretado + (o =) para adelantar el tiempo.

const HORA_INICIO := 22.0
const MINUTOS_REALES_POR_HORA := 1.0

var hora := HORA_INICIO
var dia := 1
var env: Environment
var cielo: ProceduralSkyMaterial
var sol: DirectionalLight3D
var luna: DirectionalLight3D
var main: Node
var avisos_hechos := {}

# Colores clave del cielo (noche, amanecer/atardecer, día)
const C_NOCHE_ARRIBA := Color(0.01, 0.015, 0.035)
const C_NOCHE_HORIZ := Color(0.03, 0.035, 0.06)
const C_ORO_ARRIBA := Color(0.20, 0.22, 0.40)
const C_ORO_HORIZ := Color(0.85, 0.45, 0.22)
const C_DIA_ARRIBA := Color(0.22, 0.42, 0.75)
const C_DIA_HORIZ := Color(0.65, 0.75, 0.85)


func _ready() -> void:
	main = get_parent()
	await get_tree().process_frame
	for c in main.get_children():
		if c is WorldEnvironment:
			env = c.environment
	if env == null:
		return
	cielo = ProceduralSkyMaterial.new()
	cielo.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = cielo
	env.sky = sky
	env.background_mode = Environment.BG_SKY

	sol = DirectionalLight3D.new()
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 45.0
	sol.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sol.rotation_degrees.y = -35.0
	add_child(sol)
	luna = DirectionalLight3D.new()
	luna.shadow_enabled = false   # muy tenue: la sombra no se nota y cuesta
	luna.light_color = Color(0.55, 0.65, 0.95)
	luna.rotation_degrees.y = 145.0
	add_child(luna)
	_aplicar()


func _process(delta: float) -> void:
	if env == null:
		return
	var vel := 1.0
	if Input.is_physical_key_pressed(KEY_EQUAL) or Input.is_physical_key_pressed(KEY_KP_ADD) or Input.is_physical_key_pressed(KEY_PLUS):
		vel = 60.0
	hora += delta * vel / (MINUTOS_REALES_POR_HORA * 60.0)
	if hora >= 24.0:
		hora -= 24.0
		dia += 1
		avisos_hechos.clear()
	_aplicar()
	_reloj()
	_avisos()


# 0 = noche cerrada, 1 = pleno día
func luz_del_dia() -> float:
	var elev := sin((hora - 6.0) / 12.0 * PI)
	return clampf(elev * 2.5 + 0.15, 0.0, 1.0)


func es_de_noche() -> bool:
	return hora >= 19.5 or hora < 6.0


func _aplicar() -> void:
	var elev := sin((hora - 6.0) / 12.0 * PI)          # -1..1, > 0 entre 6 y 18
	var d := luz_del_dia()
	var oro := clampf(1.0 - absf(elev) * 4.0, 0.0, 1.0)  # cerca del horizonte

	# Sol: sale por un lado, pasa por arriba y se pone del otro
	sol.rotation_degrees.x = -rad_to_deg(asin(clampf(elev, -1.0, 1.0))) - 2.0
	sol.rotation_degrees.y = -35.0 + (hora - 12.0) * 7.0
	sol.light_energy = clampf(elev * 3.0, 0.0, 1.0) * 1.25
	sol.light_color = Color(1.0, 0.97, 0.9).lerp(Color(1.0, 0.6, 0.35), oro)
	sol.visible = elev > -0.05
	# Luna: tenue y azulada, de noche
	luna.rotation_degrees.x = -rad_to_deg(asin(clampf(-elev, -1.0, 1.0))) - 2.0
	luna.light_energy = clampf(-elev * 3.0, 0.0, 1.0) * 0.18
	luna.visible = elev < 0.05

	var arriba := C_NOCHE_ARRIBA.lerp(C_DIA_ARRIBA, d)
	var horiz := C_NOCHE_HORIZ.lerp(C_DIA_HORIZ, d)
	arriba = arriba.lerp(C_ORO_ARRIBA, oro * 0.5)
	horiz = horiz.lerp(C_ORO_HORIZ, oro * 0.7)
	cielo.sky_top_color = arriba
	cielo.sky_horizon_color = horiz
	cielo.ground_horizon_color = horiz.darkened(0.3)
	cielo.ground_bottom_color = Color(0.02, 0.02, 0.02).lerp(Color(0.2, 0.2, 0.2), d)
	cielo.sky_energy_multiplier = lerpf(0.4, 1.0, d)

	env.ambient_light_color = Color(0.30, 0.34, 0.36).lerp(Color(0.6, 0.62, 0.65), d)
	env.ambient_light_energy = lerpf(0.35, 0.55, d)
	env.fog_light_color = Color(0.08, 0.09, 0.10).lerp(Color(0.55, 0.6, 0.66), d).lerp(Color(0.5, 0.35, 0.25), oro * 0.4)
	env.fog_density = lerpf(0.035, 0.012, d)


func _reloj() -> void:
	var lbl: Label = main.get("etiqueta_reloj")
	if lbl == null:
		return
	var h := int(hora)
	var m := int((hora - h) * 60.0)
	var turno := "TURNO NOCHE" if es_de_noche() else "TURNO DÍA"
	lbl.text = "%s  DÍA %d  %02d:%02d" % [turno, dia, h, m]


func _avisos() -> void:
	var dlg = main.get_node_or_null("Dialogos")
	if dlg == null:
		return
	for a in [["atardecer", 19.5], ["anochecer", 0.0], ["amanecer", 6.0]]:
		var id: String = a[0]
		var h: float = a[1]
		if dlg.existe(id) and not avisos_hechos.has(id) and hora >= h and hora < h + 0.25:
			avisos_hechos[id] = true
			dlg.iniciar(id)
