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
| `fisica/ActivadorFisica.gd` | Congela lo lejano, tope de despiertos, empujes del jugador / empleados / retráctil / montacargas, excepciones de choque al soltar. |
| `fisica/PaletTemporal.gd` | Física temporal de los palets "lógicos" (nave y canal): si quedan bien, vuelven a estáticos; si no, se caen. |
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
| `silla` | 7 kg (c. de masa 0,3 m) | 0,45 | 0,05 | 1,2 / 1,6 | 2,6 |
| `monitor` | 5 kg | 0,6 | 0,05 | 0,8 / 2,5 | 1,8 |
| `cono` | 1,5 kg | 0,7 | 0,2 | 0,6 / 2,0 | 6,0 |
| `tacho` | 12 kg | 0,55 | 0,08 | 0,8 / 2,5 | 2,6 |
| `archivero` | 70 kg (inercia x1,5) | 0,6 | 0,02 | 0,6 / 3,0 | 3,0 |
| `cajon` | 80 kg | 0,65 | 0,02 | 0,5 / 3,0 | 3,2 |
| `armario` | 120 kg (inercia x1,5) | 0,6 | 0,02 | 0,5 / 3,0 | 3,4 |
| `zorra` | 70 kg | 0,35 | 0,05 | 0,8 / 3,0 | 4,0 |
| `tambor` | 180 kg | 0,55 | 0,05 | 0,4 / 2,0 | 3,4 |

Los props tienen el centro de masa fijo (`centro_masa`), medido desde el piso
(el origen del prop está en el piso, al centro de la base).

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
### Props: todo lo que se puede mover (sillas, cajas, conos...)
Un **prop** es un `StaticBody3D` común (costo cero, no se simula) con meta
`prop` = nombre del perfil. Cuando algo lo toca se convierte en `RigidBody3D`
con su perfil (`Fisica.despertar_prop`) y queda como objeto de logística: se
duerme solo y el Activador lo congela si estás lejos.
- Crear: `Fisica.crear_prop(padre, pos_piso, giro_y, "silla", piezas, masa)`;
  `piezas` = `[{"pos","tam","mat"}]` + opcionales `"col": false` (solo se ve),
  `"oculta": true` (solo colisión), `"malla"`, `"forma"`, `"rot"`.
- Marcar uno que ya existe: `Fisica.marcar_prop(cuerpo, "cajon", 120.0)`.
- Lo despiertan: el jugador, los empleados (NPC), el montacargas (por
  `Destruccion._a_dinamico`), el retráctil, y algo que se mueve abajo
  (`Fisica.despertar_columna` también despierta props estáticos de arriba).

| Dónde | Props |
| --- | --- |
| Oficina / sala (`main.gd`) | 10 sillas, 2 monitores sobre los escritorios, archivero, 5 cajas de cartón sueltas |
| Depósito viejo (`main.gd`) | 3 cajas de cartón contra la pared de atrás |
| Ampliación (`Ampliacion.gd`) | 4 conos, tacho con bolsa, cajón de herramientas, road-case, 3 zorras, 4 tambores, 2 armarios |
| Afuera (`Exterior.gd`) | 4 conos, cajón de madera, 2 pilas de 8 palets vacíos (cada palet es un prop: la pila vuelca) |
| Ampliación, palets con mercadería | ya estaban: pasan a física al tocarlos (ahora también con el cuerpo) |

### Empujar con el cuerpo (`ActivadorFisica.gd`)
El jugador guarda `vel_deseada` (a dónde quería ir antes de chocar) y el
Activador le da al objeto un empujón en el punto de contacto:
`objetivo = tu velocidad × K_PERSONA × M_REF / (M_REF + masa)`, con fuerza
máxima 380 N, y nunca más arriba de `ALTURA_EMPUJE` (0,55 m) ni del 60 % del
alto del objeto (las cosas altas giran y se corren, no se vuelcan por un roce).
Medido: silla 7 kg 0,5–0,9 m y ~20° si le das de costado; rozándola 0,07–0,1 m;
caja 12 kg 0,7 m; caja 3 kg 1 m y 26°; cajón 80 kg y archivero 70 kg ~0.
| Perilla | Valor | Qué hace |
| --- | --- | --- |
| `K_PERSONA` | 0,75 | Cuánto de tu velocidad le pasa a algo liviano. |
| `M_REF` | 20 kg | Con esta masa el objeto sale a la mitad de eso. |
| `ALTURA_EMPUJE` | 0,55 m | Tope de altura del empujón (menos = vuelca menos). |
| `EMPUJADORES` | jugador 380 N, retráctil 6000 N, montacargas 9000 N | Fuerza máxima. |
| `FUERZA_NPC` | 260 N | Empleados caminando (cada 0,1 s miran qué tocan). |
| `MAX_DESPIERTOS` | 40 | Más que esto despiertos: los lentos se duermen. |
| `T_MAX_DESPIERTO` | 20 s | Alguno despierto y lento hace tanto: a dormir (no tiembla). |

