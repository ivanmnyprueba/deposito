extends CanvasLayer
# Acondicionamiento del palet en la envolvedora. Dos partes:
#
# 1) ARMADO (tipo Tetris, visto desde arriba): ubicás cada caja del pedido
#    en la base del palet (1,2 x 1,0 m = 6 x 5 casilleros). Las cajas no se
#    pueden pisar ni salir del palet. Si no entran, N empieza otra capa.
#    Mejor puntaje: pocas capas, capas de abajo bien llenas y las cajas
#    PESADAS en la capa de abajo.
#      Flechas / WASD mover   R rotar   Espacio / Enter apoyar   N capa nueva
#
# 2) FILM: el palet gira y el carro sube. Apretá Espacio cuando la aguja
#    de tensión esté en verde. Seis vueltas. En rojo, el film se corta.

signal terminado(armado: float, film: float)

const COLS := 6
const FILAS := 5
const CELDA := 58
const MAX_CAPAS := 4
const TAMANIOS := {
	"A": Vector2i(3, 2), "B": Vector2i(2, 2), "C": Vector2i(3, 2), "D": Vector2i(3, 3),
	"E": Vector2i(2, 2), "F": Vector2i(4, 2), "G": Vector2i(2, 1),
}
const PESADAS := ["D", "F"]
const PASADAS := 6

var fase := "armado"
var piezas: Array = []      # {letra, w, h, pesada}
var indice := 0
var capas: Array = []       # cada capa: PackedInt32Array de COLS*FILAS (0 = libre)
var colocadas: Array = []   # {capa, x, y, w, h, letra, pesada}
var cur := Vector2i.ZERO
var rotada := false
var mensaje := ""
var puntaje_armado := 0.0

var t := 0.0
var aguja := 0.0
var pasada := 0
var resultados: Array = []
var t_cartel := 0.0
var cartel := ""
var t_fin := -1.0

var lienzo: Control
var fuente: Font


func iniciar(cajas: Array) -> void:
	layer = 10
	var fondo := ColorRect.new()
	fondo.color = Color(0.02, 0.02, 0.03, 0.88)
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fondo)
	lienzo = Control.new()
	lienzo.set_anchors_preset(Control.PRESET_FULL_RECT)
	lienzo.draw.connect(_dibujar)
	add_child(lienzo)
	fuente = ThemeDB.fallback_font
	# Primero las grandes, así es más justo
	for l in cajas:
		var tam: Vector2i = TAMANIOS.get(l, Vector2i(2, 2))
		piezas.append({"letra": l, "w": tam.x, "h": tam.y, "pesada": l in PESADAS})
	capas.append(_capa_vacia())
	_buscar_lugar()


# Solo el film: la estiba ya se hizo mientras armabas el pedido
func iniciar_film(armado: float) -> void:
	iniciar([])
	puntaje_armado = armado
	var nota := "BUENA" if armado >= 0.75 else ("REGULAR" if armado >= 0.45 else "MALA")
	cartel = "Estiba %s (%d%%). Ahora el film." % [nota, roundi(armado * 100.0)]
	t_cartel = 2.5
	fase = "film"
	t = 0.0


func _capa_vacia() -> PackedInt32Array:
	var c := PackedInt32Array()
	c.resize(COLS * FILAS)
	c.fill(0)
	return c


func _process(delta: float) -> void:
	t += delta
	if fase == "film":
		var vel := 2.4 + 0.55 * pasada
		aguja = sin(t * vel) * 0.85 + sin(t * vel * 2.3) * 0.15
	if t_cartel > 0.0:
		t_cartel -= delta
	if t_fin >= 0.0:
		t_fin -= delta
		if t_fin < 0.0:
			var film := 0.0
			for r in resultados:
				film += r
			film /= float(PASADAS)
			terminado.emit(puntaje_armado, film)
			queue_free()
			return
	lienzo.queue_redraw()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.echo and fase != "armado":
		return
	if t_fin >= 0.0:
		return
	var k: int = event.keycode
	if fase == "armado":
		_tecla_armado(k)
	elif fase == "film":
		if k == KEY_SPACE or k == KEY_ENTER:
			_pasada_film()


