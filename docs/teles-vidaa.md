# Lo que se sabe de las teles con VIDAA

VIDAA es el sistema de casi todas las Hisense, y también de algunas Toshiba, Loewe y otras. Reunido el 27 de diciembre de 2026 leyendo tres proyectos
con licencia MIT: [Sidee](https://github.com/Empi9245/Sidee), [pyvidaa](https://github.com/warrenrees/pyvidaa) y
[alvidaa](https://github.com/carteakey/alvidaa). VIDAA no publica nada de esto. **No se ha probado en ninguna tele.** Lo que falta por comprobar está en
[por-verificar.md](por-verificar.md#vidaa).

Las Hisense con Google TV o Fire TV no llevan VIDAA: ahí se usa la app de Android.

## Qué se instala

Nada. Una app es una **página web**, y lo que se pone en la tele es un icono que la abre. Por eso:

- La página tiene que estar publicada en algún sitio. La hace `../StreamPocketTV-vidaa`.
- Se pone al día sola. Solo hay que volver a poner el icono si cambia la dirección o el dibujo.
- La dirección no se puede cambiar sin que la persona pierda su sesión: la tele la guarda por dirección.

## Encontrarla

Todas escuchan en el puerto **36669**, que no usa nadie más. Con eso basta para encontrarlas, igual que a las otras marcas. Su app lo hace con un aviso a
toda la red, y hay teles que no lo contestan.

Quién es lo cuenta en `http://TELE:PUERTO/MediaServer/rendererdevicedesc.xml`. El puerto cambia: 18400, 38400 u 80. De `modelDescription` se usan `brand`
(la marca en tres letras: `his`, `tos`…) y `transport_protocol`. Lleva también direcciones MAC, que no se leen. Alguna tele no cuenta nada: se sigue sin
ello.

## Entrar

Es MQTT 3.1.1 con cifrado. La tele comprueba tres cosas:

1. **Un certificado.** Las modernas solo hacen caso al de la app de VIDAA para el móvil. Las antiguas, a cualquiera o a ninguno.
2. **Usuario y contraseña**, que se calculan con la hora de la tele (`credentials.dart`). Ha habido cuatro maneras, y cada tele admite una. Con
   `transport_protocol` 3290 o más, la nueva. Si la rechaza, se prueban las otras, una vez cada una.
3. **Un número de cuatro cifras** que enseña en la pantalla durante un minuto. Al acertarlo da una clave para dos días y otra para renovarla, que dura
   treinta. Las antiguas no dan claves: se acuerdan del nombre del móvil.

El nombre del móvil ante la tele es inventado, con forma de dirección MAC. Se conserva, porque cada uno nuevo ocupa un sitio en ella.

### El certificado

**No está en este repositorio, y no es un olvido.** Es de VIDAA: va dentro de su app, con su clave privada. Sidee lo reparte ofuscado; pyvidaa no lo
incluye «por motivos legales». Que esos proyectos sean MIT no lo cambia: nadie puede dar permiso sobre algo que no es suyo.

El instalador lo lleva solo si quien lo compila se lo da (`tool/bring_vidaa.dart --identity`), y cualquiera que tenga ese APK podría sacarlo. Sin él, solo
entra en las teles antiguas; en las demás dice que no la dejan entrar.

## Poner el icono

Se le dice por `/remoteapp/tv/ui_service/MÓVIL/actions/uievent`, con el nombre, la dirección de la página y la del dibujo. No contesta: hay que pedirle
la lista de apps (`actions/applist`) y mirar si está. Recién encendida puede tardar, y hay teles que no dicen qué dirección abre cada icono.

No es una vía oficial. Una actualización de la tele puede cerrarla cualquier día.

## Lo que se sabe que falla

- Algunas Toshiba y Loewe rechazan las cuatro maneras de entrar.
- En una con VIDAA 6, Sidee pidió el icono y la tele no lo puso.

## La tele de mentira

`dart run vidaa_tv:fake_vidaa_tv`, en `packages/vidaa_tv`. Con `--old`, es de las que no dan claves. El número que «enseña» sale en la terminal. Las
contraseñas se comprueban contra las que publica Sidee; lo demás está hecho leyendo, y ningún programa ajeno la ha probado.
