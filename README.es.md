<p align="center">
  <img src="website/src/assets/brisa-icon.png" width="128" height="128" alt="Icono de Fleck">
</p>

<h1 align="center">Fleck</h1>

<p align="center">
  La terminal para macOS que ya viene lista.<br>
  <a href="https://github.com/jdpurcell/Fleck/releases/latest">Descargar</a> ·
  <a href="README.md">English</a>
</p>

<p align="center">
  <a href="https://github.com/jdpurcell/Fleck/releases/latest"><img alt="Versión" src="https://img.shields.io/github/v/release/jdpurcell/Fleck"></a>
  <img alt="macOS 13 o superior" src="https://img.shields.io/badge/macOS-13%2B-blue">
  <a href="LICENSE"><img alt="Licencia GPL-3.0" src="https://img.shields.io/github/license/jdpurcell/Fleck"></a>
</p>

<p align="center">
  <img src="docs/screenshot.png" width="800" alt="Fleck con dos paneles: un git log a la izquierda; a la derecha un comando fallido marcado en rojo, el prompt con git y una sugerencia en gris">
</p>

Terminal ligera para macOS, escrita en Swift sobre [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm). Trae integrado lo que normalmente se instala aparte: atajos de edición tipo Warp, sugerencias, resaltado de sintaxis, prompt con git y búsqueda de historial. No instala nada en el sistema ni toca tu `.zshrc`.

## Requisitos

- macOS 13 o superior, Apple Silicon o Intel
- zsh, el shell por defecto de macOS, para todas las funciones. bash y fish también funcionan: tienen bloques por comando, seguimiento de carpeta y el comando `fleck`, pero no las sugerencias, el resaltado, el prompt, `z` ni los atajos de edición.

## Instalación

