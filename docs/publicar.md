# Publicar una versión

[← Volver al README](../README.md)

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
   git tag -a v1.1.0 -m "Mac Stats 1.1.0"
   git push origin v1.1.0
   ```

El workflow [`.github/workflows/release.yml`](../.github/workflows/release.yml) compila el `.pkg` en un runner de macOS, comprueba que la etiqueta coincide con `Info.plist`, toma las notas de esa versión del `CHANGELOG.md` y crea el release. También se puede lanzar a mano desde la pestaña **Actions** para obtener el `.pkg` como artefacto sin publicar nada.

**Firmar el `.pkg`.** Con un certificado «Developer ID Installer» en el llavero, `PKG_SIGN_IDENTITY="Developer ID Installer: Nombre (TEAMID)" ./build.sh pkg` lo firma y Gatekeeper deja de bloquearlo (para que no muestre ningún aviso hace falta además notarizarlo con `xcrun notarytool`). El workflow actual publica el `.pkg` sin firmar.

## Ruleset de las ramas

Las ramas del repositorio están protegidas por el ruleset [`solo-owner-push`](../.github/rulesets/solo-owner-push.json): solo el dueño puede crear, actualizar o borrar ramas, y no se permite force-push. Para proponer un cambio, haz un fork y abre un pull request.

El ruleset se aplica en GitHub, no desde este archivo. Si se cambia el JSON, hay que actualizarlo también en el repositorio:

```bash
gh api -X PUT repos/faritvidal/mac-stats/rulesets/<id> --input .github/rulesets/solo-owner-push.json
```
