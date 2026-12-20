# Sombra del Eclipse

Juego de combate lateral para teclado en PC y mando táctil en celular. [Jugar en GitHub Pages](https://martinc2015.github.io/beatemup/).

## Archivos del repositorio

- `docs/` contiene la versión web y los archivos de Godot que carga `index.html`.
- `ninja/` contiene el proyecto editable, el código GDScript y los recursos gráficos y de audio.
- `dev/` contiene las herramientas de audio y pruebas.

## Editar y publicar

1. Importá `ninja/project.godot` en Godot 4.7.2 con las plantillas de exportación de esa versión.
2. Para una actualización solo móvil, exportá con el preset **Web** a una carpeta temporal. **No sobrescribas `docs/index.html` ni `docs/index.pck`**. El pack de escritorio se conserva tal cual.
3. Generá el delta con `python dev/mobile/build_delta.py docs/index.pck /ruta/a/la/exportacion/index.pck docs/mobile-v80.delta`. Si cambiás la versión móvil, usá un nombre de archivo nuevo y ajustá la llamada a `startMobile` para evitar cachés. Probá escritorio, celular vertical y horizontal antes del push. Para una actualización de escritorio, exportá y copiá sus recursos, conservando la carga móvil en el HTML y regenerando el delta sobre el nuevo pack base.
4. Hacé commit y push con Git. Los archivos del juego superan el límite de la carga desde el navegador.
5. En **Settings → Pages**, seleccioná **Deploy from a branch**, rama **main**, carpeta **/docs**.

La versión 80 aplica la última adaptación táctil mediante `mobile-v80.delta` sobre el pack de escritorio. Conservá la verificación de integridad móvil y actualizá tanto el parámetro de versión de `mainPack` como su entrada en `fileSizes` con el tamaño exacto en bytes. El script `python -B dev/web_smoke.py` prueba el sitio en Edge con escritorio y emulación táctil. Requiere Playwright y Pillow.

Para probar localmente, ejecutá `python -m http.server 8000 --directory docs` desde la raíz y abrí `http://localhost:8000/`.

Las licencias del motor están en [docs/GODOT-LICENSES.txt](docs/GODOT-LICENSES.txt).
