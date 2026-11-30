# Mac Stats

Mac Stats es una app para la barra de menú. Muestra el uso de este Mac sin abrir el Monitor de Actividad: procesador, memoria, GPU, discos, red, papelera y cuánto tiempo lleva encendido.

No tiene ventana en el Dock. El icono vive en la barra de menú. Al pulsarlo se abre un panel oscuro. Se cierra al hacer clic afuera, con Escape o con el botón de cerrar. El pin lo deja fijo.

Para instalarla, descarga el `.pkg` desde [Releases](https://github.com/faritvidal/mac-stats/releases/latest) o compílala con `./build.sh install`. Detalles en [Instalación](#instalación).

## Qué monitorea

- **Procesador.** Porcentaje de uso, gráfica reciente, carga (1, 5 y 15 minutos) y actividad de cada núcleo. Los núcleos de eficiencia llevan un rayo. Abajo, las apps que más CPU usan, con su icono y el porcentaje.
- **Memoria.** RAM en uso, presión, intercambio, y cuánta está activa, comprimida y reservada. También las apps que más memoria ocupan.
    - **Presión.** Es el estado que calcula macOS: **Normal** (verde), **Aviso** (naranja) o **Crítica** (rojo). No es lo mismo que el porcentaje de RAM en uso: el sistema decide la presión según la memoria libre, comprimida e intercambiada, así que puede estar en Aviso aunque el porcentaje sea moderado. La franja bajo la barra muestra el historial reciente de estos estados.
- **GPU.** Uso del procesador gráfico cuando macOS lo informa.
- **Disco.** Espacio libre del disco principal, velocidad de lectura y escritura, y los demás volúmenes conectados (internos, externos o en red) con su espacio libre. A partir de 1000 GB el tamaño se muestra en TB.
- **Red.** Bajada y subida, nombre del Wi-Fi, dirección IP local y, al abrir el detalle, la interfaz, la velocidad del enlace y lo transferido desde que se abrió la app.
- **Papelera.** Cantidad de elementos y su tamaño, con un botón para vaciarla.
- **Encendido.** Tiempo desde el arranque y estado térmico: normal, moderado, alto o crítico.
- **La propia app.** Al pie del panel aparece cuánta CPU y memoria usa Mac Stats.

Si el Mac tiene batería, el panel también muestra su nivel. En un Mac de escritorio esa sección no aparece.

La barra de menú resume CPU, memoria, disco y las velocidades de red. Esos indicadores se pueden ocultar por separado.

## Instalación

Requisitos: macOS 13 o posterior, en Apple Silicon o Intel.

Hay dos formas de instalarla. Las dos dejan la app en `/Applications/MacStats.app` y la abren.

| | `.pkg` | `build.sh` |
| --- | --- | --- |
| Para quién | Quien solo quiere usar la app | Quien quiere compilarla o modificarla |
| Necesita Xcode o Command Line Tools | No | Sí (el script las instala si faltan) |
| Descarga | Unos pocos MB | Varios cientos de MB la primera vez |
| Binario | Universal (Apple Silicon + Intel) | Solo para la arquitectura de esa Mac |

### Opción 1: instalador `.pkg` (la más fácil)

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

### Opción 2: compilar con `build.sh`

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

#### Instalar en una Mac nueva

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

#### Comandos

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

## Menú del engranaje

- **Arrancar al iniciar el Mac.** La registra como ítem de inicio. Si macOS pide confirmación, la opción queda pendiente hasta autorizarla en Ajustes del Sistema.
- **Color.** Cian, rosa, verde, naranja o morado.
- **Gráfica.** Área o barras en el historial del procesador.
- **Color según uso.** Verde por debajo de 60 %, naranja desde 60 % y rojo desde 85 %. Colorea los porcentajes y barras del panel, y las barras de la barra de menú. Si está desactivada, esas barras usan el color de acento, salvo la memoria de la barra de menú, que toma el color de la presión (verde, naranja o rojo).
- **Icono estático.** Sustituye las barras de la barra de menú por un icono fijo.
- **Barra de menú.** Elige si se ven CPU, memoria, disco y red.
- **Secciones.** Muestra u oculta cada bloque del panel.

## Wi-Fi

macOS no entrega el nombre de la red sin permiso de localización. Mac Stats no guarda la ubicación: el permiso solo sirve para mostrar el nombre del Wi-Fi. Si está denegado, la fila dice «Conectado» y el botón **Ajustes** abre Localización en Ajustes del Sistema.

## Solución de problemas

**«No developer tools were found» o `swiftc: command not found`.** Falta Xcode Command Line Tools. Vuelve a ejecutar `./build.sh install`: el script las instala solo. Si no avanza, `./build.sh doctor` dice si el problema es la red, los permisos o unas herramientas rotas.

**Aparece el cuadro de Apple «Install Command Line Developer Tools».** Es normal en una Mac nueva. Pulsa **Instalar**, acepta la licencia y espera sin cerrarlo: el script sigue solo cuando el instalador termina. Si lo cancelas, avisa en unos segundos en vez de quedarse esperando.

**El cuadro dice que ya están instaladas, pero sigue sin compilar.** Son herramientas viejas o incompletas, lo típico después de actualizar macOS. `./build.sh install` ya las detecta, las borra y las reinstala. Para hacerlo a mano:

```bash
sudo rm -rf /Library/Developer/CommandLineTools
./build.sh install
```

**`unable to load standard library for target ...`.** El compilador no encontró el SDK. Es un fallo de versiones anteriores de este script; con el `build.sh` actual no ocurre, porque compila con `-sdk` explícito.

**«Buscando las herramientas en la actualización de software…» y no pasa nada.** Actualización de Software puede tardar uno o dos minutos en listar el paquete. Es normal; no cierres la terminal. Si al final no lo ofrece, el script abre el instalador de Apple y continúa.

**La descarga se cortó o se cerró el instalador.** Vuelve a ejecutar `./build.sh install`. Retoma donde iba; no hay que borrar nada.

**Dice que la cuenta no es administradora.** Entra con la cuenta de administrador de la Mac. Instalar las herramientas y escribir en `/Applications` lo necesita.

**Pide la contraseña.** Es la contraseña de administrador de la Mac. Se usa para instalar las herramientas y, si hace falta, copiar la app a `/Applications`. Al escribirla no se ven caracteres; es normal.

**Compila bien pero el icono no aparece en la barra de menú.** Abre la app desde `/Applications`. Si la barra está llena, macOS puede esconder iconos; en Macs con notch, oculta algunos indicadores desde el menú del engranaje para hacer sitio.

**El `.pkg` terminó pero el icono no aparece.** El instalador abre la app en la sesión activa; si no lo logró (por ejemplo, se instaló por SSH), ábrela desde `/Applications` una vez.

## Publicar una versión

Para mantenedores. Cada release de GitHub lleva el `.pkg` universal y su `.sha256`.

1. Sube `CFBundleShortVersionString` (y `CFBundleVersion`) en `Info.plist`, por ejemplo a `1.1.0`.
2. En `CHANGELOG.md`, pasa lo que haya en **Sin publicar** a una sección nueva `## [1.1.0] - AAAA-MM-DD`.
3. Prueba el instalador en local:

   ```bash
   ./build.sh pkg
   open dist/MacStats-1.1.0.pkg
   ```

4. Haz commit y sube la etiqueta:

   ```bash
   git tag v1.1.0
   git push origin v1.1.0
   ```

El workflow [`.github/workflows/release.yml`](.github/workflows/release.yml) compila el `.pkg` en un runner de macOS, comprueba que la etiqueta coincide con `Info.plist`, toma las notas de esa versión del `CHANGELOG.md` y crea el release. También se puede lanzar a mano desde la pestaña **Actions** para obtener el `.pkg` como artefacto sin publicar nada.

**Firmar el `.pkg`.** Con un certificado «Developer ID Installer» en el llavero, `PKG_SIGN_IDENTITY="Developer ID Installer: Nombre (TEAMID)" ./build.sh pkg` lo firma y Gatekeeper deja de bloquearlo (para que no muestre ningún aviso hace falta además notarizarlo con `xcrun notarytool`). El workflow actual publica el `.pkg` sin firmar.

## Contribuir

Las ramas del repositorio están protegidas por el ruleset [`solo-owner-push`](.github/rulesets/solo-owner-push.json): solo el dueño puede crear, actualizar o borrar ramas, y no se permite force-push. Para proponer un cambio, haz un fork y abre un pull request.

El ruleset se aplica en GitHub, no desde este archivo. Si se cambia el JSON, hay que actualizarlo también en el repositorio:

```bash
gh api -X PUT repos/faritvidal/mac-stats/rulesets/<id> --input .github/rulesets/solo-owner-push.json
```

## Estructura del proyecto

| Archivo | Qué es |
| --- | --- |
| `MacStatsMenu.swift` | Toda la app: lecturas del sistema, panel y menú. |
| `MakeIcon.swift` | Genera el icono de la app para Finder. |
| `Info.plist` | Metadatos del bundle, incluida la versión. |
| `build.sh` | Instala, empaqueta, desinstala y diagnostica. |
| `packaging/scripts/` | `preinstall` y `postinstall` del `.pkg`. |
| `.github/workflows/release.yml` | Compila y publica el `.pkg` al subir una etiqueta. |
| `.github/rulesets/solo-owner-push.json` | Ruleset de GitHub que protege las ramas. |
| `CHANGELOG.md` | Historial de cambios. |

## Cambios

El historial de versiones está en [CHANGELOG.md](CHANGELOG.md).

## Licencia

Mac Stats es software libre bajo la [GNU General Public License v3.0](LICENSE).
