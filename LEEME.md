# Sombra del Eclipse

Juego arcade de combate lateral para Windows x64. Elegí un estilo de combate y recorré cuatro sectores hasta enfrentarte al Regente del Eclipse.

## Jugar

Abrí [JugarSombra.cmd](JugarSombra.cmd) o [Sombra del Eclipse.exe](dist/Sombra%20del%20Eclipse.exe). El ejecutable se puede copiar a otra carpeta. De forma predeterminada, el juego arranca en una ventana con calidad gráfica alta, música y efectos. Pulsá M para silenciar o volver a activar el sonido.

| Acción | Tecla |
|---|---|
| Mover y cambiar de carril | Flechas o WASD |
| Correr | Tocá dos veces Izquierda o Derecha (también A o D) y mantené el segundo toque |
| Atacar y encadenar golpes | Z, J o 0 del teclado numérico |
| Saltar | X, K, punto o punto del teclado numérico |
| Atacar en el aire | Cualquier tecla de ataque durante un salto |
| Usar la técnica cuando haya concentración | C, L o 3 del teclado numérico |
| Esquivar | V, Shift o 1 del teclado numérico |
| Lanzar un shuriken | Enter, Intro del teclado numérico, F o U durante la partida |
| Recoger un objeto cercano | E. Si pasás por encima, lo recogés automáticamente cuando podés usarlo |
| Iniciar, reanudar o continuar | Espacio, Enter o Intro del teclado numérico |
| Pausar o reanudar | Espacio, Esc o P |
| Reiniciar desde pausa o resultados | R |
| Cambiar el límite de FPS entre 60, 120 y sin límite | F10 |
| Alternar pantalla completa y ventana | F11 |
| Silenciar o habilitar audio | M |

## Editar y probar

Importá [ninja/project.godot](ninja/project.godot) en Godot 4.7.2 y ejecutá el proyecto con F5. Para compilar, instalá las plantillas de esa misma versión y usá el preset **Windows x64**.

Para alojar el juego en una web, extraé [Sombra del Eclipse - Web.zip](Sombra%20del%20Eclipse%20-%20Web.zip) en la carpeta pública de tu hosting. Mantené `index.html` y los demás archivos juntos. Para volver a exportar, usá el preset **Web** y elegí `index.html` como nombre de salida.

`JugarSombra.cmd --mute` bloquea la salida de sonido y evita escribir ajustes o récords durante una prueba. El laboratorio automatizado se ejecuta con `python dev/shinobi_lab.py`. La prueba con entradas de teclado y ratón sobre el binario usa `python dev/shinobi_smoke.py`.

La versión de Windows x64 se verificó en Godot 4.7.2. Ambos estilos completaron los cuatro sectores y arrancaron una revancha limpia en la campaña automatizada. El ejecutable pasó las pruebas de teclado, ratón, pausa, opciones y pantalla completa.

Para medir en pantalla completa a 1080p, ejecutá `python -B dev/fluidez.py prueba`. Para verificar la campaña y los escenarios de prueba, usá `python -B dev/regresion.py` y repetí con `--heavy` para el estilo Eclipse. Las mediciones y los pasos de reproducción están en [PROGRESO.md](PROGRESO.md).

SHA-256 del ejecutable `00ee6534b81af893cde4624686c8fcc711a2c487e71c28266abc01b74813526d`.
