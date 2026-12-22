# Publicar una versión

[← Volver al README](../README.md)

Para mantenedores. Cada release de GitHub lleva el `.pkg` universal y su `.sha256`.

**No hay pasos manuales.** Cada vez que algo entra en `main` (un pull request mergeado o un push), el workflow [`.github/workflows/release.yml`](../.github/workflows/release.yml):

1. Calcula la versión siguiente con [git-cliff](https://git-cliff.org) a partir de los commits desde la última etiqueta: `feat:` sube la menor (1.1.0 → 1.2.0), `feat!:` o `BREAKING CHANGE` la mayor, y cualquier otro commit (`fix:`, `docs:` o sin prefijo) el parche.
2. Escribe esa versión en `Info.plist` (`CFBundleShortVersionString`, y `CFBundleVersion` sube en 1).
3. Añade su sección al principio de `CHANGELOG.md` (las anteriores no se tocan).
4. Hace commit (`chore(release): vX.Y.Z`), crea la etiqueta y la sube.
5. Compila el `.pkg` en un runner de macOS y crea el release con las notas de esa versión.

Si no hay commits nuevos desde la última etiqueta, no publica nada. Tampoco si el push solo cambia documentación (los `.md`, `docs/`, `images/`), GitHub Actions (`.github/`) o la configuración de herramientas: el workflow ni arranca (`paths-ignore`) y esos commits salen en la siguiente release que cambie la app. Para que el changelog quede claro, escribe los commits con [Conventional Commits](https://www.conventionalcommits.org/es/v1.0.0/) (`feat: …`, `fix: …`). Los que no lo siguen aparecen en **Otros**.

Lanzado a mano desde la pestaña **Actions**, el workflow solo compila el `.pkg` y lo deja como artefacto, sin versión nueva ni release. Para probarlo en local: `./build.sh pkg` y `open dist/MacStats-<versión>.pkg`.

**Firmar el `.pkg`.** Con un certificado «Developer ID Installer» en el llavero, `PKG_SIGN_IDENTITY="Developer ID Installer: Nombre (TEAMID)" ./build.sh pkg` lo firma y Gatekeeper deja de bloquearlo (para que no muestre ningún aviso hace falta además notarizarlo con `xcrun notarytool`). El workflow publica el `.pkg` sin firmar.

## Ruleset de las ramas

Las ramas del repositorio están protegidas por el ruleset [`solo-owner-push`](../.github/rulesets/solo-owner-push.json): solo el dueño puede crear, actualizar o borrar ramas, y no se permite force-push. La app GitHub Actions también puede saltárselo: la necesita el workflow de release para subir el commit de la versión a `main`. Para proponer un cambio, haz un fork y abre un pull request.

El ruleset se aplica en GitHub, no desde este archivo. Si se cambia el JSON, hay que actualizarlo también en el repositorio:

```bash
gh api -X PUT repos/faritvidal/mac-stats/rulesets/<id> --input .github/rulesets/solo-owner-push.json
```
