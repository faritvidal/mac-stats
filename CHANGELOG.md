# Changelog

Todos los cambios importantes de Mac Stats se anotan aquí.

El formato sigue [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y las versiones siguen [Versionado Semántico](https://semver.org/lang/es/).

## [Sin publicar]

### Cambiado

- README: capturas de pantalla del panel.
- `docs/publicar.md`: la etiqueta del release se crea con `git tag -a`, con mensaje.

## [1.0.0] - 2026-11-29

Primera versión publicada.

### Añadido

- App para la barra de menú, sin icono en el Dock, con un panel oscuro que se cierra al hacer clic afuera, con Escape o con el botón de cerrar. El pin lo deja fijo.
- **Procesador:** uso, gráfica reciente (área o barras), carga de 1, 5 y 15 minutos, actividad por núcleo con los núcleos de eficiencia marcados y las apps que más CPU usan.
- **Memoria:** RAM en uso, presión de memoria de macOS con su historial, intercambio, memoria activa, comprimida y reservada, y las apps que más memoria ocupan.
- **GPU:** uso del procesador gráfico cuando macOS lo informa.
- **Disco:** espacio libre, lectura y escritura, y los demás volúmenes conectados. Desde 1000 GB el tamaño se muestra en TB.
- **Red:** bajada y subida, nombre del Wi-Fi, IP local, interfaz, velocidad del enlace y datos transferidos.
- **Papelera:** cantidad de elementos, tamaño y botón para vaciarla.
- **Encendido:** tiempo desde el arranque y estado térmico.
- **Batería:** nivel, solo en Macs que la tienen.
- Consumo de CPU y memoria de la propia app al pie del panel.
- Menú del engranaje: arranque al iniciar sesión, color de acento, tipo de gráfica, color según uso, icono estático, indicadores de la barra de menú y secciones visibles.
- Opción `--dump` para imprimir una lectura en la terminal y salir.
- Instalador `.pkg` universal (Apple Silicon e Intel) publicado en los releases de GitHub.
- `build.sh pkg`: genera el `.pkg` y su suma SHA-256 en `dist/`. Admite `ARCHS` y `PKG_SIGN_IDENTITY`.
- `build.sh version`: muestra la versión de `Info.plist`.
- Workflow de GitHub Actions que compila el `.pkg` y crea el release al subir una etiqueta `vX.Y.Z`.
- `build.sh install`: instala solo las Command Line Tools de Xcode si faltan, reinstala las que estén rotas y no cierra la app abierta hasta que la nueva compila bien.
- `build.sh doctor`: diagnóstico de la Mac sin modificar nada.
- `build.sh uninstall`: quita la app, el arranque al iniciar sesión y el recibo del `.pkg` si existe.
- Documentación en `docs/`: instalación, solución de problemas y cómo publicar una versión.
- Ruleset `solo-owner-push` (`.github/rulesets/`): solo el dueño del repositorio puede crear, actualizar o borrar ramas, y nadie puede hacer force-push.