# ---------------- ARMADO ----------------

func _pieza_tam() -> Vector2i:
	var p: Dictionary = piezas[indice]
	return Vector2i(p["h"], p["w"]) if rotada else Vector2i(p["w"], p["h"])


func _entra(pos: Vector2i, tam: Vector2i) -> bool:
	if pos.x < 0 or pos.y < 0 or pos.x + tam.x > COLS or pos.y + tam.y > FILAS:
		return false
	var c: PackedInt32Array = capas[capas.size() - 1]
	for yy in tam.y:
		for xx in tam.x:
			if c[(pos.y + yy) * COLS + pos.x + xx] != 0:
				return false
	return true


func _hay_lugar() -> bool:
	for r in [false, true]:
		var p: Dictionary = piezas[indice]
		var tam := Vector2i(p["h"], p["w"]) if r else Vector2i(p["w"], p["h"])
		for y in FILAS:
			for x in COLS:
				if _entra(Vector2i(x, y), tam):
					return true
	return false


# Pone el cursor en el primer lugar libre para la pieza actual
func _buscar_lugar() -> void:
	if indice >= piezas.size():
		return
	for r in [rotada, not rotada]:
		rotada = r
		var tam := _pieza_tam()
		for y in FILAS:
			for x in COLS:
				if _entra(Vector2i(x, y), tam):
					cur = Vector2i(x, y)
					mensaje = ""
					return
	mensaje = "No entra en esta capa: N para empezar otra"


func _tecla_armado(k: int) -> void:
	var tam := _pieza_tam()
	match k:
		KEY_LEFT, KEY_A:
			cur.x = clampi(cur.x - 1, 0, COLS - tam.x)
		KEY_RIGHT, KEY_D:
			cur.x = clampi(cur.x + 1, 0, COLS - tam.x)
		KEY_UP, KEY_W:
			cur.y = clampi(cur.y - 1, 0, FILAS - tam.y)
		KEY_DOWN, KEY_S:
			cur.y = clampi(cur.y + 1, 0, FILAS - tam.y)
		KEY_R:
			rotada = not rotada
			var t2 := _pieza_tam()
			cur.x = clampi(cur.x, 0, COLS - t2.x)
			cur.y = clampi(cur.y, 0, FILAS - t2.y)
		KEY_N:
			if capas.size() >= MAX_CAPAS:
				mensaje = "Máximo %d capas" % MAX_CAPAS
			else:
				capas.append(_capa_vacia())
				_buscar_lugar()
		KEY_SPACE, KEY_ENTER:
			if _entra(cur, tam):
				var c: PackedInt32Array = capas[capas.size() - 1]
				for yy in tam.y:
					for xx in tam.x:
						c[(cur.y + yy) * COLS + cur.x + xx] = indice + 1
				capas[capas.size() - 1] = c
				var p: Dictionary = piezas[indice]
				colocadas.append({"capa": capas.size() - 1, "x": cur.x, "y": cur.y, "w": tam.x, "h": tam.y, "letra": p["letra"], "pesada": p["pesada"]})
				indice += 1
				if indice >= piezas.size():
					_fin_armado()
				else:
					rotada = false
					_buscar_lugar()
					if not _hay_lugar():
						mensaje = "No entra en esta capa: N para empezar otra"
			else:
				mensaje = "Ahí no entra"


func _fin_armado() -> void:
	var celdas := 0
	for p in piezas:
		celdas += int(p["w"]) * int(p["h"])
	var min_capas := int(ceil(celdas / float(COLS * FILAS)))
	var s := 1.0
	s -= 0.3 * maxi(0, capas.size() - min_capas)
	for p in colocadas:
		if p["pesada"] and p["capa"] > 0:
			# Pesada arriba: solo cuenta si había lugar abajo (si hay alguna liviana abajo)
			s -= 0.15
	for i in capas.size() - 1:
		var llenas := 0
		for v in capas[i]:
			if v != 0:
				llenas += 1
		if llenas < int(0.6 * COLS * FILAS):
			s -= 0.15
	puntaje_armado = clampf(s, 0.0, 1.0)
	var nota := "BUENA" if puntaje_armado >= 0.75 else ("REGULAR" if puntaje_armado >= 0.45 else "MALA")
	cartel = "Estiba %s (%d%%). Ahora el film." % [nota, roundi(puntaje_armado * 100.0)]
	t_cartel = 2.5
	fase = "film"
	t = 0.0


