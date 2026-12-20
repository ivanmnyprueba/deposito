class_name PerfilFisico
extends Resource
# Perfil físico de un objeto de logística (caja, palet, bulto, pila).
#
# Es un Resource: se guarda como .tres en res://fisica/perfiles/ y lo comparten
# todos los objetos de ese tipo. Si tocás un perfil en el Inspector, cambian
# todas las cajas/palets que lo usan. Para ajustar UN objeto solo, usá los
# multiplicadores de ObjetoLogistico (mult_masa, etc.) en vez de tocar el perfil.
#
# Idea: física "arcade realista". Se siente el peso, pero nada patina para
# siempre, nada tiembla y nada explota.

@export var nombre := "caja"

@export_group("Masa")
## Masa en kg (antes de multiplicadores).
@export_range(0.1, 3000.0, 0.1, "suffix:kg") var masa := 10.0
## Si es true, el centro de masa es el centro de la forma (o lo calcula la carga).
@export var centro_masa_auto := true
## Centro de masa local (solo si centro_masa_auto = false). Más bajo = más estable.
@export var centro_masa := Vector3.ZERO
## Multiplica la inercia de giro. >1 cuesta más hacerlo girar.
@export_range(0.2, 5.0, 0.05) var mult_inercia := 1.0

@export_group("Material")
## Fricción (0 hielo, 1 goma). Cartón sobre epoxi ~0.6.
@export_range(0.0, 1.5, 0.01) var friccion := 0.6
## Rebote (0 nada, 1 pelota). Cartón casi no rebota.
@export_range(0.0, 1.0, 0.01) var rebote := 0.05
## Rugoso: la fricción del contacto usa la mayor de las dos (agarra más).
@export var rugoso := false
## Absorbente: el rebote se resta en vez de sumarse (golpes secos).
@export var absorbente := true

@export_group("Amortiguación")
## Freno del movimiento en el aire/piso (arcade: corta deslizamientos eternos).
@export_range(0.0, 5.0, 0.01) var amort_lineal := 0.15
## Freno del giro (evita que gire y ruede sin fin).
@export_range(0.0, 10.0, 0.01) var amort_angular := 1.2

@export_group("Multiplicadores (ajuste fino del tipo)")
@export_range(0.1, 5.0, 0.05) var mult_masa := 1.0
@export_range(0.1, 3.0, 0.05) var mult_friccion := 1.0
@export_range(0.0, 3.0, 0.05) var mult_rebote := 1.0
@export_range(0.0, 5.0, 0.05) var mult_amort := 1.0

@export_group("Simulación")
## Detección continua: para cosas chicas y rápidas (no atraviesan el piso).
@export var ccd := false
## Se puede dormir cuando está quieto (siempre true salvo para pruebas).
@export var puede_dormir := true

@export_group("Destrucción (Destruccion.gd)")
## Tipo para Destruccion.gd: "caja", "palet" o "" (no se rompe con el montacargas).
@export var tipo_dest := "caja"
## Velocidad del montacargas (m/s) a la que se rompe en vez de empujarse.
@export_range(0.5, 20.0, 0.1) var dureza := 2.8


func masa_final(extra := 1.0) -> float:
	return maxf(0.05, masa * mult_masa * extra)


var _mat: PhysicsMaterial

## El PhysicsMaterial del perfil (uno solo, compartido por todos los objetos).
func material() -> PhysicsMaterial:
	if _mat == null:
		_mat = PhysicsMaterial.new()
	_mat.friction = friccion * mult_friccion
	_mat.bounce = clampf(rebote * mult_rebote, 0.0, 1.0)
	_mat.rough = rugoso
	_mat.absorbent = absorbente
	return _mat
