#!/bin/bash
# Compila, instala, empaqueta o quita el icono de menú Mac Stats.
#   build.sh install     compila e instala en /Applications/MacStats.app
#   build.sh pkg         genera dist/MacStats-<versión>.pkg (instalador)
#   build.sh uninstall   quita el icono y el arranque al iniciar sesión
#   build.sh doctor      muestra qué falta en esta Mac (para diagnosticar)
#   build.sh version     muestra la versión que se va a compilar
#
# En una Mac recién instalada lo único que falta son las Command Line
# Tools de Xcode (swift + swiftc). El script las instala por su cuenta.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="/Applications/MacStats.app"
BIN="$APP/Contents/MacOS/MacStats"
PKG_ID="xyz.jokerlight.mac-stats.pkg"
DIST="$ROOT/dist"

CLT_DIR="/Library/Developer/CommandLineTools"
CLT_SWIFTC="$CLT_DIR/usr/bin/swiftc"
ONDEMAND_FILE="/tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress"
INSTALLER_APP="Install Command Line Developer Tools"
MIN_MACOS="13.0"

STAGE=""
SUDO_ALIVE=""
SWIFT_BIN=""
SWIFTC_BIN=""
SDK_PATH=""
SDK_ARGS=()

usage() {
  cat <<EOF
Uso: build.sh install | pkg | uninstall | doctor | version

  install     Compila MacStats.app, la copia a /Applications y abre el icono.
              Si esta Mac no tiene las herramientas de desarrollo, las instala.
  pkg         Compila una app universal (Apple Silicon + Intel) y genera el
              instalador dist/MacStats-<versión>.pkg. No instala nada.
  uninstall   Cierra el icono, quita el arranque al iniciar sesión y borra $APP.
  doctor      Solo muestra el estado de esta Mac (versión, herramientas, red).
  version     Muestra la versión de Info.plist.

Variables opcionales para pkg:
  ARCHS="arm64 x86_64"      arquitecturas a compilar (por defecto, las dos).
  PKG_SIGN_IDENTITY="..."   firma el .pkg con un «Developer ID Installer».
EOF
}

log() { printf '%s\n' "$*"; }
warn() { printf 'Aviso: %s\n' "$*" >&2; }
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

cleanup() {
  if [[ -n "$STAGE" && -d "$STAGE" ]]; then rm -rf "$STAGE" || true; fi
  if [[ -n "$SUDO_ALIVE" ]]; then kill "$SUDO_ALIVE" 2>/dev/null || true; fi
  return 0
}
trap cleanup EXIT

quit_menu() {
  if pgrep -f "$BIN" >/dev/null 2>&1; then
    pkill -f "$BIN" || true
    sleep 0.4
  fi
}

es_admin() { id -Gn 2>/dev/null | tr ' ' '\n' | grep -qx admin; }

# ---------------------------------------------------------------- herramientas

# /usr/bin/swift y /usr/bin/swiftc existen siempre, incluso en una Mac sin
# herramientas: son stubs que solo lanzan el instalador de Apple. Por eso
# `command -v swiftc` no dice nada útil. Hay que buscar el binario real.
toolchain_dir() {
  local dev=""
  dev="$(xcode-select -p 2>/dev/null || true)"
  if [[ -n "$dev" && -x "$dev/usr/bin/swiftc" ]]; then
    printf '%s\n' "$dev"
    return 0
  fi
  if [[ -x "$CLT_SWIFTC" ]]; then
    printf '%s\n' "$CLT_DIR"
    return 0
  fi
  return 1
}

# No basta con que el archivo esté: tras actualizar macOS las CLT viejas
# siguen en disco pero swiftc ya no arranca. Se prueba de verdad.
developer_tools_ready() {
  local dev=""
  dev="$(toolchain_dir)" || return 1
  "$dev/usr/bin/swiftc" --version >/dev/null 2>&1 || return 1
  "$dev/usr/bin/swift" --version >/dev/null 2>&1 || return 1
  printf '%s\n' "$dev"
}

needs_clt_reinstall() {
  [[ -d "$CLT_DIR" ]] || return 1
  developer_tools_ready >/dev/null 2>&1 && return 1
  return 0
}

# Rellena SWIFT_BIN, SWIFTC_BIN y SDK_PATH. A propósito no se toca el PATH:
# en macOS 27, invocar el swiftc de las CLT por ruta absoluta sin -sdk falla
# con «unable to load standard library for target ...».
activate_developer_tools() {
  local dev=""
  dev="$(developer_tools_ready)" || return 1
  if [[ "$(xcode-select -p 2>/dev/null || true)" != "$dev" ]]; then
    sudo xcode-select --switch "$dev" >/dev/null 2>&1 || true
  fi
  SWIFTC_BIN="$dev/usr/bin/swiftc"
  SWIFT_BIN="$dev/usr/bin/swift"
  SDK_PATH="$(xcrun --sdk macosx --show-sdk-path 2>/dev/null || true)"
  if [[ -n "$SDK_PATH" && -d "$SDK_PATH" ]]; then
    SDK_ARGS=(-sdk "$SDK_PATH")
  else
    SDK_ARGS=()
  fi
  return 0
}

