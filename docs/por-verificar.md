# Por verificar en una tele de verdad

Todo está probado contra una tele de mentira que se comporta como cuentan los manuales, el código de Tizen y las grabaciones. Esto es lo que
solo se puede saber delante de una de verdad, por orden de lo que más cambiaría la app.

**Qué apuntar.** La app lo hace casi todo: en Ayuda → «Datos para quien te ayuda» está lo que ha ido pasando y cuándo, y se puede enviar. De
`http://TELE:8001/api/v2/`, solo `model`, `modelName`, `Language`, `FrameTVSupport`, `PowerState` y `developerMode`. Nada más: el resto lleva el nombre de
la wifi, direcciones e identificadores, y esto es público.

## El recorrido

1. El aviso de «Permitir»: ¿sale arriba a la derecha?, ¿está marcado «Permitir»?, ¿qué pone en español?
2. Tras «Permitir», ¿llega el móvil solo a «Configuración de la aplicación»? ¿Y si el menú ya estaba abierto?
3. ¿Se abre la ventana al escribir el móvil 1 2 3 4 5? Dentro de los ajustes de las apps no consta ninguna prueba en teles de 2025 o 2026.
4. ¿Rellena bien las cuatro casillas? ¿Salta sola la tele a la siguiente? Al escribir en una que ya tiene un número, ¿lo cambia o lo añade?
5. ¿Queda marcado «Aceptar» al final, y no «Cancelar»?
6. ¿Cambian `developerMode` y `developerIP` nada más aceptar? Todo apunta a que sí.
7. Con el botón apretado hasta las letras, ¿se reinicia? ¿Cuánto tarda en abrirse el puerto 26101?
8. Apagada con un toque corto, ¿contesta `standby`?

## Una de 2017 a 2021

Probada una de 2017 (`17_KANTM_UHD`, Tizen 3) en diciembre de 2026: **se instala con la firma de casa, arranca, va fluida y se actualiza**. Lo
que no se sabe con detalle todavía:

- a. Al pulsar la casa, ¿sale la fila de abajo, con «APPS» a la izquierda de lo iluminado?
- b. En una de 2018 a 2021 (en las de 2017 ya se sabe: [teles-samsung.md](teles-samsung.md#la-ventana-del-modo-desarrollador)): ¿adónde se baja desde la última casilla, a «Aceptar» o a «Cancelar»? ¿Se vacía una casilla al volver a ella?
- c. ¿Se guarda el número al reiniciarla? En una MU6670 de 2017, alguien contó que salía vacío.
- d. ¿Reproduce 4K, HDR y DTS?
- e. Todo lo mismo en una de 2018 a 2021.

## La firma

9. ¿Instala una tele de 2022 la app firmada en casa? ¿Y a partir del 1 de enero de 2027?
10. ¿Entra de verdad la cuenta de Samsung, con código por mensaje, y da los dos certificados? ¿Y una hecha con Google?
11. ¿Instala una tele de 2023 o posterior con ellos?
12. ¿Se actualiza sin quitar la anterior cuando los certificados se han renovado con la misma clave?

## Después

13. ¿Se abre sola la app al acabar? ¿Dónde queda en la lista, y con qué nombre?
14. ¿Contesta `GET /api/v2/applications/StrmPocket.StreamPocketTV` si está, y 404 si no?
15. ¿Qué pasa si se corta la wifi a medias?

Que la app se actualiza sola ya se ha visto en una Samsung. Falta en las demás: con el menú abierto, abajo a la izquierda, tiene que pasar a la versión
nueva al abrirla por segunda vez. Si sale un número detrás, dice por qué no ha podido.

## Con personas

Tres o cuatro personas de más de 70 años, con su móvil y una tele que no sea la suya. Decirles solo «pon esto en la tele» y no ayudar. Apuntar
dónde se paran más de 20 segundos.

## LG

Está hecho con lo que dicen los documentos y la herramienta de LG ([teles-lg.md](teles-lg.md)). **No ha tocado ninguna tele.** Por orden de lo que
más cambiaría:

16. ¿Instala, abre y actualiza? ¿Con qué palabras lo dice (`state`), y cuáles usa cuando no tiene sitio?
17. ¿Qué cifrado y qué firma pide al entrar? ¿Vale SHA-256 o solo SHA-1?
18. Con la clave guardada, ¿se puede instalar otro día sin encender Key Server? ¿Cambia la clave al apagarlo y encenderlo?
19. El saludo: ¿dice su nombre? ¿Y su modelo, sin pedir permiso? ¿Es la versión 7 en webOS 22?
20. Apagada con el mando, ¿sigue contestando en el 3001?
21. ¿Deja que el móvil haga de mando? ¿Puede abrir Developer Mode, encender los dos interruptores y escribir la cuenta?
22. ¿Se parecen los dibujos a la app Developer Mode de verdad? ¿Están los tres botones en ese orden, y el código abajo a la izquierda?
23. ¿Se encuentra Developer Mode en la tienda de la tele, en España? ¿Se puede entrar con una cuenta recién hecha, o hay que aceptar algo antes en la web?
24. ¿Salen las apps instaladas así al final de la fila de inicio?
25. ¿Se lee el identificador del plazo? ¿Deja LG alargarlo desde el móvil, y cuánto dice que queda? En los datos de ayuda sale como `lg term`.
26. ¿Le llega ese identificador a la app al abrirla? ¿Y lo alarga ella? En «Remain Session», en la tele, se ve si vuelve a 1000 horas al abrirla otro día.
27. ¿Cambia el identificador al alargarlo?
28. En una de 2018 a 2021: ¿dice su versión en el saludo, y le toca su paquete (`webOS (4.4.0)` en los datos de ayuda)? ¿Va fluida la app? ¿Reproduce 4K, HDR
    y DTS? ¿Entra en un servidor de Plex con conexión segura, o hay que actualizar antes la tele?
29. ¿Se actualiza sola, como las Samsung?

## VIDAA

Está hecho leyendo cómo lo hacen otros ([teles-vidaa.md](teles-vidaa.md)). **No ha tocado ninguna tele.** Por orden de lo que más cambiaría:

30. ¿Sale el número en la pantalla? ¿Se parece al dibujo? ¿Cuánto dura?
31. ¿Pone el icono? ¿Con su dibujo? ¿Sale al final de las aplicaciones? ¿Y sigue ahí tras apagarla y al actualizarse?
32. Abierta desde el icono, ¿llegan las flechas del mando, o mueve un puntero? ¿A qué tamaño se ve?
33. ¿Vuelve a entrar otro día sin otro número? ¿Y pasados treinta días?
34. ¿Cambia su identificador en la red? ¿Las hay que no cuentan nada de sí mismas?

El icono abre `https://streampocket.app/web/`: `dart run tool/bring_vidaa.dart https://streampocket.app/web/ --version 2`.
