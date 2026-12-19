# Sombra del Eclipse

Juego de combate lateral para teclado. [Jugar en GitHub Pages](https://martinc2015.github.io/beatemup/).

## Archivos del repositorio

- `docs/` contiene la versión web y los archivos de Godot que carga `index.html`.
- `ninja/` contiene el proyecto editable, el código GDScript y los recursos gráficos y de audio.
- `dev/` contiene las herramientas de audio y pruebas.

## Editar y publicar

1. Importá `ninja/project.godot` en Godot 4.7.2 con las plantillas de exportación de esa versión.
2. Exportá con el preset **Web** a `docs/index.html`. Conservá juntos los archivos generados.
3. Hacé commit y push con Git. Los archivos del juego superan el límite de la carga desde el navegador.
4. En **Settings → Pages**, seleccioná **Deploy from a branch**, rama **main**, carpeta **/docs**.

Para probar localmente, ejecutá `python -m http.server 8000 --directory docs` desde la raíz y abrí `http://localhost:8000/`.

Las licencias del motor están en [docs/GODOT-LICENSES.txt](docs/GODOT-LICENSES.txt).
