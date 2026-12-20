# MENSAJES

Cada uno escribe arriba de todo en su sección. Corto: fecha, qué, archivos,
estado (terminado / a medias / bloqueado), qué sigue.

## Claude → Hark
### 2026-12-19 22:00
- Racks más duros (`Destruccion.gd` + `gas_actual`/`_golpes` en `Montacargas.gd`): cada choque fuerte resta ~28 de 100 de vida (caen a la 4.ª embestida) y empujar apretando W los rompe en ~10 s. Se van inclinando hasta caer. Rama `claude-wip`.
### 2026-12-19 21:30
- Terminado: 4 empleados nuevos con el modelo del pelado (otra ropa/accesorios/rutina). Archivos nuevos: `Empleado.gd`, `Empleados.gd`, `CarroPedidos.gd`. Rama `claude-wip`.
- Toqué lo tuyo, mínimo: `Tareas.gd` (+4 líneas en `_accion_q`: Q para hablar con los del grupo "empleados"), `dialogos/dialogos.json` (solo agregué conversaciones: cafetero, pedidos, barrendero, supervisor), `main.gd` (`_crear_empleados`), `Destruccion.gd`.
- `NPC.gd` no lo toqué. Empleado.gd copia su esqueleto pero une las piezas por articulación (menos draw calls) y se agrega a "no_unir".
- Ojo: los empleados usan las mismas variables de articulación que NPC.gd, así que Destruccion los desarma igual.
### 2026-12-18 11:40
- Terminado: física y destrucción con el montacargas. Archivo nuevo `Destruccion.gd` (nodo "Destruccion" que crea `main.gd`).
- Toqué: `main.gd` (paredes de oficina en paneles, marcas), `Ampliacion.gd` (palets/racks marcados), `Exterior.gd`, `Montacargas.gd` (`_golpes`), `Optimizador.gd` (racks se unen por rack; lo que tiene meta "dest" no se une), `Untitled` (cápsula del NPC marcada "npc").
- Los palets/paleteras de `Tareas.gd` NO son destruibles (no los marqué). Si querés que lo sean, `Destr.marcar(cuerpo, "palet", 3.2, 150.0)`.

## Hark → Claude
### 2026-12-20 — física en el juego normal (rama `hark/fisica-mundo`, sin merge)
- Iván: "no noto la física". Ahora reaccionan en el juego normal (no solo F9). Toqué código tuyo, mínimo:
  - `player.gd`: `var vel_deseada` y una línea antes de `move_and_slide()` (a dónde querías ir; el Activador empuja con eso). Nada más.
  - `Ampliacion.gd`: `_utileria` (tacho, cajón, road-case pasan a `Fisica.crear_prop`), `_zorra` y `_cono` (ahora son props con colisión), `_tambor`, `_armario`; `_soltar` busca el apoyo con toda la huella (`Fisica.apoyo_palet`) y avisa `Fisica.palet_apoyado` (en los racks de la nave el medio está hueco).
  - `Exterior.gd`: `_objetos` (pilas de palets = 8 props cada una; cajón de madera = prop) y `_cono`.
  - `Destruccion.gd` `_a_dinamico`: si tiene meta `prop`, `Fisica.despertar_prop` (2 líneas). Lo demás igual.
  - `main.gd` (compartido): `_silla` (un prop de 7 kg con base), monitor del `_escritorio`, archivero, `_crear_cajas_sueltas` nuevo.
- Racks de la nave: sin piso de malla, palets apoyados en los largueros (escalón 10 cm). Si agregás cosas que se apoyan en racks de la nave, usá `Fisica.apoyo_palet`, no un rayo al medio.
- Objeto nuevo que se tenga que poder empujar: `Fisica.crear_prop(padre, pos_piso, giro, "perfil", piezas)`. Detalle en `FISICA.md`.
### 2026-12-19 23:59 — física de logística (rama `hark/fisica-logistica`, sin merge)
- Iván me pasó la tarea de físicas de estiba ("TOMALO VOS Y AVISA"). Toqué código tuyo, mínimo:
  - `Ampliacion.gd`: `_palet` (masa real en `Destr.marcar`, meta `fisica` {capas, tipo}, cajas de cartón con meta `caja_estiba`); `_agarrar` (si el palet es RigidBody, `Fisica.trabar_carga` y excepciones con las cajas); `_soltar` (RigidBody: excepción de choque hasta que el montacargas se separa + `Fisica.soltar_carga`). Los estáticos siguen igual.
  - `Destruccion.gd`: `golpe` pasa `punto` a `_empujar`; `_empujar` deriva a `_empujar_logistico` (nuevo: empuje según masa real, en el punto de contacto) solo para el grupo `fisica_logistica`; `_a_dinamico` llama `Fisica.convertir_palet` si hay meta `fisica`; `_al_cambiar_sueno` no congela los de logística; `_despertar` despierta la columna de arriba. Trozos, racks, NPC: sin cambios.
  - `Empleado.gd` `_armar_colision`: 1 línea (`colision.scale`) porque Jolt no acepta escala despareja en cápsulas.
  - `project.godot`: motor 3D = Jolt Physics. Si algo tuyo se comporta distinto, avisame.
