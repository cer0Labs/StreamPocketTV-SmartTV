Instalador de StreamPocketTV en la tele: una app de móvil (Flutter; Android primero, iPhone después) que cualquiera pueda usar solo, aunque sea mayor y
no sepa de tecnología. Eso manda sobre todo lo demás.

Vale para varias marcas. Samsung funciona; LG y VIDAA (Hisense) están hechas y sin probar en una tele de verdad. Sustituye a
`../StreamPocketTV-samsung`, de donde viene el historial: allí no se toca nada.

Los otros proyectos, al lado de este:
- `../StreamPocketTV-tizen` hace la app de la tele. Su `npm run wgt` y su `npm run antiguas:wgt` (teles de 2017 a 2021) dejan los dos
  paquetes que se meten aquí con `dart run tool/bring_app.dart`. Van siempre a la vez y con la misma versión.
- `../StreamPocketTV-webOS` hace la de LG. Su `npm run package` y su `npm run antiguas:package` (teles de 2018 a 2021) dejan en `build` los dos paquetes
  que se meten aquí con `dart run tool/bring_lg.dart`. También van siempre a la vez y con la misma versión.
- `../StreamPocketTV-vidaa` hace la de VIDAA, que es una página web: aquí solo se dice dónde está, con `dart run tool/bring_vidaa.dart`. Sin ese
  dato, el instalador ni busca esas teles.
- Esa app es de código cerrado y este repositorio es público: ni el `.wgt` ni el `.ipk` entran nunca en git. Sí se adjunta, ya firmado, a cada publicación de
  GitHub: cómo, en README.md, «Publicar una versión».

Cómo tiene que ser la app:
- Una sola cosa por pantalla. Un botón principal, siempre abajo. Nunca más de dos preguntas seguidas.
- El móvil hace todo lo que pueda hacer él. A la persona se le pregunta solo lo que el móvil no puede ver.
- Un «no» nunca deja sin salida: la app pasa sola a la siguiente manera de hacerlo.
- Nada es culpa de quien la usa. Ni «error», ni «incorrecto», ni palabras técnicas: ni IP, ni puerto, ni certificado.
- Las palabras son siempre las mismas: la tele, el móvil, el mando, el aro; en la tele se «pulsa» y se «elige», en el móvil se «toca».
- Lo que manda es lo que dice la tele, no lo que recuerda la app. Cualquier paso se puede repetir.
- Un cambio en un texto se hace en los ocho idiomas de `assets/texts`. Un test comprueba que no falte ninguno. Lo que pone en la tele no se escribe
  en ellos: está en `tv.json`, y sale en el idioma de la tele.
- Lo que hace el móvil solo en la tele, la persona lo ve y puede decir que no ha salido bien. «Aceptar» no se pulsa hasta que lo confirma.

Cómo se trabaja:
- Cada marca tiene su motor, sin Flutter: `packages/samsung_tv`, `packages/lg_tv` y `packages/vidaa_tv`. Lo que comparten está en `packages/tv_core`, y un motor no usa otro.
- La persona no elige marca: la app la reconoce.
- `lib/src/guide.dart` decide la pantalla; los pasos que son solo de una marca, `lib/src/guide_lg.dart` y `lib/src/guide_vidaa.dart`. Lo demás solo pinta.
- Todo se prueba contra la tele de mentira de cada marca (`fake_tv.dart`, `fake_lg_tv.dart` y `fake_vidaa_tv.dart`), que imita lo que se sabe de las de verdad. Si una tele real hace
  otra cosa, primero se cambia la de mentira, luego se ve fallar un test y después se arregla la app.
- Lo que no se pueda comprobar sin una tele se apunta en `docs/por-verificar.md`. Lo aprendido, en `docs/teles-samsung.md`, `docs/teles-lg.md` y `docs/teles-vidaa.md`.
- Después de tocar una pantalla, dibujarlas todas y mirarlas: `flutter test tool/screens_test.dart --dart-define=OUT=carpeta`, también con
  `SIZE=360x640` y con `SCALE=2.0`.
