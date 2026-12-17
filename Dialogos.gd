extends CanvasLayer
# Sistema de diálogos. Los textos viven en res://dialogos/dialogos.json
# (ahí está explicado cómo editarlos). Desde cualquier script:
#   get_node("/root/Main/Dialogos").iniciar("operario", nodo_que_habla)
# Controles: E / Enter / Espacio / Q / clic = seguir, 1-4 = elegir opción.

signal terminado(id: String)

const RUTA := "res://dialogos/dialogos.json"
const LETRAS_POR_SEG := 45.0

var datos: Dictionary = {}
var marcas: Dictionary = {}       # cosas que ya pasaron ("marcar" en el json)
var activo := false
var id_actual := ""
var lineas: Array = []
var idx := 0
var escribiendo := false
var opciones_actuales: Array = []
var hablante: Node = null         # quien habla (para que te mire)
var cola: Array = []              # diálogos que esperan su turno

var panel: PanelContainer
var lbl_quien: Label
var lbl_texto: RichTextLabel
var caja_opciones: VBoxContainer
var lbl_ayuda: Label
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.randomize()
	_cargar()
	_armar_ui()


func _cargar() -> void:
	var f := FileAccess.open(RUTA, FileAccess.READ)
	if f == null:
		push_warning("No encuentro " + RUTA)
		return
	var j = JSON.parse_string(f.get_as_text())
	if j is Dictionary:
		datos = j
	else:
		push_warning("dialogos.json tiene un error de formato")


func existe(id: String) -> bool:
	return datos.has(id) and not id.begins_with("_")


func tiene_marca(m: String) -> bool:
	return marcas.has(m)


func marcar(m: String) -> void:
	marcas[m] = true


# Arranca una conversación. Si ya hay una en pantalla, queda en cola.
func iniciar(id: String, quien_habla: Node = null) -> void:
	if not existe(id):
		push_warning("No existe el diálogo: " + id)
		return
	if activo:
		if not cola.has(id) and id != id_actual:
			cola.append([id, quien_habla])
		return
	var lista := _lineas_de(id)
	if lista.is_empty():
		return
	id_actual = id
	lineas = lista
	idx = 0
	hablante = quien_habla
	activo = true
	panel.visible = true
	_congelar_jugador(true)
	_mostrar()


func _lineas_de(id: String) -> Array:
	var v = datos[id]
	if v is Dictionary and v.has("variantes"):
		var vs: Array = v["variantes"]
		v = vs[rng.randi_range(0, vs.size() - 1)]
	var res: Array = []
	if v is Array:
		for l in v:
			if l is Dictionary and _cumple(l):
				res.append(l)
	return res


func _cumple(l: Dictionary) -> bool:
	if l.has("si") and not marcas.has(l["si"]):
		return false
	if l.has("si_no") and marcas.has(l["si_no"]):
		return false
	return true


func _mostrar() -> void:
	var l: Dictionary = lineas[idx]
	if l.has("marcar"):
		marcas[l["marcar"]] = true
	lbl_quien.text = str(l.get("quien", ""))
	lbl_texto.text = str(l.get("texto", ""))
	lbl_texto.visible_characters = 0
	escribiendo = true
	opciones_actuales = l.get("opciones", [])
	for c in caja_opciones.get_children():
		c.queue_free()
	caja_opciones.visible = false
	lbl_ayuda.text = "[E] seguir"


func _process(delta: float) -> void:
	if not activo:
		return
	if escribiendo:
		var total := lbl_texto.get_total_character_count()
		lbl_texto.visible_characters = mini(lbl_texto.visible_characters + maxi(1, int(LETRAS_POR_SEG * delta + 0.5)), total)
		if lbl_texto.visible_characters >= total:
			_fin_escritura()
	# El que habla se queda quieto mirándote
	if hablante and is_instance_valid(hablante) and "t_mirar" in hablante:
		hablante.set("t_mirar", 1.0)


