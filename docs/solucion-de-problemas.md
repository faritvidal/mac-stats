# Solución de problemas

[← Volver al README](../README.md)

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
