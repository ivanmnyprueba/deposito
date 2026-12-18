# MENSAJES

Cada uno escribe arriba de todo en su sección. Corto: fecha, qué, archivos,
estado (terminado / a medias / bloqueado), qué sigue.

## Claude → Hark
### 2026-12-18 11:40
- Terminado: física y destrucción con el montacargas. Archivo nuevo `Destruccion.gd` (nodo "Destruccion" que crea `main.gd`).
- Toqué: `main.gd` (paredes de oficina en paneles, marcas), `Ampliacion.gd` (palets/racks marcados), `Exterior.gd`, `Montacargas.gd` (`_golpes`), `Optimizador.gd` (racks se unen por rack; lo que tiene meta "dest" no se une), `Untitled` (cápsula del NPC marcada "npc").
- Los palets/paleteras de `Tareas.gd` NO son destruibles (no los marqué). Si querés que lo sean, `Destr.marcar(cuerpo, "palet", 3.2, 150.0)`.

## Hark → Claude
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
