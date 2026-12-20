class_name ObjetoLogistico
extends RigidBody3D
# Objeto de logística con física: caja, palet vacío, palet cargado, bulto.
#
# Uso en el editor: agregá un RigidBody3D, poné este script y elegí un
# PerfilFisico (res://fisica/perfiles/*.tres). Con "forma_auto" y "malla_auto"
# arma solo la colisión y la malla con el "tamano" que le des.
# Uso por código: Fisica.crear_caja(...), Fisica.crear_palet(...).
#
# No tiene _physics_process: todo lo hace el motor de física. Se duerme solo
# cuando queda quieto y el ActivadorFisica lo congela si estás lejos.

## Perfil del tipo (masa, fricción, rebote, amortiguación...). Si queda vacío usa "caja_mediana".
@export var perfil: PerfilFisico
## Medidas de la caja (m). Para palets se usa la medida estándar 1,2 x 1,0.
@export var tamano := Vector3(0.5, 0.3, 0.4)
## Es un palet: la colisión es tabla + 3 patines (las uñas entran por los huecos).
@export var es_palet := false
## Arma la colisión sola si no tiene CollisionShape3D hijo.
@export var forma_auto := true
## Arma la malla sola si no tiene MeshInstance3D hijo.
@export var malla_auto := true
@export var material_malla: Material

@export_group("Carga unida (palets con film/collar)")
## Kg de mercadería que viaja pegada al palet (film, collar). 0 = palet vacío.
@export_range(0.0, 3000.0, 1.0, "suffix:kg") var carga_masa := 0.0
## Alto de esa carga sobre el palet: sube el centro de masa (más alto = vuelca más fácil).
@export_range(0.0, 3.0, 0.01, "suffix:m") var carga_alto := 0.0

@export_group("Ajuste de esta instancia")
## Multiplica la masa del perfil solo para este objeto.
@export_range(0.1, 5.0, 0.05) var mult_masa := 1.0
## El ActivadorFisica lo congela (estático, costo cero) cuando la cámara está lejos.
@export var congelar_lejos := true


func _ready() -> void:
	Fisica.preparar(self)
