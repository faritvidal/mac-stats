<a id="readme-top"></a>

<div align="center">

[![Licencia GPL-3.0][license-shield]][license-url]
[![macOS 13+][macos-shield]][macos-url]
[![Swift 5][swift-shield]][swift-url]
[![Release][release-shield]][release-url]

</div>

<br />
<div align="center">
  <h1 align="center">Mac Stats</h1>

  <p align="center">
    App para la barra de menú de macOS que muestra CPU, memoria, GPU, disco, red, batería y temperatura en tiempo real, sin abrir el Monitor de Actividad.
    <br />
    <a href="docs/instalacion.md"><strong>Ver la documentación »</strong></a>
    <br />
    <br />
    <a href="https://github.com/faritvidal/mac-stats/releases/latest">Descargar</a>
    &middot;
    <a href="https://github.com/faritvidal/mac-stats/issues/new?labels=bug">Reportar un bug</a>
    &middot;
    <a href="https://github.com/faritvidal/mac-stats/issues/new?labels=enhancement">Pedir una función</a>
  </p>
</div>

<details>
  <summary>Contenido</summary>
  <ol>
    <li>
      <a href="#sobre-el-proyecto">Sobre el proyecto</a>
      <ul>
        <li><a href="#que-monitorea">Qué monitorea</a></li>
        <li><a href="#hecho-con">Hecho con</a></li>
      </ul>
    </li>
    <li>
      <a href="#primeros-pasos">Primeros pasos</a>
      <ul>
        <li><a href="#requisitos">Requisitos</a></li>
        <li><a href="#instalacion">Instalación</a></li>
      </ul>
    </li>
    <li><a href="#uso">Uso</a></li>
    <li><a href="#documentacion">Documentación</a></li>
    <li><a href="#estructura">Estructura</a></li>
    <li><a href="#roadmap">Roadmap</a></li>
    <li><a href="#contribuir">Contribuir</a></li>
    <li><a href="#licencia">Licencia</a></li>
    <li><a href="#contacto">Contacto</a></li>
    <li><a href="#agradecimientos">Agradecimientos</a></li>
  </ol>
</details>

<a id="sobre-el-proyecto"></a>

## Sobre el proyecto

<p align="center">
  <a href="images/screenshot.png"><img src="images/screenshot.png" alt="Panel de Mac Stats con procesador, memoria, GPU, disco, red, papelera y encendido" width="360"></a>
  &nbsp;&nbsp;
  <a href="images/screenshot2.png"><img src="images/screenshot2.png" alt="Panel de Mac Stats con el detalle de procesador y memoria abierto: carga, núcleos, presión e intercambio" width="354"></a>
</p>
<p align="center"><em>Panel compacto (izquierda) y con el detalle de procesador y memoria abierto (derecha).</em></p>

Mac Stats vive en la barra de menú y no tiene ventana en el Dock. Al pulsar el icono se abre un panel oscuro con el estado del Mac. Se cierra al hacer clic afuera, con Escape o con el botón de cerrar; el pin lo deja fijo.

La barra de menú resume CPU, memoria, disco y las velocidades de red. Cada indicador se puede ocultar por separado.

<a id="que-monitorea"></a>

### Qué monitorea

* **Procesador.** Porcentaje de uso, gráfica reciente, carga (1, 5 y 15 minutos) y actividad de cada núcleo. Los núcleos de eficiencia llevan un rayo. Abajo, las apps que más CPU usan, con su icono y el porcentaje.
* **Memoria.** RAM en uso, presión, intercambio, y cuánta está activa, comprimida y reservada. También las apps que más memoria ocupan.
  * **Presión.** Es el estado que calcula macOS: **Normal** (verde), **Aviso** (naranja) o **Crítica** (rojo). No es lo mismo que el porcentaje de RAM en uso: el sistema decide la presión según la memoria libre, comprimida e intercambiada, así que puede estar en Aviso aunque el porcentaje sea moderado. La franja bajo la barra muestra el historial reciente de estos estados.
* **GPU.** Uso del procesador gráfico cuando macOS lo informa.
* **Disco.** Espacio libre del disco principal, velocidad de lectura y escritura, y los demás volúmenes conectados (internos, externos o en red) con su espacio libre. A partir de 1000 GB el tamaño se muestra en TB.
* **Red.** Bajada y subida, nombre del Wi-Fi, dirección IP local y, al abrir el detalle, la interfaz, la velocidad del enlace y lo transferido desde que se abrió la app.
* **Papelera.** Cantidad de elementos y su tamaño, con un botón para vaciarla.
* **Encendido.** Tiempo desde el arranque y estado térmico: normal, moderado, alto o crítico.
* **Batería.** Su nivel, solo si el Mac tiene batería. En un Mac de escritorio esa sección no aparece.
* **La propia app.** Al pie del panel aparece cuánta CPU y memoria usa Mac Stats.

