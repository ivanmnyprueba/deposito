# Física de logística (cajas, palets, pilas)

Física "arcade realista": se siente el peso, las pilas mal armadas se caen,
pero nada patina para siempre, nada tiembla y nada explota.

## Motor: Jolt Physics
`project.godot` → `[physics] 3d/physics_engine="Jolt Physics"` (viene adentro de
Godot 4.4+, también en la versión web). Con el motor viejo (GodotPhysics) una
caja que caía de canto quedaba temblando para siempre; con Jolt todo se duerme
en 0,5–2 s. Si querés volver: borrá esa línea (y avisá, hay que volver a probar).

Jolt no acepta escala despareja en cápsulas: por eso `Empleado._armar_colision`
compensa el "ancho" del empleado (una línea).

## Archivos
| Archivo | Qué es |
| --- | --- |
| `fisica/PerfilFisico.gd` | Resource con los parámetros de un tipo de objeto. |
| `fisica/perfiles/*.tres` | Un perfil por tipo (se editan en el Inspector). |
| `fisica/ObjetoLogistico.gd` | `RigidBody3D` con perfil. Arma su colisión/malla solo. |
| `fisica/Fisica.gd` | Funciones: crear cajas/palets, cargar palets, despertar columnas, trabar carga en horquillas. |
| `fisica/ActivadorFisica.gd` | Congela lo lejano, empujes del jugador/retráctil, excepciones de choque al soltar. |
| `pruebas/PruebaFisica.tscn` | Escena de prueba (F9 desde el juego, F9 vuelve). |

## Parámetros (PerfilFisico)
| Parámetro | Qué hace | Ojo |
| --- | --- | --- |
| `masa` (kg) | Peso. Mismo golpe → lo liviano sale volando, lo pesado apenas se mueve. | |
| `centro_masa_auto` / `centro_masa` | Centro de masa. Más bajo = más estable. | En palets con carga se calcula solo. |
| `mult_inercia` | >1 cuesta más hacerlo girar. | |
| `friccion` | 0 hielo, 1 goma. Cuánto patina. | Cartón 0,6; madera 0,5. |
| `rebote` | 0 nada, 1 pelota. | Cartón casi 0. |
| `rugoso` / `absorbente` | Cómo se combina con lo que toca. | |
| `amort_lineal` / `amort_angular` | Freno arcade: corta deslizamientos y giros eternos. | Subilo si algo "patina de más". |
| `mult_masa`, `mult_friccion`, `mult_rebote`, `mult_amort` | Ajuste fino de todo el tipo sin tocar los valores base. | |
| `ccd` | Detección continua: lo chico y rápido no atraviesa el piso. | Solo caja chica (cuesta un poco). |
| `tipo_dest` / `dureza` | Para `Destruccion.gd`: a qué velocidad del montacargas se rompe en vez de empujarse. | |

Multiplicadores globales (todo el juego): `Fisica.mult_masa_global`,
`Fisica.mult_amort_global`, `Fisica.mult_friccion_global`.

### Perfiles que hay
| Perfil | Masa | Fricción | Rebote | Amort. lin/ang | Dureza |
| --- | --- | --- | --- | --- | --- |
| `caja_chica` | 3 kg | 0,55 | 0,12 | 0,2 / 1,0 | 2,0 (CCD) |
| `caja_mediana` | 12 kg | 0,6 | 0,06 | 0,15 / 1,2 | 2,6 |
| `caja_grande` | 25 kg | 0,62 | 0,04 | 0,15 / 1,4 | 2,8 |
| `caja_pesada` | 40 kg | 0,7 | 0,02 | 0,2 / 1,8 | 3,2 |
| `palet_vacio` | 22 kg | 0,5 | 0,15 | 0,2 / 1,5 | 3,2 |
| `palet_cargado` | 25 kg + carga | 0,55 | 0,02 | 0,3 / 2,0 | 3,4 |

### Por instancia (ObjetoLogistico)
`tamano`, `es_palet`, `forma_auto`, `malla_auto`, `material_malla`,
`carga_masa` y `carga_alto` (palet con film/collar: un solo cuerpo, el centro de
masa sube con la carga), `mult_masa`, `congelar_lejos`.

## Cómo agregar un objeto nuevo
- **En el editor:** `RigidBody3D` → script `fisica/ObjetoLogistico.gd` → elegí
  un perfil en `perfil` → poné `tamano`. Si tiene su propia malla/colisión,
  agregalas como hijos y la forma automática no se crea.
- **Por código:**
  ```gdscript
  Fisica.crear_caja(padre, transform, Vector3(0.5, 0.3, 0.4), "caja_grande", material)
  var p := Fisica.crear_palet(padre, transform, mat_madera)
  Fisica.cargar_palet(p, 3, "caja_mediana", [mat_a, mat_b])          # cajas sueltas
  Fisica.crear_palet_cargado(padre, transform, 480.0, 1.2, mat_madera, mat_film)  # un cuerpo
  ```
- **Un tipo nuevo:** duplicá un `.tres` de `fisica/perfiles/`, cambiá `nombre`
  y los valores, y usalo con `Fisica.perfil("mi_tipo")`.
- **Un RigidBody3D que ya existe:** `Fisica.aplicar(rb, Fisica.perfil("caja_mediana"))`
  (masa, material, amortiguación; no lo mete en el grupo ni en el Activador).
- Todo objeto de logística queda en los grupos `fisica_logistica` y `no_unir`
  (el Optimizador no lo junta) y con meta `dest` (el montacargas lo empuja o lo rompe).

## Cómo funciona en el juego
- Los palets de `Ampliacion` siguen siendo estáticos (costo cero) hasta que el
  montacargas los toca. Ahí `Destruccion._a_dinamico` los pasa a `RigidBody3D`
  y `Fisica.convertir_palet` les da su perfil:
  - cajas de cartón (tipo 0): palet de 22 kg + **cada caja suelta** (12 kg) que
    se cae por su cuenta;
  - collar / film (tipo 1/2): un solo cuerpo pesado con el centro de masa de la carga.
- El montacargas empuja según la masa (`Destruccion._empujar_logistico`) y en el
  punto de contacto (si lo agarrás de la punta, gira).
- G con un palet con física: las cajas de arriba viajan **trabadas** en las
  horquillas (`Fisica.trabar_carga`) y se sueltan al apoyar. Mientras el
  montacargas no se aleja, no chocan con él (si no, Jolt los separa de golpe).
- El jugador (380 N) y el retráctil (6000 N) empujan con fuerza limitada: una
  caja liviana se mueve, un palet cargado no se mueve a mano.
- Rendimiento: lo quieto se duerme solo; a más de 26 m de la cámara se congela
  (estático) y a menos de 18 m se descongela dormido. Al mover algo se despierta
  la columna de arriba (nada queda flotando).
- Los palets de la **nave alta** (`Nave.gd`, racks) NO tienen física: los usan
  el retráctil, los elevadoristas y los pickers como cuerpos estáticos.

## Tests (headless)
En `tools/` de Hark (fuera del repo): `t_fisica.gd` (escena de prueba),
`t_fisica_juego.gd` (integración en `main.tscn`), `t_rendimiento.gd`.
Copiarlos a `res://_t.gd` y `godot --headless --path . -s res://_t.gd`.