### Montacargas y retráctil
- Montacargas (Hangcha): props y palets de Ampliación por `Destruccion.golpe`
  (empuje según masa, o se rompen arriba de su `dureza`). Palets de la nave /
  del canal: por el Activador (física temporal, abajo).
- Retráctil: empuja props y cajas (6000 N) y golpea palets de la nave / canal.
- Golpe a un palet de la nave o del canal (más de `V_GOLPE_PALET` = 0,45 m/s):
  se le da `K_GOLPE_PALET` (0,55) de tu velocidad según masas, se mueve unos
  cm (1,4 m/s de culata: 0,2 m) y vuelve a quedar estático donde quedó.

### Racks de la nave (`Nave.gd`) y `PaletTemporal.gd`
- **Sin piso de malla**: el palet se apoya en los dos largueros (adelante y
  atrás), que tienen un escalón de apoyo de `APOYO_VIGA` = 10 cm. Tolerancia
  de profundidad ~±11 cm: más adentro o más afuera, se cae.
- Los palets de la nave y del canal siguen siendo `StaticBody3D` (los usan el
  retráctil, Gonzalo/Richard, los pickers y los pedidos). Cuando el retráctil
  o el montacargas apoya uno **en altura** (`Fisica.palet_apoyado`) y saca las
  uñas, o cuando lo golpean (`Fisica.golpear_palet`), se crea un "doble"
  `RigidBody3D` y el palet lo sigue. Mientras tanto tiene meta `en_prueba`
  (`Nave.slot_de` no lo da por ubicado todavía).
  - Se asienta derecho → vuelve a ser estático (el MISMO nodo) y se borra el doble.
  - Se inclina más de 9° o baja más de 18 cm → **se cayó**: sale del grupo
    `palets` (nadie lo usa más), queda como objeto de logística en el grupo
    `palets_caidos`, `Nave.palet_caido` avisa (−3 puntos). Cartón (`carga_tipo`
    = "suelta"): cada caja cae por su cuenta (máx. 24). Film / bidones / cajón:
    un solo bloque.
- "Muy adentro" pasa así en el juego: levantás el palet con las uñas metidas a
  medias (queda en la punta: el HUD dice "¡en la punta de las uñas!") y lo
  metés hasta que el mástil topa el larguero.
- Para apoyar se prueba toda la huella del palet (`Fisica.apoyo_palet`), no
  un rayo al medio (el medio del rack está hueco).

| Perilla (`PaletTemporal.gd`) | Valor |
| --- | --- |
| `INCLINACION_CAIDA` / `BAJADA_CAIDA` | 9° / 0,18 m |
| `KG_POR_M` (kg por m de alto de carga) | suelta 160, bloque 300, bidones 450, cajón 360 |
| `MAX_CAJAS` | 24 |
| `T_MAX` | 6 s simulando como mucho |

### Rendimiento
- Lo quieto se duerme solo; a más de 26 m de la cámara se congela (estático)
  y a menos de 18 m se descongela dormido. Los props quietos ni siquiera son
  cuerpos rígidos. Al mover algo se despierta la columna de arriba.
- Medido (`t_rend3.gd`, tiempo real por cuadro, `--fixed-fps 60`): spawn
  0,76–0,80 ms (antes 0,71); caminando contra sillas 0,8–1,4 ms (antes
  0,7–1,2); cayendo 2 palets del rack con 24 cajas 1,0 ms (14 despiertos).

## Tests (headless)
En `tools/` de Hark (fuera del repo): `t_fisica.gd` (escena de prueba),
`t_fisica_juego.gd` (palets de Ampliacion en `main.tscn`), `t_props.gd`
(jugador contra sillas/cajas/cono/archivero), `t_rack.gd` (retráctil: bien
puesto queda, mal puesto se cae), `t_choques.gd` (montacargas, retráctil,
empleado), `t_npc_caida.gd` (rutinas 75 s después de caídas), `t_rend3.gd`
(rendimiento; correr con `--fixed-fps 60`), `t_ret.gd`, `t_iman.gd`.
Copiarlos a `res://_t.gd` y `godot --headless --path . -s res://_t.gd`.
Con `DBG_FISICA=1` en el entorno, `PaletTemporal` y los empujes de empleados
escriben lo que hacen.