<p align="right">(<a href="#readme-top">volver arriba</a>)</p>

<a id="hecho-con"></a>

### Hecho con

[![Swift][swift-badge]][swift-url]
[![AppKit][appkit-badge]][appkit-url]
[![Bash][bash-badge]][bash-url]
[![GitHub Actions][actions-badge]][actions-url]

<p align="right">(<a href="#readme-top">volver arriba</a>)</p>

<a id="primeros-pasos"></a>

## Primeros pasos

<a id="requisitos"></a>

### Requisitos

* macOS 13 o posterior, en Apple Silicon o Intel.
* Solo para compilar con `build.sh`: las Command Line Tools de Xcode, internet y la contraseña de administrador. Si las herramientas faltan, el script las instala solo.

<a id="instalacion"></a>

### Instalación

**Opción 1: instalador `.pkg` (la más fácil)**

1. Descarga `MacStats-<versión>.pkg` desde [Releases](https://github.com/faritvidal/mac-stats/releases/latest).
2. Ábrelo con doble clic y sigue el instalador. Pide la contraseña de administrador.
3. Al terminar, el icono aparece en la barra de menú.

El `.pkg` no está firmado con un certificado de Apple, así que macOS lo bloquea la primera vez. Abre **Ajustes del Sistema → Privacidad y seguridad**, pulsa **Abrir igualmente** y vuelve a abrirlo. O desde Terminal:

```sh
xattr -d com.apple.quarantine ~/Downloads/MacStats-*.pkg
open ~/Downloads/MacStats-*.pkg
```

**Opción 2: compilar con `build.sh`**

1. Clona el repositorio:
   ```sh
   git clone https://github.com/faritvidal/mac-stats.git
   cd mac-stats
   ```
2. Compila e instala:
   ```sh
   ./build.sh install
   ```

El script compila para la arquitectura de esa Mac, copia la app a `/Applications/MacStats.app` y la abre. Si faltan las Command Line Tools, las descarga primero (varios cientos de MB, de 5 a 20 minutos).

| Comando | Qué hace |
| --- | --- |
| `./build.sh install` | Instala las herramientas si faltan, compila, copia a `/Applications` y abre la app. |
| `./build.sh pkg` | Genera el instalador universal `dist/MacStats-<versión>.pkg` y su `.sha256`. |
| `./build.sh uninstall` | Quita la app, el arranque al iniciar sesión y el recibo del `.pkg`. |
| `./build.sh doctor` | Diagnostica la Mac sin modificar nada. |
| `./build.sh version` | Muestra la versión de `Info.plist`. |

La guía completa, con la instalación en una Mac nueva y cómo desinstalar, está en [Instalación](docs/instalacion.md).

<p align="right">(<a href="#readme-top">volver arriba</a>)</p>

<a id="uso"></a>

## Uso

Pulsa el icono de la barra de menú para abrir el panel. El engranaje abre los ajustes:

* **Arrancar al iniciar el Mac.** La registra como ítem de inicio. Si macOS pide confirmación, la opción queda pendiente hasta autorizarla en Ajustes del Sistema.
* **Color.** Cian, rosa, verde, naranja o morado.
* **Gráfica.** Área o barras en el historial del procesador.
* **Color según uso.** Verde por debajo de 60 %, naranja desde 60 % y rojo desde 85 %. Colorea los porcentajes y barras del panel, y las barras de la barra de menú. Si está desactivada, esas barras usan el color de acento, salvo la memoria de la barra de menú, que toma el color de la presión.
* **Icono estático.** Sustituye las barras de la barra de menú por un icono fijo.
* **Barra de menú.** Elige si se ven CPU, memoria, disco y red.
* **Secciones.** Muestra u oculta cada bloque del panel.

Los ajustes se guardan en las preferencias del sistema y se conservan al actualizar o desinstalar.

**Wi-Fi.** macOS no entrega el nombre de la red sin permiso de localización. Mac Stats no guarda la ubicación: el permiso solo sirve para mostrar el nombre del Wi-Fi. Si está denegado, la fila dice «Conectado» y el botón **Ajustes** abre Localización en Ajustes del Sistema.

**Desde la terminal.** Para ver una lectura y salir, sin abrir el icono:

```sh
/Applications/MacStats.app/Contents/MacOS/MacStats --dump
```

<p align="right">(<a href="#readme-top">volver arriba</a>)</p>

<a id="documentacion"></a>

## Documentación

| Documento | Contenido |
| --- | --- |
| [Instalación](docs/instalacion.md) | `.pkg` y Gatekeeper, `build.sh` paso a paso, instalar en una Mac nueva, comandos y desinstalar |
| [Solución de problemas](docs/solucion-de-problemas.md) | Errores de las Command Line Tools, contraseña, cuentas sin administrador e icono que no aparece |
| [Publicar una versión](docs/publicar.md) | Subir la versión, crear el release con una etiqueta, firmar el `.pkg` y el ruleset de las ramas |
| [Changelog](CHANGELOG.md) | Cambios de cada versión |

<p align="right">(<a href="#readme-top">volver arriba</a>)</p>

<a id="estructura"></a>

## Estructura

| Archivo | Qué es |
| --- | --- |
| `MacStatsMenu.swift` | Toda la app: lecturas del sistema, panel y menú. |
| `MakeIcon.swift` | Genera el icono de la app para Finder. |
| `Info.plist` | Metadatos del bundle, incluida la versión. |
| `build.sh` | Instala, empaqueta, desinstala y diagnostica. |
| `packaging/scripts/` | `preinstall` y `postinstall` del `.pkg`. |
| `.github/workflows/release.yml` | Con cada cambio de la app en `main` (no con los de documentación o CI) sube la versión, actualiza el `CHANGELOG.md`, compila el `.pkg` y publica el release. |
| `.github/rulesets/solo-owner-push.json` | Ruleset de GitHub que protege las ramas. |
| `docs/` | Documentación detallada. |

<p align="right">(<a href="#readme-top">volver arriba</a>)</p>

<a id="roadmap"></a>

## Roadmap

- [x] CPU, memoria, GPU, disco, red, papelera, encendido y batería
- [x] Indicadores configurables en la barra de menú
- [x] Instalador `.pkg` universal y releases automáticos
- [x] Capturas de pantalla en el README
- [ ] Firmar y notarizar el `.pkg` para que Gatekeeper no lo bloquee

Consulta los [issues abiertos](https://github.com/faritvidal/mac-stats/issues) para ver las funciones propuestas y los fallos conocidos.

<p align="right">(<a href="#readme-top">volver arriba</a>)</p>

<a id="contribuir"></a>

## Contribuir

Las contribuciones son bienvenidas. Si tienes una idea para mejorar el proyecto, abre un issue con la etiqueta `enhancement` o manda un pull request:

1. Haz un fork del proyecto
2. Crea tu rama (`git checkout -b feature/MiMejora`)
3. Haz commit de los cambios (`git commit -m 'Agrega MiMejora'`)
4. Sube la rama (`git push origin feature/MiMejora`)
5. Abre un pull request

Las ramas de este repositorio están protegidas por el ruleset [`solo-owner-push`](.github/rulesets/solo-owner-push.json), así que los cambios llegan siempre por pull request desde un fork.

<p align="right">(<a href="#readme-top">volver arriba</a>)</p>

<a id="licencia"></a>

## Licencia

Se distribuye bajo la licencia GPL-3.0. Consulta [`LICENSE`](LICENSE) para más información.

<p align="right">(<a href="#readme-top">volver arriba</a>)</p>

<a id="contacto"></a>

## Contacto

[@faritvidal](https://github.com/faritvidal)

Repositorio: [github.com/faritvidal/mac-stats](https://github.com/faritvidal/mac-stats)

<p align="right">(<a href="#readme-top">volver arriba</a>)</p>

<a id="agradecimientos"></a>

## Agradecimientos

* [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/)
* [Shields.io](https://shields.io/)
* [Best-README-Template](https://github.com/othneildrew/Best-README-Template)

<p align="right">(<a href="#readme-top">volver arriba</a>)</p>

<!-- ENLACES E IMÁGENES -->
[license-shield]: https://img.shields.io/badge/licencia-GPL--3.0-blue.svg?style=for-the-badge
[license-url]: LICENSE
[macos-shield]: https://img.shields.io/badge/macOS-13%2B-000000.svg?style=for-the-badge&logo=apple&logoColor=white
[macos-url]: https://www.apple.com/macos/
[swift-shield]: https://img.shields.io/badge/swift-5-F05138.svg?style=for-the-badge&logo=swift&logoColor=white
[release-shield]: https://img.shields.io/github/v/release/faritvidal/mac-stats?style=for-the-badge&label=release
[release-url]: https://github.com/faritvidal/mac-stats/releases/latest
[swift-badge]: https://img.shields.io/badge/Swift-F05138?style=for-the-badge&logo=swift&logoColor=white
[swift-url]: https://www.swift.org/
[appkit-badge]: https://img.shields.io/badge/AppKit-000000?style=for-the-badge&logo=apple&logoColor=white
[appkit-url]: https://developer.apple.com/documentation/appkit
[bash-badge]: https://img.shields.io/badge/Bash-4EAA25?style=for-the-badge&logo=gnubash&logoColor=white
[bash-url]: https://www.gnu.org/software/bash/
[actions-badge]: https://img.shields.io/badge/GitHub_Actions-2088FF?style=for-the-badge&logo=githubactions&logoColor=white
[actions-url]: https://github.com/features/actions