# Una sola contraseña de administrador para todo el proceso.
requiere_admin() {
  es_admin || die "esta cuenta no es administradora. Entra con la cuenta de administrador de la Mac y vuelve a intentarlo."
  sudo -n true 2>/dev/null && return 0
  log "macOS va a pedir la contraseña de administrador de esta Mac."
  log "Se usa para instalar las herramientas y copiar la app a /Applications."
  sudo -v || die "sin la contraseña de administrador no se pueden instalar las herramientas."
}

# softwareupdate puede tardar muchos minutos; sin esto sudo vuelve a pedir
# la contraseña a mitad de la descarga.
keep_sudo_alive() {
  [[ -n "$SUDO_ALIVE" ]] && return 0
  ( while :; do sudo -n true 2>/dev/null || exit; sleep 50; done ) &
  SUDO_ALIVE=$!
  return 0
}

clt_label() {
  softwareupdate -l 2>/dev/null \
    | tr -d '\r' \
    | sed -n 's/^[[:space:]]*\* Label: \(.*[Cc]ommand [Ll]ine [Tt]ools.*\)$/\1/p' \
    | tail -n 1
}

# Ruta sin interfaz: el aviso de "instalación en curso" es lo que hace que
# softwareupdate ofrezca las CLT en una Mac que nunca tuvo Xcode.
install_clt_via_softwareupdate() {
  log "Buscando las herramientas en la actualización de software (puede tardar un minuto)..."
  sudo touch "$ONDEMAND_FILE" 2>/dev/null || true
  local label=""
  label="$(clt_label || true)"
  if [[ -z "$label" ]]; then
    sudo rm -f "$ONDEMAND_FILE" 2>/dev/null || true
    return 1
  fi
  log "Descargando e instalando: $label"
  log "Son varios cientos de MB; puede tardar bastante."
  local rc=0
  sudo softwareupdate -i "$label" --verbose || rc=1
  sudo rm -f "$ONDEMAND_FILE" 2>/dev/null || true
  [[ "$rc" -eq 0 ]] || return 1
  return 0
}

# Ruta con interfaz: el cuadro de Apple. Hay que pulsar «Instalar».
install_clt_via_gui() {
  log "Se abre el instalador de Apple."
  log "Pulsa «Instalar» en el cuadro y espera sin cerrarlo."
  log "El script sigue solo cuando el instalador termine."
  xcode-select --install >/dev/null 2>&1 || true

  local waited=0 idle=0 saw_installer=0
  while [[ "$waited" -lt 2400 ]]; do
    if developer_tools_ready >/dev/null 2>&1; then
      return 0
    fi
    if pgrep -f "$INSTALLER_APP" >/dev/null 2>&1; then
      saw_installer=1
      idle=0
    elif [[ "$saw_installer" -eq 1 ]]; then
      # El instalador ya se cerró y las herramientas no están: lo cancelaron.
      idle=$((idle + 5))
      if [[ "$idle" -ge 30 ]]; then
        warn "el instalador de Apple se cerró sin terminar."
        return 1
      fi
    elif [[ "$waited" -ge 90 ]]; then
      # Nunca apareció el cuadro (sesión sin interfaz, sin red, etc.).
      warn "no se pudo abrir el instalador de Apple."
      return 1
    fi
    sleep 5
    waited=$((waited + 5))
  done
  return 1
}

ensure_developer_tools() {
  if developer_tools_ready >/dev/null 2>&1; then
    return 0
  fi

  log "Esta Mac no tiene las herramientas de desarrollo de Xcode (swiftc)."
  log "Hacen falta para compilar Mac Stats. El script las instala solo."
  log "Necesita conexión a internet."

  requiere_admin
  keep_sudo_alive

  if needs_clt_reinstall; then
    log "Hay Command Line Tools viejas o incompletas en $CLT_DIR."
    log "Se borran y se reinstalan."
    sudo rm -rf "$CLT_DIR"
  fi

  if ! developer_tools_ready >/dev/null 2>&1; then
    install_clt_via_softwareupdate || true
  fi

  if ! developer_tools_ready >/dev/null 2>&1; then
    install_clt_via_gui || true
  fi

  if ! developer_tools_ready >/dev/null 2>&1; then
    die "las herramientas siguen sin estar instaladas.
  Instálalas a mano y vuelve a ejecutar ./build.sh install:
      xcode-select --install
  Pulsa «Instalar» en el cuadro de Apple y espera a que termine.
  Si el cuadro dice que ya están instaladas, borra la carpeta vieja:
      sudo rm -rf $CLT_DIR
      xcode-select --install"
  fi

  log "Herramientas de desarrollo listas."
  return 0
}

