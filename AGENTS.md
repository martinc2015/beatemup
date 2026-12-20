# AGENTS.md

## Identidad y estructura

Sombra del Eclipse es un beat ’em up arcade en Godot. El repositorio de trabajo es `tortugas/beatemup` (`https://github.com/martinc2015/beatemup`), rama `main`. Se usa Godot 4.7.2.

- `ninja/`: proyecto Godot editable. `ninja/project.godot` define el arranque y renderizadores. `ninja/src/main.gd` coordina partida, mundo y cámaras; `fighter.gd` contiene movimiento, estados y combate; `view.gd` dibuja escenarios e interfaz; `routes.gd` y `tuning.gd` definen rutas y parámetros; `qa.gd` ejecuta QA dentro del proyecto.
- `ninja/assets/`: gráficos y audio. Reutilizar recursos y respetar sus importaciones.
- `dist/Sombra del Eclipse.exe`: ejecutable Windows.
- `docs/`: web de GitHub Pages, publicada desde `main` y `/docs`; incluye los recursos web exportados.
- `dev/`: laboratorio, pruebas, benchmarks y supervisión. `evidencias/`: capturas, logs y resultados. `PROGRESO.md`: checkpoint vigente.

## Ejecución, exportación y pruebas

Desde la raíz `beatemup`, Godot 4.7.2 puede abrirse con F5 desde el editor. Para web, servir `docs/` con `python -m http.server 8000 --directory docs`.

Comandos locales existentes:

- QA con escenarios visuales: `python dev/shinobi_lab.py run ID LADO ESCENARIO --seconds 8 --scale 1 --res 960x540`. `--benchmark` omite la grabación; `--nocapture` omite capturas.
- Regresión de campaña y jugabilidad: `python -B dev/regresion.py`; estilo Eclipse: agregar `--heavy`.
- Benchmark real a 1080p: `python -B dev/fluidez.py ID --runs 3 --seconds 15`.
- Prueba enfocada de colisión, contacto, hitstop y entradas, con Godot 4.7.2 disponible: `godot --headless --path ninja --fixed-fps 120 --script ../dev/combate.gd -- --mute --no-save`.
- Prueba de escritorio del ejecutable: `python -B dev/shinobi_smoke.py "dist/Sombra del Eclipse.exe" evidencias/ninjas/smoke`.
- Exportar Windows desde `beatemup/ninja`: `godot --headless --path . --export-release "Windows x64" "../dist/Sombra del Eclipse.exe"`. Las plantillas 4.7.2 deben estar instaladas. Revisar `ninja/export_presets.cfg` antes de actualizar la web o cualquier salida.

Consultar `dev/shinobi_lab.py --help`, `dev/fluidez.py --help` y `dev/regresion.py --help` si cambian sus argumentos. No afirmar resultados de pruebas sin ejecutar el comando.

## Objetivos permanentes

Mantener 120 FPS estables a 1080p en Radeon RX 6600. Buscar una imagen moderna de arcade, superior a SNES, con animaciones fluidas y diversas, combate responsivo y preciso, audio original de calidad, sectores, enemigos y jefes con identidad propia. Preservar calidad gráfica y sonora y evitar regresiones de rendimiento.

## Reglas de desarrollo y pruebas

No rehacer el proyecto. Conservar las mejoras existentes y continuar desde `PROGRESO.md`. Reutilizar assets, skills, scripts y librerías instaladas. Hacer cambios concretos, probar las funciones afectadas y revisar capturas antes y después de cambios visuales. Comprobar colisiones, combos, enemigos, jefes y progresión cuando los cambios los afecten; medir FPS, tiempos de fotograma y memoria cuando el rendimiento pueda variar. Pruebas repetidas verifican resultados y no cuentan como iteraciones.

Antes de editar, comprobar si hay supervisión activa mediante `dev/loop.lock`, `dev/STOP_LOOP`, procesos `dev/loop_supervisor.ps1` o `dev/loop_worker.py`, y `dev/loop_state.json`. No iniciar un ciclo paralelo ni interferir con procesos externos. Las importaciones del editor Godot pueden cambiar archivos `.import`; no incluir cambios incidentales sin revisarlos y comprenderlos.

No modificar otros proyectos del workspace. Mantener checkpoints breves en `PROGRESO.md` con avances, pruebas, errores y tareas pendientes.

## Continuidad, supervisor y dashboard

Al iniciar, leer este archivo y `PROGRESO.md`, revisar `git status`, rama, versión de Godot y supervisor. Reanudar desde el checkpoint más reciente sin repetir trabajo ya completado.

`INICIAR_LOOP.cmd` inicia el supervisor de PowerShell y el dashboard local. `dev/loop_supervisor.ps1` administra ciclos, límite de tiempo, estado, bloqueo y verificaciones finales. `dev/loop_worker.py` es el trabajador local alternativo. `DETENER_LOOP.cmd` crea `dev/STOP_LOOP`; el supervisor finaliza el ciclo actual y libera el bloqueo. El estado queda en `dev/loop_state.json`, y `dev/dashboard_server.py` sirve el dashboard en `http://127.0.0.1:8765`. Si lock, estado y procesos discrepan, no borrar bloqueos ni terminar procesos a ciegas.

## Tokens

Evitar releer archivos ya inspeccionados. Agrupar inspecciones y usar scripts locales para tareas repetibles. Preferir cambios efectivos a explicaciones largas. Ajustar alcance a la cuota disponible y guardar un checkpoint antes de interrupciones.

## Git y publicación

Verificar que el checkout sea `tortugas/beatemup`, preservar todo cambio local y revisar `git status` antes de preparar archivos. Consultar rama y remoto con `git remote -v` y `git ls-remote origin` antes de publicar. Nunca usar force push. No pisar cambios remotos: actualizar la información y comprobar si el commit local es fast-forward; ante divergencia, conservar ambos historiales y resolverla sin descartar trabajo.

Recompilar Windows solo cuando corresponda a cambios del juego. Actualizar `docs/` solo cuando corresponda a una exportación web, respetando su base y delta descritos en `README.md`. Evitar binarios pesados si el flujo del repositorio no los necesita. Registrar hash del commit y resultado del push.

## Cierre

Terminar cuando el código/documento afectado esté funcional, las pruebas realmente ejecutadas pasen, las mejoras sean comprobables, `PROGRESO.md` quede actualizado y los pendientes se indiquen. No terminar prematuramente tareas de varias iteraciones.


## Skills obligatorias

Antes de cada bloque de desarrollo (y cuando una tarea lo requiera), consultar skills en `.opencode/skills/`:

- `modern-beatemup` (siempre para este proyecto)
- `game-feel`, `game-visuals`, `create-game-assets`, `performance-optimization`
- `godot-animation`, `godot-shaders`, `godot-2d-gameplay`, `godot-fundamentals`, `godot-ui`
- `game-ai`, `audio-design`, `level-design`, `game-ui-ux`, `shader-programming`
- `fx-craft`, `ui-craft`

Registro/licencias: `.opencode/skills/NOTICE.md`. Aplicar sus t?cnicas en cambios reales (no solo instalarlas).
