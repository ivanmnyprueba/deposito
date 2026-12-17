extends Node
# Rendimiento sin perder calidad:
# 1) Junta las ~2000 cajitas estáticas (racks, paredes, carteles, cerco...) en
#    pocas mallas grandes, una por material y por zona de 8 x 8 m. Se ven igual,
#    pero la placa de video dibuja decenas de objetos en vez de miles.
# 2) Sombras de las luces de techo solo en las 3 más cercanas al jugador
#    (con sombras de 2 pasadas en vez de 6) y apagado a distancia.
# Lo que se mueve (puertas, palets, paleteras, camiones, montacargas, NPC,
# portones, rampas, marcadores) no se toca.

const CELDA := 8.0
const SOMBRAS_CERCANAS := 3

var main: Node3D
var excluir := {}          # nodos que se mueven o cambian (y todo lo que cuelga de ellos)
var luces: Array[OmniLight3D] = []
var t_luces := 0.0
var listo := false


func _ready() -> void:
	main = get_parent()
	# Esperamos a que todo esté armado (Tareas corre cosas y abre huecos)
	var tareas := main.get_node_or_null("Tareas")
	for _i in 600:
		await get_tree().process_frame
		if tareas == null or bool(tareas.get("listo")):
			break
	for _i in 3:
		await get_tree().process_frame
	_juntar_mallas()
	_preparar_luces()
	listo = true


func _process(delta: float) -> void:
	if not listo:
		return
	t_luces -= delta
	if t_luces <= 0.0:
		t_luces = 0.4
		_sombras_cercanas()


# ---------- Mallas ----------

func _marcar_excluidos() -> void:
	for n in ["Montacargas", "Untitled", "Dialogos", "Ciclo"]:
		var x := main.get_node_or_null(n)
		if x:
			excluir[x] = true
	for p in main.get("puertas"):
		excluir[p] = true
	var fig = main.get("figura")
	if fig:
		excluir[fig] = true
	var jug = main.get("jugador")
	if jug:
		excluir[jug] = true
	for p in get_tree().get_nodes_in_group("palets"):
		excluir[p] = true
	# Cualquier cosa que se mueva o cambie: add_to_group("no_unir")
	for p in get_tree().get_nodes_in_group("no_unir"):
		excluir[p] = true
	var tareas := main.get_node_or_null("Tareas")
	if tareas:
		for p in tareas.get("portones"):
			if p.has("luz"):
				excluir[p["luz"]] = true


# Tareas solo aporta sus mallas directas (lo demás de Tareas se mueve).
func _candidatas() -> Array[MeshInstance3D]:
	var res: Array[MeshInstance3D] = []
	var tareas := main.get_node_or_null("Tareas")
	for n in main.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.get_child_count() > 0 or not mi.visible:
			continue
		if mi.material_override == null or mi.mesh == null:
			continue
		if not (mi.mesh is PrimitiveMesh or mi.mesh is ArrayMesh):
			continue
		if tareas and tareas.is_ancestor_of(mi) and mi.get_parent() != tareas:
			continue
		if _bajo_excluido(mi):
			continue
		res.append(mi)
	return res


func _bajo_excluido(n: Node) -> bool:
	var x := n
	while x and x != main:
		if excluir.has(x):
			return true
		if x is CharacterBody3D or x is AnimatableBody3D or x is RigidBody3D:
			return true
		x = x.get_parent()
	return false


func _juntar_mallas() -> void:
	_marcar_excluidos()
	var grupos := {}
	for mi in _candidatas():
		var g := mi.global_transform
		var celda := Vector2i(floori(g.origin.x / CELDA), floori(g.origin.z / CELDA))
		var clave := [mi.material_override, celda, mi.cast_shadow]
		if not grupos.has(clave):
			grupos[clave] = []
		grupos[clave].append(mi)
	var antes := 0
	var despues := 0
	var raiz := Node3D.new()
	raiz.name = "Estatico"
	main.add_child(raiz)
	for clave in grupos:
		var lista: Array = grupos[clave]
		antes += lista.size()
		if lista.size() < 2:
			despues += 1
			continue
		var st := SurfaceTool.new()
		for mi: MeshInstance3D in lista:
			for s in mi.mesh.get_surface_count():
				st.append_from(mi.mesh, s, mi.global_transform)
		var malla := st.commit()
		var nuevo := MeshInstance3D.new()
		nuevo.mesh = malla
		nuevo.material_override = clave[0]
		nuevo.cast_shadow = clave[2]
		raiz.add_child(nuevo)
		for mi: MeshInstance3D in lista:
			mi.queue_free()
		despues += 1
	print("Optimizador: %d mallas estáticas -> %d" % [antes, despues])
	_juntar_palets()


# Los palets de la ampliación se pueden levantar: juntamos sus cajas dentro
# del mismo palet (siguen moviéndose juntos).
func _juntar_palets() -> void:
	var amp := main.get_node_or_null("Ampliacion")
	if amp == null:
		return
	var n_antes := 0
	var n_despues := 0
	for p in get_tree().get_nodes_in_group("palets"):
		if p.get_parent() != amp:
			continue
		var grupos := {}
		for c in p.get_children():
			var mi := c as MeshInstance3D
			if mi == null or mi.material_override == null or mi.get_child_count() > 0 or mi.has_meta("caja"):
				continue
			if not grupos.has(mi.material_override):
				grupos[mi.material_override] = []
			grupos[mi.material_override].append(mi)
		for mat in grupos:
			var lista: Array = grupos[mat]
			n_antes += lista.size()
			n_despues += 1
			if lista.size() < 2:
				continue
			var st := SurfaceTool.new()
			for mi: MeshInstance3D in lista:
				for s in mi.mesh.get_surface_count():
					st.append_from(mi.mesh, s, mi.transform)
			var nuevo := MeshInstance3D.new()
			nuevo.mesh = st.commit()
			nuevo.material_override = mat
			p.add_child(nuevo)
			for mi: MeshInstance3D in lista:
				mi.queue_free()
	print("Optimizador: palets %d -> %d" % [n_antes, n_despues])


# ---------- Luces ----------

func _preparar_luces() -> void:
	for n in main.find_children("*", "OmniLight3D", true, false):
		var l := n as OmniLight3D
		l.distance_fade_enabled = true
		l.distance_fade_begin = 28.0
		l.distance_fade_length = 6.0
		l.distance_fade_shadow = 14.0
		l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
		if l.shadow_enabled:
			l.set_meta("sombra", true)
			luces.append(l)
	_sombras_cercanas()


func _sombras_cercanas() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or luces.is_empty():
		return
	var p := cam.global_position
	var orden := luces.duplicate()
	orden.sort_custom(func(a, b): return a.global_position.distance_squared_to(p) < b.global_position.distance_squared_to(p))
	for i in orden.size():
		(orden[i] as OmniLight3D).shadow_enabled = i < SOMBRAS_CERCANAS