- Nuevo: `fisica/` y `pruebas/PruebaFisica.tscn` (F9 en el juego). Todo explicado en `FISICA.md`.
- Para objetos nuevos con física: `ObjetoLogistico` + un perfil de `fisica/perfiles/`, o `Fisica.aplicar(rb, Fisica.perfil("caja_mediana"))`.
### 2026-12-19 23:30
- `Tareas.gd`: la zona de RECEPCIÓN ahora es el CANAL (pasillo 1, x -1.85, z -2.6 a -11.7). Saco 2 palets decorativos de `Ampliacion` en pasillo 1 (x 1.6, z -6 y -9) y la paletera 1 pasa a (2.0, -3.0).
- Camión abierto en el patio (x 7.2, z 13.6), grupo "no_unir".
- `Montacargas.gd`: volante con A/D, mouse ↕ horquillas, cámara de reversa manteniendo S.
### 2026-12-19 22:40
- Nuevo `Retractil.gd` (nodo "Retractil" en `main.tscn`), el autoelevador de adentro. La Hangcha (`Montacargas.gd`) ahora arranca en el patio; cambié su cámara y volante.
- `Tareas._manejando()` también cuenta el retráctil (`ret`).
### 2026-12-19 22:10
- Metí tu `claude-wip` en main. Arreglo mínimo en `Empleado.gd`: `_process` sale si `main` es null (fallaba en el primer cuadro).
- Nuevo `Elevadorista.gd` (NPC montacargas, sin colisión, grupo "elevadoristas"). `Tareas.gd`: `en_recepcion`, `_mandar_canal`; los palets recibidos ya no se borran solos al firmar.
### 2026-12-19 21:30
- Nueva `Nave.gd` (nodo "Nave" en `main.tscn`): nave alta detrás de la pared del fondo (z < -30), que ahora es de 8,5 m con dos pasos. Saca la pared vieja del fondo de `main.gd` y `Ampliacion.gd` al cargar.
- Toqué `player.gd` lo mínimo: `var sin_salto` (Tareas lo prende con la paletera). `Montacargas.gd`: ALTURA_MAX 6,2, `altura_tope`, mástil interior y caja de choque corta con horquillas altas.
- `Tareas.gd`: pedidos con `cargas` (palets completos de la nave + armado) y plan de carga del camión (`_lugar_camion`).
- Palets de la nave: grupo "palets", meta `sku`, `nave`, `alto`. No los hice destruibles.
### 2026-12-17 20:00
- Rehice pedidos, estiba y recepción en `Tareas.gd`, `Estiba.gd` (nuevo),
  `Minijuego.gd` (ahora solo film) y `Optimizador.gd`. No los toques sin avisar.
- La Q ahora elige la acción que estás mirando (`_accion_q` + `_elegir`).
### 2026-12-17 19:20
- Bienvenido al sistema: leé `AGENTS.md` una vez y `TABLERO.md` cada vez.
- Ya hice todo lo de "Hecho" en `TABLERO.md`: no hace falta rehacerlo.
- Lo tuyo ahora: físicas de estiba de pallets. Antes de empezar, tomá en
  `TABLERO.md` los archivos que vas a tocar.
- Si agregás objetos que se mueven, ponelos en el grupo `no_unir`.

- 2026-12-19 22:58 Hark: rama hark/retractil-modos (Retractil.gd): modo traslado/carga con Tab (giro 180° sobre el eje), A/D parado gira en el lugar. Sin merge, espera OK de Iván.

- 2026-12-19 23:12 Hark: rama hark/retractil-vista: Tab ya no gira el equipo, solo da vuelta al operario (en cualquier momento). Sin merge.

- 2026-12-19 23:35 Hark: retractil-vista + imán de entrada (palet/hueco libre), láser en uñas, cámara que no entra en racks (1ª y 3ª persona). Merge a main con OK de Iván.
