# StreamPocketTV para tu tele

Una app de móvil que pone StreamPocketTV en la tele, paso a paso y sin saber de tecnología. Es gratis y de código abierto.

- **Samsung, de 2017 en adelante:** funciona.
- **LG, de 2018 en adelante:** hecho, pero sin probar en una tele de verdad. LG borra las apps puestas así si pasan 1000 horas sin alargar el plazo: la app lo alarga sola cada vez
  que se abre.
- **VIDAA (Hisense y otras):** hecho, pero sin probar en una tele de verdad. Ahí la app es una página web, y solo entra en servidores con `https`.

*A phone app that installs StreamPocketTV on a Samsung TV (2017 or newer), one step at a time, for people with no technical knowledge. LG is on its way.
[English summary below](#in-english).*

![Cuatro pasos de la app](docs/pantallas.png)

## Cómo es

La persona enciende la tele, coge el mando y toca «Empezar». El móvil encuentra la tele, le pide permiso para hacer de mando y a partir de ahí
**lo hace casi todo él**: abre los ajustes, escribe el código, rellena la ventana y comprueba que está bien. A la persona solo se le
pregunta lo que el móvil no puede ver: «¿ha salido esta ventana en la tele?».

- Una sola cosa por pantalla, con un dibujo de lo que se verá en la tele y del botón que hay que pulsar.
- Letra y botones enormes, y un botón que lee cada pantalla en voz alta.
- Si algo sale mal, dice qué hacer. Nunca es culpa de quien lo usa, y ningún «no» deja sin salida.
- Al volver otro día avisa si hay una versión nueva, y la pone con un toque.
- En español, inglés, francés, alemán, italiano, portugués, ruso y chino. Los botones de la tele los nombra en el idioma de la tele.

Las teles de 2023 en adelante piden además entrar con una cuenta de Samsung. Es gratis, y se hace dentro de la app, en la página de Samsung.

## Estado

**Probada en una tele real, de 2017**: instala la app y la actualiza. En las demás solo se ha probado contra una tele Samsung de mentira que imita
a las de verdad. Lo que falta por mirar está en [docs/por-verificar.md](docs/por-verificar.md).

La versión de Android está completa. La de iPhone usa el mismo código y compila, pero aún no se ha probado en ninguno.

## Descargarla

La última versión se descarga desde [streampocket.app](https://streampocket.app) o desde
[las publicaciones de este repositorio](https://github.com/cer0Labs/StreamPocketTV-SmartTV/releases/latest). De los ficheros que
hay ahí, solo hace falta el APK: los demás los coge la app sola.

## Privacidad

No hay servidores propios, ni anuncios, ni estadísticas, y quien la hace no recibe ningún dato. Busca la tele entre los aparatos de la casa, y habla
con Samsung si hace falta su certificado y con GitHub para saber si hay una versión nueva. La contraseña de Samsung se escribe en la página de
Samsung, y la app no la ve. Todo lo que envía y lo que guarda está en [PRIVACY.md](PRIVACY.md).

## Compilarla

Hace falta Flutter 3.38.7.

```
flutter pub get
dart run tool/bring_app.dart        # mete dentro la app de las teles Samsung
dart run tool/bring_lg.dart         # la de las LG
dart run tool/bring_vidaa.dart http://…   # y dónde está la de las que llevan VIDAA, si ya está publicada
flutter build apk --release --target-platform android-arm,android-arm64
```

La app de la tele (`StreamPocketTV.wgt` y, para las de 2017 a 2021, `StreamPocketTV-2017.wgt`) es de código cerrado y no está aquí. La de las LG,
`StreamPocketTV.ipk` y, para las de 2018 a 2021, `StreamPocketTV-2018.ipk`, tampoco. Sin ellas, el instalador compila y se pueden pasar todas las
pruebas, pero no tiene nada que instalar.

Hay dos claves que no se suben nunca:

- La de Android, que dice `android/key.properties`. Sin ella, el APK va firmado con la de depuración: vale para probar, no para repartirlo.
- La de autor de la app de la tele. `tool/bring_app.dart` la usa para firmarla para las teles de 2017 a 2022, y `tool/bring_lg.dart`, para que el instalador
  sepa que una versión de LG descargada es nuestra. Cómo se hace, en
  [docs/teles-samsung.md](docs/teles-samsung.md#firmar).

### Publicar una versión

En **cada** publicación de GitHub, aunque solo cambie el instalador, van siete ficheros:

1. El APK, siempre con el nombre `StreamPocketTV-SmartTV.apk`, sin la versión: es el que descargan los botones de Samsung, LG y Hisense de
   [streampocket.app](https://streampocket.app).
2. `assets/tv/StreamPocketTV.wgt`, **ya firmado** por `tool/bring_app.dart`, con el nombre `StreamPocketTV-<versión>.wgt`: es lo que se descargan los
   móviles que ya tienen el instalador. Solo lo aceptan si lo firmó la misma clave que el que llevan dentro.
3. `assets/tv/StreamPocketTV-2017.wgt`, con el nombre `StreamPocketTV-2017-<versión>.wgt`: lo mismo, para las teles de 2017 a 2021. Los dos, siempre
   de la misma versión.
4. `assets/tv/StreamPocketTV.ipk`, con el nombre `StreamPocketTV-<versión>.ipk`: la de las LG.
5. `assets/tv/StreamPocketTV-2018.ipk`, con el nombre `StreamPocketTV-2018-<versión>.ipk`: lo mismo, para las de 2018 a 2021. Los dos, siempre de la
   misma versión.
6. y 7. Las firmas de esos dos, que hace `tool/bring_lg.dart`: se llaman igual, con `.sig` detrás. Sin ellas, los móviles no se los descargan.

Tiene que ser una publicación normal: las marcadas como «pre-release» no las ven.

Se hace cada vez que cambia la versión del instalador, con el cambio ya en `main` y los siete ficheros en `build/publicacion-<versión>`:

```
gh release create v<versión> build/publicacion-<versión>/* --target main --title "<versión>" --notes "<qué cambia>"
curl -sL https://github.com/cer0Labs/StreamPocketTV-SmartTV/releases/latest/download/StreamPocketTV-SmartTV.apk | sha256sum
sha256sum build/publicacion-<versión>/StreamPocketTV-SmartTV.apk   # tiene que salir lo mismo
```

Y a la vez, los paquetes de la tele van al repositorio privado `StreamPocketTV-SmartTV-binaries`, que está al lado de este. En su README se cambia
también la versión:

```
cp assets/tv/*.wgt assets/tv/*.ipk assets/tv/*.sig assets/tv/vidaa.json ../StreamPocketTV-SmartTV-binaries/tv/
```

### Probarla sin tele

```
cd packages/samsung_tv
dart run bin/fake_tv.dart --tizen 6.5 --phone 10.0.2.15
```

Con `--tizen 3.0` es una tele de 2017, con su menú.

Enciende una Samsung de mentira que un emulador de Android encuentra solo. Se maneja desde <http://localhost:8099>. Con `--tizen 7.0` o más, la app
pide una cuenta de Samsung de verdad.

Hay también [una LG de mentira](docs/teles-lg.md#la-tele-de-mentira) y [una con VIDAA](docs/teles-vidaa.md#la-tele-de-mentira).

Los tests recorren la guía entera contra ella, también cuando algo falla: `flutter test`, y `dart test` en cada carpeta de `packages`. En un Mac hay que
darle antes sus direcciones, y repetirlo cada vez que se reinicie: `sudo ifconfig lo0 alias 127.0.0.2 up`, y lo mismo con 127.0.0.5 y 127.0.0.9.

### Cómo está hecha

| Dónde | Qué |
| --- | --- |
| `packages/tv_core` | Lo que vale para cualquier marca: recorrer la red de casa y por qué no contesta una tele |
| `packages/samsung_tv` | El motor de Samsung, en Dart puro: buscar teles, el mando, los certificados, firmar e instalar. Y su tele de mentira |
| `packages/lg_tv` | El de LG: buscar teles, ver qué les falta, su clave e instalar. Y su tele de mentira |
| `packages/vidaa_tv` | El de VIDAA: buscar teles, emparejarse y poner el icono. Y su tele de mentira |
| `lib/src/guide.dart` | La guía: qué pantalla toca en cada momento. No sabe cómo se pintan. Los pasos de LG, en `guide_lg.dart`; los de VIDAA, en `guide_vidaa.dart` |
| `lib/src/drawings` | Los dibujos de la tele y del mando |
| `assets/texts` | Los textos, un fichero por idioma, y `tv.json`, con lo que pone en la tele en cada uno |
| `tool/screens_test.dart` | Dibuja todas las pantallas en una hoja, para revisarlas |

## Licencia

[MIT](LICENSE). Parte del código de [Apps2Samsung](https://github.com/Apps2Samsung/Apps2Samsung) 3.2.1 y de
[tizen-sdb](https://github.com/PatrickSt1991/tizen-sdb) 1.1.9, de Patrick Stel, y de [Sidee](https://github.com/Empi9245/Sidee) 0.1.4.2, también MIT. Lo que no es nuestro está en
[NOTICE.md](NOTICE.md). La app de la tele, el nombre StreamPocketTV y su logotipo no van incluidos en esta licencia.

Samsung es una marca de Samsung Electronics Co., Ltd. Tizen es una marca registrada de The Linux Foundation. Este proyecto no tiene relación con
ninguna de las dos.

## In English

StreamPocketTV is not in Samsung's store yet, so it has to be sideloaded: Developer Mode, the phone's address typed on the TV, a real
reboot and, on 2023 and newer sets, a certificate from a Samsung account. This app does nearly all of it. The phone acts as the TV's
network remote, opens the right menu, types the code and the address, and asks the person only what it cannot see. Every step has a drawing of the
TV and of the remote, very large text and a read-aloud button, and every "no" leads to another way.

The engine (`packages/samsung_tv`) is plain Dart and has no Flutter in it. It finds TVs, drives the remote channel, gets Samsung's
certificates, signs `.wgt` packages and speaks the `sdbd` protocol. It also contains a fake Samsung TV that checks signatures by the same rules as
Tizen's open source code, so the whole guide runs in tests without a TV. **It has been tried on one real TV, from 2017.** The iPhone version
compiles, but has not run on any iPhone. For LG TVs (2018 or newer) there is a second engine, `packages/lg_tv`: the person turns on LG's Developer Mode,
and the phone does the rest. **It has not been tried on a real LG yet.**

MIT licensed, except the StreamPocketTV name and logo. The TV app itself is closed source and is not in this repository. What the app sends and
stores is described in [PRIVACY.md](PRIVACY.md#privacy).