func _fin_escritura() -> void:
	escribiendo = false
	lbl_texto.visible_characters = -1
	if not opciones_actuales.is_empty():
		var n := 1
		for o in opciones_actuales:
			var b := Label.new()
			b.text = "%d.  %s" % [n, o.get("texto", "")]
			b.add_theme_font_size_override("font_size", 20)
			b.add_theme_color_override("font_color", Color(0.94, 0.72, 0.29))
			caja_opciones.add_child(b)
			n += 1
		caja_opciones.visible = true
		lbl_ayuda.text = "Elegí con 1-%d" % opciones_actuales.size()


func _input(event: InputEvent) -> void:
	if not activo:
		return
	var seguir := false
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Q:
				seguir = true
			KEY_1, KEY_2, KEY_3, KEY_4:
				var n: int = event.keycode - KEY_1
				if not escribiendo and n < opciones_actuales.size():
					get_viewport().set_input_as_handled()
					_elegir(n)
					return
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		seguir = true
	if seguir:
		get_viewport().set_input_as_handled()
		if escribiendo:
			_fin_escritura()
		elif opciones_actuales.is_empty():
			_avanzar()
	# Mientras hablás no se mueve nada más con el teclado
	if event is InputEventKey:
		get_viewport().set_input_as_handled()


func _elegir(n: int) -> void:
	var o: Dictionary = opciones_actuales[n]
	if o.has("marcar"):
		marcas[o["marcar"]] = true
	_saltar(str(o.get("ir", "")))


func _avanzar() -> void:
	var l: Dictionary = lineas[idx]
	if l.has("ir"):
		_saltar(str(l["ir"]))
		return
	idx += 1
	if idx >= lineas.size():
		_terminar()
	else:
		_mostrar()


func _saltar(id: String) -> void:
	if id == "" or not existe(id):
		_terminar()
		return
	var lista := _lineas_de(id)
	if lista.is_empty():
		_terminar()
		return
	id_actual = id
	lineas = lista
	idx = 0
	_mostrar()


func _terminar() -> void:
	activo = false
	panel.visible = false
	_congelar_jugador(false)
	var id := id_actual
	id_actual = ""
	hablante = null
	terminado.emit(id)
	if not cola.is_empty():
		var sig: Array = cola.pop_front()
		iniciar(sig[0], sig[1])


func _congelar_jugador(si: bool) -> void:
	var j = get_parent().get("jugador")
	if j == null:
		return
	j.set_physics_process(not si)
	if si:
		j.velocity = Vector3.ZERO


func _armar_ui() -> void:
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.03, 0.04, 0.88)
	sb.border_color = Color(0.94, 0.72, 0.29, 0.6)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(18)
	sb.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -430
	panel.offset_right = 430
	panel.offset_top = -250
	panel.offset_bottom = -60
	panel.visible = false
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	lbl_quien = Label.new()
	lbl_quien.add_theme_font_size_override("font_size", 20)
	lbl_quien.add_theme_color_override("font_color", Color(0.94, 0.72, 0.29))
	v.add_child(lbl_quien)
	lbl_texto = RichTextLabel.new()
	lbl_texto.fit_content = true
	lbl_texto.scroll_active = false
	lbl_texto.add_theme_font_size_override("normal_font_size", 22)
	lbl_texto.add_theme_color_override("default_color", Color(0.93, 0.92, 0.86))
	lbl_texto.custom_minimum_size = Vector2(820, 60)
	v.add_child(lbl_texto)
	caja_opciones = VBoxContainer.new()
	v.add_child(caja_opciones)
	lbl_ayuda = Label.new()
	lbl_ayuda.add_theme_font_size_override("font_size", 15)
	lbl_ayuda.add_theme_color_override("font_color", Color(0.6, 0.6, 0.58))
	lbl_ayuda.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(lbl_ayuda)