# ---------------- FILM ----------------

func _pasada_film() -> void:
	var d := absf(aguja)
	var r := 0.0
	if d < 0.2:
		r = 1.0
		cartel = "¡Perfecto!"
	elif d < 0.45:
		r = 0.6
		cartel = "Bien"
	else:
		r = 0.0
		cartel = "¡Se cortó el film!" if aguja > 0.0 else "Quedó flojo"
	t_cartel = 1.0
	resultados.append(r)
	pasada += 1
	if pasada >= PASADAS:
		var film := 0.0
		for x in resultados:
			film += x
		film /= float(PASADAS)
		cartel = "Film %d%%. Palet listo." % roundi(film * 100.0)
		t_cartel = 2.0
		t_fin = 2.0


# ---------------- Dibujo ----------------

func _texto(pos: Vector2, s: String, tam: int, color := Color(0.95, 0.94, 0.84), centrado := false) -> void:
	var w := -1.0
	var al := HORIZONTAL_ALIGNMENT_LEFT
	if centrado:
		w = 900.0
		pos.x -= 450.0
		al = HORIZONTAL_ALIGNMENT_CENTER
	lienzo.draw_string(fuente, pos, s, al, w, tam, color)


func _color_caja(letra: String, pesada: bool) -> Color:
	var base := Color(0.66, 0.5, 0.32) if (letra.unicode_at(0) % 2 == 0) else Color(0.58, 0.43, 0.27)
	return base.darkened(0.25) if pesada else base


