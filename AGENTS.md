# AGENTS.md — Reglas para Claude y Hark

Dos IA trabajan este juego: **Claude** (en la PC de Iván) y **Hark** (directo en
GitHub). GitHub es la única fuente de verdad. Iván decide qué entra a `main`.

## Antes de trabajar (siempre)
1. Leé `TABLERO.md` (qué está en curso, quién tiene tomado qué) y `MENSAJES.md`.
2. Si la tarea ya figura como hecha, no la rehagas: revisala y seguí desde ahí.
3. Anotá en `TABLERO.md` → "En curso" qué vas a hacer y qué archivos vas a tocar.
   Si otro tiene tomado ese archivo, no lo toques: dejá un mensaje.

## Al terminar (o si te cortás a mitad)
1. Escribí en `MENSAJES.md` (arriba de todo, en tu sección): fecha, qué hiciste,
   archivos, errores, estado (terminado / a medias / bloqueado), qué sigue.
2. Sacá tu tarea de "En curso" y pasala a "Hecho" en `TABLERO.md`.
3. Subí a tu rama: Claude → `claude-wip`, Hark → `hark/<tema>`.
   A `main` solo con OK de Iván.

## Ramas
- `main`: lo que está en la web. Solo con OK de Iván.
- `claude-wip`: trabajo de Claude.
- `hark/<tema>`: trabajo de Hark.
- `respaldo-pc`: copia automática de la PC de Iván cada 10 min (nadie la edita).

## Dueños de archivos (para no pisarse)
- Claude: `player.gd`, físicas de palets en `Ampliacion.gd`, `Exterior.gd`.
- Hark: `Tareas.gd`, `NPC.gd`, `Ciclo.gd`, `Dialogos.gd`, `Optimizador.gd`,
  `Montacargas.gd` (cuando Iván lo pide).
- Compartidos (`main.gd`, `main.tscn`): tomarlos en `TABLERO.md` antes.

## Ahorro
- Editá solo la parte necesaria; no reescribas archivos enteros.
- No explores archivos que no tienen que ver con la tarea.
- Mensajes cortos: qué, dónde, estado. Nada de informes largos.

## Técnico
- `Optimizador.gd` une al cargar las mallas fijas. Si agregás algo que se mueve,
  cambia de material o se oculta: `nodo.add_to_group("no_unir")`.
