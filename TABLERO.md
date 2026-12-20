# TABLERO

## En curso
| Quién | Tarea | Archivos tomados | Desde |
| --- | --- | --- | --- |
| — | — | — | — |

## Próximo (lo pide Iván)
- Físicas de estiba de pallets: la tomó **Hark** (Iván, 2026-12-19: "TOMALO VOS Y AVISA"). Hecho en rama `hark/fisica-logistica`, espera OK de Iván. Falta probar jugando (sensación, FPS web).
- Confirmar si el juego va fluido después de la optimización → Iván.

## Bugs conocidos
- `Untitled.glb` aparece inclinado en el pasillo cerca del spawn.
- La zorra del pasillo 2 se mete dentro de un palet.
- `Ampliacion._limpiar_original` es frágil (borra por posición).
- Filtro VHS (`vhs.gdshader`) existe pero no está conectado.

## Hecho (resumen, lo más nuevo arriba)
- 2026-12-20 Hark (rama `hark/fisica-mundo`, sin merge): FÍSICA EN EL JUEGO
  NORMAL. Props (sillas, monitores, archivero, cajas sueltas, conos, tacho,
  zorras, tambores, armarios, cajones, pilas de palets) quietos = costo cero,
  al tocarlos (jugador, empleados, montacargas, retráctil) se mueven según su
  masa. Racks de la nave sin piso: el palet se apoya en los largueros; bien
  puesto queda, muy adentro/afuera se cae (cartón en cajas, film en bloque).
  Doc: `FISICA.md`. Toqué de Claude: `player.gd` (`vel_deseada`, 2 líneas),
  `Ampliacion.gd` (`_utileria`, `_zorra`, `_cono`, `_tambor`, `_armario`,
  `_soltar`), `Exterior.gd` (`_objetos`, `_cono`), `Destruccion.gd`
  (`_a_dinamico`, 2 líneas). Compartido: `main.gd` (`_silla`, `_escritorio`,
  archivero, `_crear_cajas_sueltas`). Mío: `Nave.gd`, `Retractil.gd`, `Tareas.gd`, `fisica/`.
- 2026-12-19 Hark (rama `hark/fisica-logistica`, sin merge): FÍSICA DE LOGÍSTICA.
  Motor Jolt. `fisica/` (PerfilFisico + perfiles .tres, ObjetoLogistico,
  Fisica, ActivadorFisica), escena de prueba `pruebas/PruebaFisica.tscn` (F9).
  Palets de Ampliacion: al empujarlos, cajas sueltas que caen por separado o
  bulto pesado con centro de masa real; G lleva la carga trabada. Doc: `FISICA.md`.
  Toqué de Claude: `Ampliacion.gd` (`_palet`, `_agarrar`, `_soltar`),
  `Destruccion.gd` (`_empujar`, `_empujar_logistico` nuevo, `_a_dinamico`,
  `_al_cambiar_sueno`, `_despertar`), `Empleado.gd` (1 línea, Jolt).
  Compartido: `project.godot` (motor). Mío: `Tareas.gd` (F9, `caja_cae`), `Optimizador.gd`.
- 2026-12-19 Hark (rama `hark/canal-recepcion`): CANAL DE RECEPCIÓN de 8 lugares
  (pasillo 1, al lado del portón 1). Recepcionás ahí y el palet recibe una
  posición alta (C/D) para el retráctil. Pickers vacían el nivel A (se llevan
  el vacío) → reposición de arriba hacia abajo. Pedidos con cajas sueltas y
  palets completos del nivel A. Compañeros (Gonzalo, Richard) hacen las tareas
  que esperan más de 90 s. Camión abierto en el patio: descarga lateral con la
  Hangcha. Controles: WASD, mouse ↕ uñas, cámara de reversa manteniendo S 1 s.
- 2026-12-19 Hark (rama `hark/retractil`): retráctil tipo Jungheinrich
  (`Retractil.gd`): gira sobre el eje, mástil retráctil, uñas manuales (entrar
  en los huecos, mouse ↕ sube/baja, clics inclinan), cámara fija al frente y
  atrás en reversa, techo de rejilla. La Hangcha pasa al patio, con volante
  por mouse, cámara fija y techo de rejilla. Palets de la nave con huecos.
- 2026-12-19 Hark: CANAL de recepción (Q sobre un palet recibido) y 2
  elevadoristas NPC (`Elevadorista.gd`: Gonzalo y Richard) que lo buscan y lo
  estiban arriba en la nave. Pickers que vacían el nivel A → reposición de
  arriba hacia abajo. Merge de `claude-wip` (empleados, racks resistentes).
- 2026-12-19 Hark (rama `hark/nave-alta`): NAVE ALTA nueva al fondo (`Nave.gd`):
  galpón de 8,5 m, 5 pasillos N1-N5, racks de 4 niveles (A piso, B 1,9, C 3,8,
  D 5,7 m), ~300 palets livianos. Tareas de reposición (alto → picking) y
  ubicación (playa de ingreso → rack). Pedidos con palets completos de la nave
  y plan de carga del camión (lugares numerados, el fondo primero). Montacargas
  con mástil telescópico (6,2 m en la nave, 2,4 m afuera). Sin salto con la
  paletera (`player.gd`: `sin_salto`, mínimo).
- 2026-12-19 Claude (rama `claude-wip`): 4 empleados nuevos (`Empleado.gd`, `Empleados.gd`, `CarroPedidos.gd`): Nacho (cafetero), Ramiro (pedidos), Beto (barrendero), Márquez (supervisor). Hablás con la Q. Son destruibles.
- 2026-12-17 Hark (rama `hark/pedidos-recepcion`): estiba vista desde arriba
  mientras armás el pedido (`Estiba.gd`, física de apoyo, riesgo, HEAVY,
  sacar cajas), cajas que se caen al doblar/frenar, recepción con remito
  (contar/revisar y firmar), interacción por mirada, menos tirones
  (sombras fijas + precarga de materiales). Envolvedora = solo film.
- 2026-12-17 Hark: rendimiento (`Optimizador.gd`, sombras en 3 luces cercanas).
- 2026-12-17 Hark: pedidos con ubicaciones señalizadas, picking a 3 m con
  animación, rampas automáticas, portón del cerco al patio de camiones.
- 2026-12-17 Hark: cámara 3ª persona del montacargas (C), día/noche, diálogos
  editables (`dialogos/dialogos.json`).
- 2026-12-17 Hark: montacargas realista, pasillos 2 y 3 de ~5 m.
- 2026-12-17 Hark: NPC operario con rutina; tareas del turno (pedidos, Tetris,
  film, camiones, camioneros, desempeño).
- 2026-12-17 Claude: exterior (fachada, explanada, cerco, estacionamiento).
- 2026-12-16 Iván/Claude: operario en 3ª persona (C), animación de caminar.

- 2026-12-19 22:58 Hark: rama hark/retractil-modos (Retractil.gd): modo traslado/carga con Tab (giro 180° sobre el eje), A/D parado gira en el lugar. Sin merge, espera OK de Iván.

- 2026-12-19 23:12 Hark: rama hark/retractil-vista: Tab ya no gira el equipo, solo da vuelta al operario (en cualquier momento). Sin merge.

- 2026-12-19 23:35 Hark: retractil-vista + imán de entrada (palet/hueco libre), láser en uñas, cámara que no entra en racks (1ª y 3ª persona). Merge a main con OK de Iván.