func _dibujar() -> void:
	var tam_pantalla := lienzo.size
	var cx := tam_pantalla.x / 2.0
	if fase == "armado":
		_texto(Vector2(cx, 70), "ARMADO DEL PALET · capa %d de %d" % [capas.size(), MAX_CAPAS], 30, Color(0.94, 0.72, 0.29), true)
		_texto(Vector2(cx, 104), "Flechas/WASD mover · R rotar · Espacio apoyar · N capa nueva · PESADAS abajo", 18, Color(0.75, 0.75, 0.7), true)
		var org := Vector2(cx - COLS * CELDA / 2.0 - 120, 150)
		# Base del palet (madera)
		lienzo.draw_rect(Rect2(org - Vector2(10, 10), Vector2(COLS * CELDA + 20, FILAS * CELDA + 20)), Color(0.5, 0.38, 0.24))
		for y in FILAS:
			for x in COLS:
				lienzo.draw_rect(Rect2(org + Vector2(x * CELDA, y * CELDA), Vector2(CELDA - 2, CELDA - 2)), Color(0.72, 0.58, 0.38, 0.5))
		# Capa de abajo en sombra
		var actual := capas.size() - 1
		for p in colocadas:
			var r := Rect2(org + Vector2(p["x"] * CELDA, p["y"] * CELDA), Vector2(p["w"] * CELDA - 4, p["h"] * CELDA - 4))
			if p["capa"] == actual:
				lienzo.draw_rect(r, _color_caja(p["letra"], p["pesada"]))
				lienzo.draw_rect(r, Color(0.2, 0.13, 0.07), false, 2.0)
				_texto(r.position + Vector2(8, 26), p["letra"] + (" !" if p["pesada"] else ""), 22, Color(0.15, 0.1, 0.05))
			elif p["capa"] == actual - 1:
				lienzo.draw_rect(r, Color(0.3, 0.25, 0.2, 0.35))
		# Pieza actual
		if indice < piezas.size():
			var tam := _pieza_tam()
			var ok := _entra(cur, tam)
			var r := Rect2(org + Vector2(cur.x * CELDA, cur.y * CELDA), Vector2(tam.x * CELDA - 4, tam.y * CELDA - 4))
			var p: Dictionary = piezas[indice]
			var col := _color_caja(p["letra"], p["pesada"])
			col.a = 0.75
			lienzo.draw_rect(r, col)
			lienzo.draw_rect(r, Color(0.3, 1.0, 0.4) if ok else Color(1.0, 0.3, 0.25), false, 3.0)
			_texto(r.position + Vector2(8, 26), p["letra"], 22, Color(0.1, 0.06, 0.03))
			# Cola de cajas
			var qx := org.x + COLS * CELDA + 60
			_texto(Vector2(qx, 160), "CAJAS", 20, Color(0.75, 0.75, 0.7))
			var yy := 190.0
			for i in range(indice, piezas.size()):
				var q: Dictionary = piezas[i]
				var etiqueta := "%s  %dx%d%s" % [q["letra"], q["w"], q["h"], "  PESADA" if q["pesada"] else ""]
				_texto(Vector2(qx, yy), ("> " if i == indice else "  ") + etiqueta, 20, Color(0.95, 0.94, 0.84) if i == indice else Color(0.6, 0.6, 0.55))
				yy += 28.0
		if mensaje != "":
			_texto(Vector2(cx, org.y + FILAS * CELDA + 60), mensaje, 22, Color(0.95, 0.5, 0.35), true)
	else:
		_texto(Vector2(cx, 70), "FILM STRETCH · vuelta %d de %d" % [mini(pasada + 1, PASADAS), PASADAS], 30, Color(0.94, 0.72, 0.29), true)
		_texto(Vector2(cx, 104), "Espacio cuando la aguja esté en VERDE", 18, Color(0.75, 0.75, 0.7), true)
		# Palet de costado, con las bandas ya puestas
		var base := Vector2(cx - 140, 520)
		var alto := 300.0
		var capas_vis := maxi(1, capas.size())
		lienzo.draw_rect(Rect2(base + Vector2(-10, 0), Vector2(300, 22)), Color(0.5, 0.38, 0.24))
		for i in capas_vis:
			var h := alto / capas_vis
			lienzo.draw_rect(Rect2(base + Vector2(0, -h * (i + 1)), Vector2(280, h - 4)), Color(0.62, 0.47, 0.3))
		for i in resultados.size():
			var y := base.y - alto * (i + 0.5) / PASADAS
			var a := 0.15 + 0.45 * float(resultados[i])
			lienzo.draw_rect(Rect2(Vector2(base.x - 6, y - 22), Vector2(292, 44)), Color(0.8, 0.9, 1.0, a))
		# Carro subiendo
		if pasada < PASADAS:
			var yc := base.y - alto * (pasada + 0.5) / PASADAS
			lienzo.draw_rect(Rect2(Vector2(base.x + 300, yc - 20), Vector2(40, 40)), Color(0.92, 0.45, 0.08))
			lienzo.draw_line(Vector2(base.x + 280, yc), Vector2(base.x + 300, yc), Color(0.85, 0.9, 0.95), 3.0)
		# Medidor de tensión
		var mx := cx - 300.0
		var my := 600.0
		var ancho := 600.0
		lienzo.draw_rect(Rect2(Vector2(mx, my), Vector2(ancho, 30)), Color(0.75, 0.2, 0.15))
		lienzo.draw_rect(Rect2(Vector2(mx + ancho * (0.5 - 0.225), my), Vector2(ancho * 0.45, 30)), Color(0.9, 0.75, 0.2))
		lienzo.draw_rect(Rect2(Vector2(mx + ancho * (0.5 - 0.1), my), Vector2(ancho * 0.2, 30)), Color(0.3, 0.85, 0.35))
		_texto(Vector2(mx, my + 56), "FLOJO", 16, Color(0.75, 0.75, 0.7))
		_texto(Vector2(mx + ancho - 60, my + 56), "CORTA", 16, Color(0.75, 0.75, 0.7))
		var ax := mx + ancho * (0.5 + aguja * 0.5)
		lienzo.draw_rect(Rect2(Vector2(ax - 3, my - 12), Vector2(6, 54)), Color.WHITE)
	if t_cartel > 0.0 and cartel != "":
		_texto(Vector2(cx, tam_pantalla.y - 60), cartel, 28, Color(0.95, 0.94, 0.84), true)
