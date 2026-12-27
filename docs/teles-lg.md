# Lo que se sabe de las teles LG

Reunido el 27 de diciembre de 2026 de la documentación de LG, de su herramienta para programadores (`@webos-tools/cli` 3.2.6, Apache 2.0) y de dos proyectos
libres que hablan con estas teles. **No se ha probado en ninguna.** Lo que falta por comprobar está en [por-verificar.md](por-verificar.md#lg).

## Qué tele es

Contestan por un WebSocket en `wss://TELE:3001` y, las antiguas, también en `ws://TELE:3000`. El certificado se lo hacen ellas.

- Al saludo `{"type":"hello"}` contestan sin pedir permiso: identificador, versión del sistema y a veces el nombre.
- Después, `ssap://system/getSystemInfo` da el modelo. Las nuevas lo dicen sin permiso; las otras contestan con un error y se sigue sin él.
- LG le pone nombre de año al sistema: webOS 22 es la versión 7 por dentro, webOS 23 la 8, y así hasta webOS 26, que es la 11. La app de la tele pide
  webOS 22.

## El modo desarrollador

Lo enciende la persona. El móvil no puede, por ahora:

1. Crear una cuenta en <https://webostv.developer.lge.com>.
2. Instalar en la tele la app **Developer Mode**, de la tienda de LG, y entrar con esa cuenta.
3. Encender **Dev Mode Status**. La tele se reinicia.
4. Volver a abrirla y encender **Key Server**. Abajo a la izquierda sale un código de seis caracteres, que distingue mayúsculas.

**Caduca.** Dura 1000 horas, según otros proyectos; LG no dice cuántas. Al acabarse, la tele apaga el modo desarrollador y borra las apps que se
instalaron con él. Se alarga con **EXTEND**, en esa misma app, antes de que llegue a cero.

## Instalar

| Puerto | Qué hay | Cuándo |
| --- | --- | --- |
| 9991 | `GET /webos_rsa`: su clave SSH, cifrada con el código | Con Key Server encendido |
| 9922 | SSH, con el usuario `prisoner` | Con el modo desarrollador |

Con la clave guardada, Key Server ya no hace falta. Las órdenes son, letra por letra, las de la herramienta de LG: ese usuario puede muy poco, y
con otras no se sabe qué pasaría.

1. Copiar el `.ipk` en `/media/developer/temp` con `cat`. La herramienta prueba antes por SFTP y, si no hay, hace esto mismo.
2. Comparar el MD5 de los últimos 200 bytes.
3. `luna-send-pub -i luna://com.webos.appInstallService/dev/install`, y leer hasta que `details.state` diga `installed` o algo con `failed`.
4. Borrar lo copiado.

**El paquete no va firmado.** En una Samsung, el móvil sabe que una actualización es nuestra por la firma del `.wgt`. Aquí hay que darle otra manera
antes de que se descargue ninguna.

## Trampas

- `dartssh2` solo firma con SHA-256. La herramienta de LG, si la tele no anuncia nada, firma con SHA-1. Se le ofrecen las dos (`LgKey.identities`).
- `dartssh2` tampoco ofrece los cifrados antiguos si no se le piden (`shell.dart`).
- En Windows, llamar a un puerto cerrado tarda dos segundos en fallar: por eso son lentos los tests de «qué le falta».

## La tele de mentira

`dart run lg_tv:fake_lg_tv`, en `packages/lg_tv`. Con `--old`, solo sabe el cifrado de hace años.

Se ha comprobado con la herramienta de LG, que instala, lista, abre y quita una app en ella sin notar la diferencia. Para repetirlo, con la tele de mentira
encendida:

```
npx -p @webos-tools/cli ares-setup-device -a falsa -i "username=prisoner" -i "host=127.0.0.1" -i "port=9922"
npx -p @webos-tools/cli ares-novacom --getkey --passphrase A1b2C3 -d falsa
npx -p @webos-tools/cli ares-install -d falsa fichero.ipk
```

## Fuentes

- [Developer Mode](https://webostv.developer.lge.com/develop/getting-started/developer-mode-app) y
  [la herramienta](https://webostv.developer.lge.com/develop/tools/cli-dev-guide), de LG.
- [aiowebostv](https://github.com/home-assistant-libs/aiowebostv) y
  [Connect SDK](https://github.com/ConnectSDK/Connect-SDK-Android-Core), los dos Apache 2.0: el saludo.
- [stremio-webos26](https://github.com/n0n3333/stremio-webos26) y la
  [guía de Moonfin](https://github.com/Moonfin-Client/Smart-TV/wiki/Installation-and-Sideloading): cuánto dura el modo desarrollador y cómo se renueva.