# ---------------------------------------------------------------------- app

check_sources() {
  local f=""
  for f in MakeIcon.swift MacStatsMenu.swift Info.plist; do
    [[ -f "$ROOT/$f" ]] || die "falta $ROOT/$f. Copia la carpeta completa de Mac Stats a esta Mac."
  done
}

app_version() {
  /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Info.plist" 2>/dev/null \
    || die "no se pudo leer CFBundleShortVersionString de $ROOT/Info.plist."
}

# Compila MacStats.app en $STAGE para las arquitecturas que se pasen.
# Con más de una, junta los binarios en uno universal con lipo.
build_bundle() {
  check_sources
  ensure_developer_tools
  activate_developer_tools || die "no se pudo activar swiftc."

  STAGE="$(mktemp -d)"

  "$SWIFT_BIN" ${SDK_ARGS[@]+"${SDK_ARGS[@]}"} "$ROOT/MakeIcon.swift" "$STAGE/AppIcon.iconset"
  iconutil -c icns "$STAGE/AppIcon.iconset" -o "$STAGE/AppIcon.icns"

  mkdir -p "$STAGE/MacStats.app/Contents/MacOS" "$STAGE/MacStats.app/Contents/Resources"
  local arch="" slices=()
  for arch in "$@"; do
    log "Compilando para $arch (macOS $MIN_MACOS o posterior)..."
    "$SWIFTC_BIN" ${SDK_ARGS[@]+"${SDK_ARGS[@]}"} -O -swift-version 5 \
      -target "$arch-apple-macos$MIN_MACOS" \
      -framework AppKit \
      -framework ServiceManagement \
      -framework CoreWLAN \
      -framework CoreLocation \
      -framework SystemConfiguration \
      -framework IOKit \
      -o "$STAGE/MacStats-$arch" \
      "$ROOT/MacStatsMenu.swift"
    slices+=("$STAGE/MacStats-$arch")
  done
  if [[ "${#slices[@]}" -eq 1 ]]; then
    mv "${slices[0]}" "$STAGE/MacStats.app/Contents/MacOS/MacStats"
  else
    lipo -create "${slices[@]}" -output "$STAGE/MacStats.app/Contents/MacOS/MacStats"
  fi
  cp "$ROOT/Info.plist" "$STAGE/MacStats.app/Contents/Info.plist"
  cp "$STAGE/AppIcon.icns" "$STAGE/MacStats.app/Contents/Resources/AppIcon.icns"
  codesign --force --sign - "$STAGE/MacStats.app"
}

install_app() {
  if ! es_admin && [[ ! -w "/Applications" ]]; then
    die "esta cuenta no es administradora y no puede escribir en /Applications. Entra con la cuenta de administrador de la Mac."
  fi
  build_bundle "$(uname -m)"

  # Solo se cierra la app que está corriendo cuando ya hay algo bueno que
  # instalar: si la compilación falla, la que estaba sigue abierta.
  quit_menu
  if ! rm -rf "$APP" 2>/dev/null; then
    sudo rm -rf "$APP"
  fi
  if ! cp -R "$STAGE/MacStats.app" "$APP" 2>/dev/null; then
    sudo cp -R "$STAGE/MacStats.app" "$APP"
  fi
  codesign --force --sign - "$APP" 2>/dev/null || sudo codesign --force --sign - "$APP"

  if ! open "$APP"; then
    warn "no se pudo abrir $APP automáticamente. Ábrela desde /Applications."
  fi
  log "Instalada en $APP"
}