- Sin dependencias nuevas si se resuelve con poco código.
- Cada función exportada lleva un comentario breve. Un arreglo lleva su test.
- Cada vez que cambia la versión del instalador se publica en GitHub, en cuanto ese cambio está en `main`: los botones de streampocket.app descargan la
  última publicada, y hasta entonces dan la anterior. Cómo, en README.md, «Publicar una versión». No está hecho hasta comprobar que el enlace de la web
  descarga ese mismo APK.
- Con cada una se suben también los paquetes de la tele a `../StreamPocketTV-SmartTV-binaries`, que es privado: de ahí los coge el Mac para compilar la
  versión de iPhone. Si no, los compilaría con los viejos.

Trampas ya encontradas:
- En los dibujos no va ningún código ni número de ejemplo que haya que copiar de la tele: alguien copiaría el del dibujo.
- `Socket.address` da la dirección de la tele, no la del móvil. La del móvil se le pregunta al sistema (`Phone.addressFor`).
- No pedir `ACCESS_LOCAL_NETWORK` mientras `targetSdk` sea 36: pedirlo quita el permiso automático y la app no vería ninguna tele.
- Ante Samsung, la app se presenta primero como Chrome (`samsung_page.dart`). Cambiarlo solo si se ve terminar una entrada de verdad de otra manera.
- En Android, no poner `onNavigationRequest` en la página de Samsung: el componente para cada paso y lo repite por su cuenta. En iPhone sí hace falta.
- La página de Samsung solo admite volver a `http://localhost:4794/signin/callback`, letra por letra.
- El certificado de autor de casa tiene que acabar antes de 2027, y la clave de firma no se puede cambiar nunca.
- Un móvil solo acepta una versión nueva de la app de la tele si la firmó la misma clave que la que lleva dentro, y con el mismo formato
  (`authorOf`): cambiar cómo se escribe la firma dejaría sin actualizaciones a los instaladores que ya hay.
- Una guía que falla a la primera se nota; la que falla a la segunda deja a la gente dando vueltas. Cada «no» tiene que llevar a otro sitio.
- Con la pantalla apagada, Android corta las conexiones a los pocos segundos: por eso no se deja apagar.
- Comprobar la firma del paquete cuesta segundos en un móvil lento: fuera del hilo principal, o la pantalla se queda parada.
- `flutter test` tarda: los tests de la guía van en varios ficheros para que se pasen a la vez.
- A una LG solo se le dan las órdenes que le da la herramienta oficial: su usuario puede muy poco. La tele de mentira se comprueba con esa herramienta.
- El `.ipk` de LG no va firmado por dentro. Su firma va en otro fichero (`.ipk.sig`) y es de la misma clave que la de Samsung: sin ella no se descarga.
- La app de LG caduca a las 1000 horas. Se alarga sola al abrirse, con el identificador que le pasa el instalador (`lg/devMode.ts`, en su proyecto). Si no se
  ha podido comprobar que eso funciona, se le explica a la persona el botón «EXTEND».
- El emulador de Android pierde lo que le llega por una conexión que lleve callada tres segundos. No es un fallo de la app: se ve igual con `nc`.
- En Windows, un puerto cerrado tarda dos segundos en contestar, y tapa tests con los tiempos mal puestos que en Linux, donde los pasa GitHub, fallan.

Licencias: solo se puede tomar código MIT, BSD o Apache. Apps2Samsung es MIT hasta la 3.2.1 incluida; las siguientes son GPL y no se abren ni
se copian. Del SDK de Tizen no se reparte nada: con él se firma en el PC, y ya está.

Claves, fuera del repositorio y sin enseñarlas nunca. Perder cualquiera impide actualizar para siempre:
- La de Android, que dice `android/key.properties` (tampoco se sube). Sin ella, el APK sale firmado con la de depuración y no se puede repartir.
- La de autor de la app de la tele, en la carpeta `tizen` que hay junto a la de Android.

Privacidad: ni direcciones, ni nombres, ni cuentas, ni identificadores de teles en el código, los documentos, los tests o los commits. Los
registros no llevan el acceso de Samsung ni el identificador de la tele.
