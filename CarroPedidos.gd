extends Node3D
# Carro con una plataforma donde los empleados dejan cajas.
# Cuando junta 6 cajas, se "despacha" (se vacía) y vuelve a empezar.

const Destr := preload("res://Destruccion.gd")
var cajas: Array = []
var mat_carton: StandardMaterial3D


func _ready() -> void:
	add_to_group("no_unir")
	mat_carton = StandardMaterial3D.new()
	mat_carton.albedo_color = Color(0.72, 0.55, 0.35)
	mat_carton.roughness = 0.9
	var mat_met := StandardMaterial3D.new()
	mat_met.albedo_color = Color(0.3, 0.32, 0.36)
	mat_met.metallic = 0.5
	mat_met.roughness = 0.5
	_caja(Vector3(0, 0.40, 0), Vector3(1.0, 0.05, 0.7), mat_met, true)       # plataforma
	for x in [-0.45, 0.45]:
		for z in [-0.3, 0.3]:
			_caja(Vector3(x, 0.19, z), Vector3(0.05, 0.38, 0.05), mat_met, false)   # patas
	_caja(Vector3(-0.48, 0.85, 0), Vector3(0.04, 0.9, 0.6), mat_met, false)        # manija


func _caja(pos: Vector3, tam: Vector3, mat: Material, con_cuerpo: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	if con_cuerpo:
		var cuerpo := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = tam
		cs.shape = bs
		cuerpo.add_child(cs)
		mi.add_child(cuerpo)
	return mi


func sumar_caja() -> void:
	if cajas.size() >= 6:
		for c in cajas:
			if is_instance_valid(c):
				c.queue_free()
		cajas.clear()
	var i := cajas.size()
	var col := i % 3
	var fila := i / 3
	var mi := _caja(Vector3(-0.28 + col * 0.28, 0.58 + fila * 0.3, 0.0), Vector3(0.26, 0.26, 0.5), mat_carton, false)
	mi.rotation_degrees.y = randf_range(-6.0, 6.0)
	cajas.append(mi)