# Genera dist/MacStats-<versión>.pkg: un instalador que copia la app a
# /Applications, cierra la versión anterior y abre la nueva.
build_pkg() {
  local f=""
  for f in preinstall postinstall; do
    [[ -f "$ROOT/packaging/scripts/$f" ]] || die "falta $ROOT/packaging/scripts/$f."
  done

  local version="" archs=() host_archs=""
  version="$(app_version)"
  read -r -a archs <<< "${ARCHS:-arm64 x86_64}"
  [[ "${#archs[@]}" -gt 0 ]] || die "ARCHS está vacío."
  host_archs="$(IFS=,; printf '%s' "${archs[*]}")"

  build_bundle "${archs[@]}"

  local root="$STAGE/pkgroot" scripts="$STAGE/scripts"
  local component="$STAGE/component.plist" dist_xml="$STAGE/distribution.xml"
  local out="$DIST/MacStats-$version.pkg"

  mkdir -p "$root/Applications" "$scripts" "$DIST"
  ditto "$STAGE/MacStats.app" "$root/Applications/MacStats.app"
  cp "$ROOT/packaging/scripts/preinstall" "$ROOT/packaging/scripts/postinstall" "$scripts/"
  chmod 755 "$scripts/preinstall" "$scripts/postinstall"

  # Sin esto, si existe otra copia de MacStats.app en el disco, Installer
  # «actualiza» esa copia en lugar de escribir en /Applications.
  pkgbuild --analyze --root "$root" "$component"
  plutil -replace 0.BundleIsRelocatable -bool NO "$component"

  pkgbuild \
    --root "$root" \
    --component-plist "$component" \
    --scripts "$scripts" \
    --identifier "$PKG_ID" \
    --version "$version" \
    --install-location / \
    "$STAGE/MacStats-component.pkg"

  cat > "$dist_xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>Mac Stats $version</title>
  <options customize="never" require-scripts="false" hostArchitectures="$host_archs"/>
  <domains enable_anywhere="false" enable_currentUserHome="false" enable_localSystem="true"/>
  <volume-check>
    <allowed-os-versions>
      <os-version min="$MIN_MACOS"/>
    </allowed-os-versions>
  </volume-check>
  <choices-outline>
    <line choice="default">
      <line choice="$PKG_ID"/>
    </line>
  </choices-outline>
  <choice id="default"/>
  <choice id="$PKG_ID" visible="false">
    <pkg-ref id="$PKG_ID"/>
  </choice>
  <pkg-ref id="$PKG_ID" version="$version" onConclusion="none">MacStats-component.pkg</pkg-ref>
</installer-gui-script>
EOF

  local sign_args=()
  if [[ -n "${PKG_SIGN_IDENTITY:-}" ]]; then
    sign_args=(--sign "$PKG_SIGN_IDENTITY")
  fi
  rm -f "$out"
  productbuild \
    --distribution "$dist_xml" \
    --package-path "$STAGE" \
    ${sign_args[@]+"${sign_args[@]}"} \
    "$out"

  (cd "$DIST" && shasum -a 256 "$(basename "$out")" > "$(basename "$out").sha256")

  log "Instalador listo: $out"
  log "SHA-256:          $(cut -d ' ' -f 1 "$out.sha256")"
  if [[ -z "${PKG_SIGN_IDENTITY:-}" ]]; then
    log "El .pkg no está firmado con Developer ID: macOS lo bloqueará la primera vez."
    log "Ver «Instalar con el .pkg» en el README."
  fi
}

uninstall_app() {
  if [[ -x "$BIN" ]]; then
    "$BIN" --unregister-login || true
  fi
  quit_menu
  if [[ -d "$APP" ]]; then
    if ! rm -rf "$APP" 2>/dev/null; then
      sudo rm -rf "$APP"
    fi
    log "Desinstalada: $APP"
  else
    log "Mac Stats no está en $APP"
  fi
  # Si se instaló con el .pkg, macOS guarda un recibo; se borra también.
  if pkgutil --pkg-info "$PKG_ID" >/dev/null 2>&1; then
    sudo pkgutil --forget "$PKG_ID" >/dev/null 2>&1 || true
  fi
}

doctor() {
  log "Mac Stats $(app_version 2>/dev/null || echo '?') — diagnóstico de esta Mac"
  log "macOS:        $(sw_vers -productName 2>/dev/null) $(sw_vers -productVersion 2>/dev/null) ($(uname -m))"
  if es_admin; then
    log "Usuario:      $(id -un) (administrador)"
  else
    log "Usuario:      $(id -un) (SIN permisos de administrador)"
  fi
  log "xcode-select: $(xcode-select -p 2>/dev/null || echo '(sin configurar)')"
  local dev=""
  if dev="$(developer_tools_ready)"; then
    log "Herramientas: listas en $dev"
    log "swiftc:       $("$dev/usr/bin/swiftc" --version 2>&1 | head -n 1)"
  else
    log "Herramientas: NO instaladas ni utilizables"
  fi
  if curl -sI --max-time 8 https://swscan.apple.com >/dev/null 2>&1; then
    log "Red:          OK (Apple responde)"
  else
    log "Red:          sin acceso a Apple (revisa Wi-Fi, proxy o firewall)"
  fi
}

case "${1:-}" in
  install) install_app ;;
  pkg) build_pkg ;;
  uninstall) uninstall_app ;;
  version) app_version ;;
  doctor) doctor ;;
  *) usage; exit 2 ;;
esac
