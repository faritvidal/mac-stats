# Instalación

[← Volver al README](../README.md)

Requisitos: macOS 13 o posterior, en Apple Silicon o Intel. Las dos formas de instalar dejan la app en `/Applications/MacStats.app` y la abren.

## Opción 1: instalador `.pkg` (la más fácil)

1. Descarga `MacStats-<versión>.pkg` desde la página de [Releases](https://github.com/faritvidal/mac-stats/releases/latest).
2. Ábrelo con doble clic y sigue el instalador. Pide la contraseña de administrador para escribir en `/Applications`.
3. Al terminar, el icono aparece en la barra de menú.

Si ya tenías una versión instalada, el instalador la cierra, la reemplaza y abre la nueva. Los ajustes se conservan.

**macOS dice que no puede abrir el `.pkg` porque es de un desarrollador no identificado.** El instalador no está firmado con un certificado de Apple Developer, así que Gatekeeper lo bloquea la primera vez. Para abrirlo:

- Abre **Ajustes del Sistema → Privacidad y seguridad**, baja hasta el aviso sobre `MacStats-<versión>.pkg` y pulsa **Abrir igualmente**. Vuelve a abrir el `.pkg`.
- O desde Terminal, quita la marca de descarga y ábrelo:

  ```bash
  xattr -d com.apple.quarantine ~/Downloads/MacStats-*.pkg
  open ~/Downloads/MacStats-*.pkg
  ```

Para comprobar que el archivo no se alteró, compara su suma con el `.sha256` publicado junto a él:

```bash
shasum -a 256 ~/Downloads/MacStats-*.pkg
```

Para desinstalar una copia instalada con el `.pkg`, ver [Desinstalar](#desinstalar).

## Opción 2: compilar con `build.sh`

Requisitos además de macOS 13:

- Las herramientas de línea de comandos de Xcode (`swiftc`). En una Mac recién instalada no vienen; `./build.sh install` las descarga e instala solo.
- Internet y la contraseña de administrador de la Mac. La contraseña se usa para instalar las herramientas y, si `/Applications` no se puede escribir sin ella, para copiar la app. Internet solo hace falta la primera vez, para bajar las herramientas: son varios cientos de MB y la descarga puede tardar de 5 a 20 minutos según la conexión.

Clona el repositorio (o descarga el ZIP desde GitHub) y, desde su carpeta:

```bash
git clone https://github.com/faritvidal/mac-stats.git
cd mac-stats
./build.sh install
```

Eso compila la app, la instala en `/Applications/MacStats.app` y la abre. El icono queda en la barra de menú. Compila para la arquitectura de la Mac donde se ejecuta (arm64 en Apple Silicon, x86_64 en Intel) y con macOS 13 como mínimo, así que el binario corre en cualquier Mac con esa versión o posterior.

Sin argumentos, el script muestra la ayuda:

```bash
./build.sh
```

### Instalar en una Mac nueva

No hace falta instalar Xcode ni nada más a mano. Copia la carpeta completa —`build.sh`, `MacStatsMenu.swift`, `MakeIcon.swift` e `Info.plist`— a la otra Mac, abre Terminal ahí y ejecuta:

```bash
cd ~/Downloads/mac-stats
./build.sh doctor     # opcional: muestra qué falta en esa Mac
./build.sh install
```

`./build.sh install` resuelve todo solo:

1. Comprueba si hay un Swift de verdad **ejecutándolo**, no con `command -v`: en `/usr/bin` hay lanzadores que existen siempre y solo abren el instalador de Apple, así que preguntar por ellos da una respuesta falsa.
2. Si no hay herramientas, pide la contraseña de administrador una sola vez y la mantiene mientras dura la descarga.
3. Si encuentra Command Line Tools viejas o a medias (lo típico después de actualizar macOS), las borra y las reinstala.
4. Intenta bajar las herramientas sin pedir clics, por Actualización de Software. Si Apple no las ofrece por ahí, abre el instalador gráfico: pulsa **Instalar**, espera a que termine y el script sigue solo.
5. Compila en una carpeta temporal y **solo cierra la app anterior cuando la nueva ya está lista**. Si la compilación falla, la que tenías abierta sigue funcionando.
6. Copia la app a `/Applications`, la firma y la abre. Si no puede escribir ahí, pide la contraseña de administrador; si la cuenta no es administradora, lo dice en vez de fallar a medias.

### Comandos

| Comando | Qué hace |
| --- | --- |
| `./build.sh install` | Instala las herramientas si faltan, compila, copia a `/Applications` y abre la app. |
| `./build.sh pkg` | Compila una app universal y genera `dist/MacStats-<versión>.pkg` con su `.sha256`. No instala nada. |
| `./build.sh uninstall` | Cierra el icono, quita el arranque al iniciar sesión, borra `/Applications/MacStats.app` y el recibo del `.pkg` si existe. |
| `./build.sh doctor` | Solo diagnostica: versión de macOS, si la cuenta es administradora, dónde están las herramientas y si hay conexión con Apple. No instala ni modifica nada. |
| `./build.sh version` | Muestra la versión que se va a compilar (la de `Info.plist`). |
| `./build.sh` | Muestra la ayuda. |

## Desinstalar

Funciona igual si se instaló con el `.pkg` o con el script:

```bash
./build.sh uninstall
```

Si no tienes la carpeta del proyecto, a mano:

```bash
/Applications/MacStats.app/Contents/MacOS/MacStats --unregister-login
pkill -x MacStats
sudo rm -rf /Applications/MacStats.app
sudo pkgutil --forget xyz.jokerlight.mac-stats.pkg   # solo si se instaló con el .pkg
```

Los ajustes (color, gráfica, icono estático, secciones visibles) se guardan en las preferencias del sistema y no se borran al desinstalar. Para borrarlos también:

```bash
defaults delete xyz.jokerlight.mac-stats
```

## Lectura en la terminal

Para ver una lectura en la terminal y salir, sin abrir el icono:

```bash
/Applications/MacStats.app/Contents/MacOS/MacStats --dump
```