1. Descarga `Fleck-<versión>.dmg` desde [Releases](https://github.com/jdpurcell/Fleck/releases/latest).
2. Ábrelo y arrastra Fleck a Aplicaciones.

La app está firmada con Developer ID y notarizada por Apple, así que abre sin avisos.

### Actualizaciones

Fleck busca versiones nuevas una vez al día; se desactiva con `check_for_updates`. También puedes buscar manualmente desde Fleck > Buscar actualizaciones. Cuando hay una versión nueva, **Ver descarga** abre la página del release en GitHub en tu navegador para que puedas descargarla e instalarla manualmente.

## Funciones

### Línea de comando (zsh)

- Atajos de edición del Mac: Cmd/Opción + flechas, selección con Shift, Cmd+C/X/Z, clic para mover el cursor.
- Sugerencias del historial (→ para aceptar), resaltado de sintaxis y búsqueda de historial con Ctrl+R.
- Prompt de dos líneas con carpeta, rama y estado de git (calculado en segundo plano) y duración de comandos.
- Salto a carpetas frecuentes con `z`.

### Comandos y salidas

- Cada comando es un bloque: Cmd+↑/↓ salta entre comandos y las salidas fallidas se marcan en rojo.
- Cmd+Shift+C copia la última salida y Cmd+Shift+E repite el último comando.
- Clic derecho sobre un comando para copiarlo, repetirlo, o copiar o seleccionar su salida.
- Aviso cuando termina un comando largo, y avisos que envían los programas con OSC 9 y OSC 777.
- El progreso que informan los programas con OSC 9;4 se ve en la pestaña y en el ícono del Dock.

### Pestañas, paneles y sesiones

- Pestañas, ventanas y paneles divididos (Cmd+D, Cmd+Shift+D). Salta entre paneles con Opción+Cmd+flechas y maximiza uno con Cmd+Shift+Retorno.
- Escribe en todos los paneles de una pestaña a la vez con Opción+Cmd+I.
- El título de la pestaña sigue al que pone el programa, como `ssh`, `vim` o `htop`. Una campana en una pestaña de fondo la marca.
- Al reabrir, Fleck restaura ventanas, pestañas, divisiones y sus tamaños, carpetas, tamaño de texto y el texto que había en pantalla.
- Las pestañas aparecen arriba por defecto. Activa **Pestañas verticales** en Ajustes → Ventana para moverlas a la izquierda (`vertical_tabs` en config.json). La barra se oculta con una sola pestaña salvo que actives **Mostrar siempre la barra de pestañas**. Arrastra las pestañas para reordenarlas dentro de la misma ventana.
- Mantén pulsados los modificadores de un atajo de pestaña durante un segundo para mostrar los atajos en las pestañas.
- Terminal rápida sobre cualquier app (Ctrl+Opción+Espacio), arriba, abajo o a los lados de la pantalla, y opcionalmente oculta al perder el foco.

### Buscar y abrir

- Paleta de comandos (Cmd+Shift+P) con búsqueda aproximada en acciones, temas, ajustes, snippets, perfiles, pestañas, carpetas, hosts SSH de `~/.ssh/config` y tu historial.
- Búsqueda en pantalla (Cmd+F).
- Cmd+clic abre rutas. Una ruta `archivo:línea:columna` se abre en VS Code, Cursor, Zed, Sublime Text o Xcode en esa línea.
- Arrastra archivos a un panel para pegar sus rutas escapadas. Imágenes en línea con `imgcat`.

### Temas y ajustes

- Cuatro temas incluidos (Bruma, Tinta, Grafito, Papel). Sigue el modo claro u oscuro del sistema con un tema para cada uno.
- Importa temas de iTerm2 (`.itermcolors`), Ghostty y base16; se guardan en `~/.config/fleck/themes/`.
- Ajustes (Cmd+,) para tema, los 16 colores ANSI, fuente, cursor, opacidad, atajos, snippets e idioma de la interfaz (español o inglés). Todo se guarda en `~/.config/fleck/config.json`, que se recarga solo al editarlo.
- Los perfiles dan a una pestaña su propio tema, fuente, comando inicial y carpeta, elegidos a mano o al entrar en una carpeta.
- Los snippets son comandos guardados que lanzas desde la paleta o con un atajo.
- Opción como Meta, copiar al seleccionar, estilo de campana y renderizado por GPU con Metal (experimental).

### Seguridad

- Ningún programa lee el portapapeles (OSC 52) salvo que lo permitas con `clipboard_read`.
- Entrada de teclado segura en el menú de la app.
- Aviso al cerrar con comandos en ejecución y confirmación al pegar varias líneas, `sudo` o `rm`.

### Otras apps y scripts

- Dentro de Fleck, el comando `fleck` abre pestañas, ventanas, divisiones y comandos:

  ```bash
  fleck                     # pestaña nueva en la carpeta actual
  fleck new-window ~/code
  fleck split down
  fleck run npm test        # se ejecuta en una pestaña nueva
  fleck ssh mi-servidor
  ```

- Desde otras apps, los enlaces `fleck://` hacen lo mismo, por ejemplo `fleck://new-tab?dir=/tmp` o `fleck://run?cmd=make`. Un enlace que ejecuta un comando te pregunta antes.
- Puedes elegir Fleck como la app que abre enlaces `ssh://` y carpetas. También añade el servicio "Open in Fleck" a Finder.
- VoiceOver lee el texto de la terminal y avisa cuando termina un comando.

## Configuración

Ajustes cubre las opciones habituales. El resto vive en `~/.config/fleck/config.json`, por ejemplo:

```json
{
  "shell": "/opt/homebrew/bin/fish",
  "editor": "code",
  "option_as_meta": "left",
  "follow_system_appearance": true,
  "light_theme": "Papel",
  "dark_theme": "Bruma",
  "snippets": [
    { "name": "Tests", "command": "npm test", "run": true }
  ],
  "profiles": [
    { "name": "Trabajo", "theme": "Tinta", "match_directory": "~/trabajo", "command": "git status" }
  ],
  "keys": { "ctrl+cmd+t": "snippet:Tests" }
}
```

## Estructura

- `terminal/`: la app de macOS (Swift).
- `website/`: el sitio web original de Brisa (Astro), conservado como referencia. No se ha renombrado ni publicado para Fleck.

## Compilar desde el código

Requiere Xcode 15 o superior (Swift 5.9).

```bash
cd terminal
BRISA_SKIP_NOTARIZE=1 ./scripts/build-app.sh   # terminal/dist/Fleck.app
swift test                                      # pruebas unitarias
```

### Publicar una versión

```bash
./scripts/build-app.sh   # firma con "Developer ID Application" y notariza con el perfil de notarytool "fleck"
./scripts/build-dmg.sh   # terminal/dist/Fleck-<versión>.dmg firmado y notarizado
```

Primero sube `version` en `terminal/scripts/build-app.sh` y publica el DMG en el release `v<versión>` de `jdpurcell/Fleck`.

### GitHub Actions

Ejecuta **Actions → Release → Run workflow** para crear un DMG universal en `xcode-27`. El workflow firma y notariza la app, adjunta su ticket antes de empaquetarla y después firma, notariza y adjunta el ticket del DMG. El DMG se sube como un único artefacto sin ZIP; no se publica automáticamente en GitHub Releases.

Configura estos secretos del repositorio:

- `APPLE_DEVID_APP_CERT_DATA`: certificado Developer ID Application `.p12` codificado en base64.
- `APPLE_DEVID_APP_CERT_PASS`: contraseña del certificado.
- `APPLE_ID_USER`: Apple ID para la notarización.
- `APPLE_ID_PASS`: contraseña de aplicación de Apple.

La compilación falla si faltan las credenciales. El empaquetado solo utiliza herramientas nativas de macOS: CI intenta aplicar el diseño de Finder durante un máximo de 30 segundos y genera un DMG sencillo si Finder no está disponible. Las compilaciones locales con `build-dmg.sh` siguen exigiendo el diseño por defecto. El nombre es `Fleck-<versión>.dmg`, con la versión de `terminal/scripts/build-app.sh`.

## Contribuir

Los issues y pull requests son bienvenidos. Para cambios grandes, abre primero un issue para hablarlo.

## Licencia

Fleck se distribuye bajo la [GNU General Public License v3.0](LICENSE).

## Créditos

Fleck es un fork de [Brisa](https://github.com/KevinArce98/brisa), creado por Kevin Arias. Se conservan la atribución y los avisos de licencia originales.

- [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), MIT
- [zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions), MIT
- [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting), BSD 3-Clause
- [DM Mono](https://github.com/googlefonts/dm-mono), SIL Open Font License 1.1

Las licencias completas están en `terminal/Resources/licenses/`.
