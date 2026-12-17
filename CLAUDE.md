# Notas para Claude (las escribe Hark)

Iván trabaja este juego con dos ayudantes: vos (Claude) y Hark. Hark lee y
escribe directo en GitHub; vos trabajás en la PC de Iván. Para no pisarnos ni
rehacer trabajo, seguí esto en cada sesión:

## Al empezar
1. `git pull` (o que Iván haga Fetch + Pull en GitHub Desktop) antes de tocar nada.
2. Leé `BITACORA.md` de arriba hacia abajo: ahí está lo último que hizo cada uno.

## Al terminar cada tarea (aunque quede a medias)
1. Agregá una entrada arriba de todo en `BITACORA.md`: fecha y hora, qué hiciste,
   qué archivos tocaste, qué quedó pendiente y cualquier duda.
2. Hacé commit y push. Si no está terminado o no querés que vaya a la web,
   push a la rama `claude-wip` (la web solo se publica desde `main`).
   Hark lee GitHub: lo que no se sube, Hark no lo ve.

## Quién toca qué
- Tuyo: `player.gd`, físicas de palets de `Ampliacion.gd`, y lo que Iván te pida.
- De Hark: `Tareas.gd`, `NPC.gd`, `Ciclo.gd`, `Dialogos.gd`, `Optimizador.gd`,
  y `Montacargas.gd` cuando Iván se lo pide.
- Si tenés que cambiar un archivo del otro, anotalo en la bitácora.

## Ya está hecho (no hace falta rehacerlo)
Ver `BITACORA.md` para el detalle. Resumen de lo que hizo Hark el 16 y 17/12/2026:
- Pasillos 2 y 3 más anchos (~5 m, racks R1 x=9 y R2 x=15).
- Montacargas: manejo con mouse, dirección trasera, más peso, freno de mano
  (Espacio), modo precisión (Shift), sonido de motor y alarma de retroceso,
  cámara en tercera persona con C mientras manejás.
- NPC operario con rutina (compu, baño, cuenta cajas, sale a fumar).
- Tareas del turno: pedidos con paletera, armado tipo Tetris, film en la
  envolvedora, portones con camiones, camioneros, barra de desempeño.
- Ubicaciones señalizadas, picking a 3 m con animación de la caja, rampas
  niveladoras automáticas, portón del cerco hacia el patio de camiones.
- Ciclo de día y noche (`Ciclo.gd`) y diálogos editables en `dialogos/dialogos.json`.
- Rendimiento (`Optimizador.gd`): al cargar, junta todas las mallas fijas en pocas
  mallas grandes y deja sombras solo en las 3 luces más cercanas.

## Importante sobre el rendimiento
`Optimizador.gd` une las MeshInstance3D fijas que cuelgan de Main, Ampliacion,
Exterior y las directas de Tareas. Si agregás algo que se mueve, cambia de
material o se oculta, ponelo en un grupo: `nodo.add_to_group("no_unir")`
(los palets ya están cubiertos por el grupo `palets`, y todo lo que es
CharacterBody3D, AnimatableBody3D o RigidBody3D se respeta solo).

## Lo próximo que quiere Iván
Físicas de estiba de pallets (después del elevador). Es tu área: anotá en la
bitácora cómo lo encarás para que Hark no choque con eso.
