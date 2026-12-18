# Guía manual para optimizar TV Box Android

*optiTECH TV Box · by Troya Tech*

**Modo manual (sin script): todo a mano con ADB.**

Esta guía hace a mano lo mismo que optiTECH TV Box (la app, o INICIAR.bat opción 1), con los
mismos comandos que usa optimizar.ps1.
Usala si el kit falla, si el box es distinto o si querés entender
cada paso. Andá en orden y no te saltees el BACKUP.

Si el kit solo falló en algunos pasos, primero probá INICIAR.bat,
opción 6 ("Reintentar lo que falló en un box"): repite solo esos
pasos, sin volver a empezar.

## REGLAS DE ORO (leelas siempre antes de empezar)

1. NUNCA formatees ni toques la tarjeta micro SD (ahí están los juegos).
2. NUNCA hagas "factory reset" ni flashees sin backup y sin estar seguro.
3. NUNCA desinstales ni deshabilites apps de SISTEMA. Solo se
   desinstalan apps de USUARIO; las de sistema se OCULTAN en el launcher.
4. NUNCA toques: el launcher original, GameBox, ni nada que diga
   game, emu, retro, arcade, vrt, moba, ps1, psp, n64, gba, mame.
5. Si no sabés qué es una app, NO la toques.
6. Antes de sacar una app: backup del APK.
7. Probá de a poco: un cambio, reinicio, verificar. Otro cambio.
8. Al terminar: desactivar la depuración (paso 13).

## PASO 0. QUÉ NECESITÁS

- Una PC con Windows.
- La carpeta "herramientas\platform-tools" del kit (se baja con descargas.bat).
  Ahí está el programa adb.
- El TV box y la PC conectados al MISMO router (WiFi o cable).
- El control remoto del box (o un teclado/mouse USB).

## PASO 1. PREPARAR EL TV BOX (con el control)

1. Ajustes > Acerca de > tocar 7 veces "Número de compilación".
   Aparece "Ahora sos desarrollador".
2. Ajustes > Opciones de desarrollador > activar:
   - "Depuración USB"
   - "Depuración por red" / "ADB por red" (si existe)
3. Anotar la IP del box:
   Ajustes > Acerca de > Estado > Dirección IP
   (o Ajustes > Red > tocar el WiFi conectado).
   Tiene que empezar igual que la de la PC (los 3 primeros números,
   ej: 192.168.1.xxx).
   OJO: si ves "IP estática" con un número cargado, ese NO es la
   IP real. Dejá la red en DHCP.

## PASO 2. CONECTAR LA PC AL BOX

1. Abrí la carpeta herramientas\platform-tools.
2. Clic en la barra de dirección de la carpeta, escribí  cmd  y Enter.
   Se abre una ventana negra (Símbolo del sistema) en esa carpeta.
   (Usá cmd, no PowerShell.)
3. Escribí (cambiando la IP por la del box):

```
adb connect 192.168.1.50:5555
```

4. En la TELE aparece "¿Permitir depuración?".
   Marcá "Permitir siempre desde esta computadora" y aceptá.
5. Verificá:

```
adb devices
```

   Tiene que decir la IP y "device". Si dice "unauthorized",
   aceptá el cartel en la tele. Si dice "offline", escribí
   adb disconnect  y repetí el paso 3.

Para VER y MANEJAR el box desde la PC (scrcpy):
   Lo más fácil: doble clic en VER_PANTALLA_DEL_BOX.bat del kit,
   o INICIAR.bat > 3 Herramientas > 1.
   A mano, en la misma ventana cmd (scrcpy está en herramientas\scrcpy-win64-v5.1
   y tiene que usar el MISMO adb, si no se cortan entre ellos):

```
set ADB=%CD%\adb.exe
..\scrcpy-win64-v5.1\scrcpy.exe -s 192.168.1.50:5555 --no-audio
```

   Clic derecho = Atrás | Clic con la ruedita = Home
   Ctrl+V = pegar texto copiado en la PC (sirve con tildes y ñ)
   Arrastrar un .apk a la ventana = instalarlo.
   (--no-audio: el audio solo se puede pasar desde Android 11.)

## PASO 3. DIAGNÓSTICO (solo mirar, no cambia nada)

Anotá los resultados en un papel o en un .txt del cliente.

```text
Modelo:                adb shell getprop ro.product.model
Android REAL:          adb shell getprop ro.build.version.release
                       (la caja puede decir 12 y ser 7.1)
Chip:                  adb shell getprop ro.board.platform
Tipo de firmware:      adb shell getprop ro.build.type
                       (userdebug = firmware de prueba)
RAM que DICE:          adb shell grep MemTotal /proc/meminfo
                       (1.000.000 kB = 1 GB aprox. OJO: algunos
                       boxes lo FALSEAN y muestran el doble)
RAM REAL:              adb shell grep "System RAM" /proc/iomem
                       (el número de la derecha de la última línea,
                       en hexadecimal: 3fffffff = 1 GB, 7fffffff = 2 GB.
                       Si todo sale en 00000000, no se puede medir así)
Almacenamiento:        adb shell df -h /data
Tiene root:            adb shell ls /system/xbin/su /system/bin/su /sbin/su
                       (si alguna existe, tiene root)
Root funciona:         adb shell su -c id
                       (tiene que decir uid=0. MIRÁ LA TV: si el box
                       trae la app Superuser, la primera vez aparece
                       un cartel. Marcá "Recordar"/"Siempre" y
                       "Permitir". Si nadie lo acepta, lo niega y
                       su no hace nada. Si no aparece el cartel,
                       abrí la app Superuser y permití "shell")
Temperatura:           adb shell cat /sys/class/thermal/thermal_zone0/temp
                       (65000 = 65 °C. Más de 80000 en reposo = problema.
                       Si da error, el box no informa la temperatura)
Qué consume CPU:       adb shell top -n 1 -m 10
Apps de USUARIO:       adb shell pm list packages -3
Apps de SISTEMA:       adb shell pm list packages -s
Apps deshabilitadas:   adb shell pm list packages -d
Lista completa (guardar como respaldo):
                       adb shell pm list packages -f > paquetes_original.txt
```

Señales de malware (anotalas y avisá al cliente):
- Apps con nombres raros que se instalan solas.
- Apps de sistema con nombres engañosos (ej: com.master.accessibility
  escondida como "NetflixMouseL").
- Apps que vuelven a aparecer o a activarse después de reiniciar.

## PASO 4. BACKUP (OBLIGATORIO antes de tocar nada)

1. Guardá la lista de paquetes (paso 3, último comando).
2. Anotá los ajustes que vas a cambiar (para poder volver):

```
adb shell settings get global window_animation_scale
adb shell settings get global transition_animation_scale
adb shell settings get global animator_duration_scale
adb shell getprop persist.sys.timezone
```

   (si dice "null", el valor original es 1)
3. Anotá cuál es el launcher original (antes de instalar otro):

```
adb shell cmd package resolve-activity --brief -c android.intent.category.HOME -a android.intent.action.MAIN
```

   La última línea es algo como  com.droidlogic.mboxlauncher/.Launcher
4. Para cada app que vayas a sacar, guardá su APK:

```
adb shell pm path NOMBRE.DEL.PAQUETE
```

   Te devuelve algo como  package:/data/app/xxxx/base.apk
   Copiala a la PC (sin la palabra "package:"):

```
adb pull /data/app/xxxx/base.apk NOMBRE.apk
```

5. Si el box tiene juegos: guardá también los APK de los juegos y
   emuladores (mismo método). Las ROMs de la SD se copian sacando
   la tarjeta y pasándola a la PC con un lector (Windows la lee
   directo si es FAT32; si te pide FORMATEAR, poné CANCELAR).

## PASO 5. AJUSTES QUE SIEMPRE CONVIENEN

Animaciones más rápidas (para volver atrás: mismo comando con 1):

```
adb shell settings put global window_animation_scale 0.5
adb shell settings put global transition_animation_scale 0.5
adb shell settings put global animator_duration_scale 0.5
```

Hora automática:

```
adb shell settings put global auto_time 1
```

Zona horaria de Argentina:

```
adb shell settings put global auto_time_zone 0
adb shell service call alarm 3 s16 America/Argentina/Buenos_Aires
```

Verificá:

```
adb shell getprop persist.sys.timezone
```

Si no cambió y el box tiene root:

```
adb shell su -c "service call alarm 3 s16 America/Argentina/Buenos_Aires"
```

Si sigue sin cambiar: a mano en Ajustes > Fecha y hora > Zona horaria.

(Si la fecha está mal, Play Store y YouTube NO conectan.)

## PASO 6. SACAR APPS BASURA

A) Apps de USUARIO (aparecen con  pm list packages -3):
   Después del backup del APK (paso 4):

```
adb shell pm uninstall NOMBRE.DEL.PAQUETE
```

   Tiene que decir "Success".
   Ejemplos encontrados en estos boxes: tiendas chinas
   (com.master.tv.market), IPTV escondidas (com.android.mgstv),
   apps que se instalan solas (com.master.xmessage).
   Para volver atrás:  adb install NOMBRE.apk  (el del backup).

B) Apps de SISTEMA: NO se desinstalan NI se deshabilitan.
   El script tampoco lo hace: en muchos boxes "pm disable-user" no
   dura (el malware de sistema las vuelve a activar al reiniciar) y
   algunas las usa el launcher original o el control remoto.
   Lo que se hace es OCULTARLAS en FLauncher (paso 8.5): siguen
   instaladas, pero no se ven.

Después de cada tanda: adb reboot, y verificá que el box arranca,
que el launcher anda, que los juegos abren y que las apps quitadas
no volvieron:

```
adb shell pm list packages -3
```

## PASO 7. INSTALAR APPS ÚTILES

Bajá siempre de la fuente OFICIAL (descargas.bat las baja a herramientas\apks
y verifica el SHA256):
- SmartTube (YouTube sin publicidad):  github.com/yuliskov/SmartTube
  Para boxes viejos: versión armeabi-v7a.
- FLauncher (launcher liviano): gitlab.com/flauncher/flauncher
- Downloader: desde Play Store (com.esaba.downloader).
  (El script no lo instala.)

Instalar desde la PC (desde la carpeta platform-tools):

```
adb install ..\apks\smarttube.apk
adb install ..\apks\flauncher-0.18.0.apk
```

Para actualizar una app que ya está: adb install -r ARCHIVO.apk

## PASO 8. LAUNCHER NUEVO (OPCIONAL) Y FONDO

1. Instalá FLauncher (paso 7). Antes, anotá el launcher original
   (paso 4.3).
2. Ponelo como pantalla de inicio:

```
adb shell cmd package set-home-activity me.efesser.flauncher/.MainActivity
```

   Si no dice "Success": apretá Home en el control > elegí
   FLauncher > "Siempre".
3. MUY IMPORTANTE (si no, el box se recalienta a 85-90 °C):
   Ajustes de FLauncher (engranaje) > desactivar la "animación de
   resaltado" de la app seleccionada (App highlight animation).
   Después medí la temperatura (paso 3) con 2 minutos en reposo:
   tiene que quedar alrededor de 65-70 °C.
   (Probado en un S905W: 87 °C con la animación, 65 °C sin ella.)
   Recomendá un alargue HDMI para que el stick no quede pegado a la TV.
4. Fondo: imagen horizontal (1920x1080 o 1280x720), en la memoria
   INTERNA del box (nunca en la tarjeta):

```
adb push fondo.png /sdcard/Pictures/fondo.png
```

   y elegila en FLauncher > engranaje > Wallpaper > elegir imagen.
5. Agregá a Favoritos: GameBox (si tiene juegos), SmartTube,
   Netflix y Play Store. Ocultá las apps que no se usan (también
   las de sistema del paso 6.B).
6. NO desinstales el launcher original. Para volver a él:

```
adb shell cmd package set-home-activity LAUNCHER_ORIGINAL
```

   (el que anotaste en el paso 4.3), o Home > elegir el launcher
   original > "Siempre".

## PASO 9. SACAR EL VIDEO DE ARRANQUE (SOLO EXPERTOS)

Solo si el box tiene root (paso 3) y además estos dos comandos
devuelven 1:

```
adb shell getprop ro.debuggable
adb shell getprop service.bootvideo
```

Si no, NO lo hagas. (El script solo lo hace en boxes con perfil
probado, como el Q9 Max.)

Antes, confirmá que root funciona: `adb shell su -c id` tiene que
decir uid=0. Si no, mirá la TV y aceptá el cartel de Superuser
("Recordar"/"Siempre" + "Permitir"), como en el paso 3.

1. Fijate si ya existe el archivo (si muestra algo, copialo en un
   .txt antes de seguir):

```
adb shell su -c "cat /data/local.prop"
```

2. Crealo:

```
adb shell
su
echo "service.bootvideo=0" > /data/local.prop
echo "debug.sf.nobootanimation=1" >> /data/local.prop
chown root:root /data/local.prop
chmod 644 /data/local.prop
exit
exit
```

   Antes de reiniciar, confirmá que quedó bien (tienen que salir
   las dos líneas):

```
adb shell su -c "cat /data/local.prop"
adb reboot
```

3. Después del reinicio, verificá (tiene que dar 0):

```
adb shell getprop service.bootvideo
```

Resultado: pantalla negra sin música hasta que aparece el launcher.
Para volver atrás:

```
adb shell su -c "rm /data/local.prop"
adb reboot
```

NUNCA borres archivos de /system para esto.

## PASO 10. CUENTAS Y SEGURIDAD

- En la Play Store usá una cuenta de Google SECUNDARIA.
  Estos boxes pueden traer malware de fábrica.
- No usar el box para homebanking ni cuentas importantes.
- Si el router lo permite, bloquear los servidores del malware
  (ej: 8.138.18.183 y 123.207.77.74 en el Q9 Max, ver DISPOSITIVOS.md).
- Las contraseñas las escribe SIEMPRE el CLIENTE, nunca el técnico.
  Truco: con scrcpy abierto, el cliente escribe en la PC (o copia
  y pega con Ctrl+V).
- Con el kit: INICIAR.bat > 3 Herramientas > 11 "Inicio de sesión de
  Google asistido" abre la pantalla de agregar cuenta y scrcpy; el
  cliente escribe. Para ver si quedó la cuenta SIN mostrar el correo:
    adb shell "dumpsys account | grep -c 'type=com.google}'"
  (1 o más = hay cuenta de Google). NUNCA uses "adb input text" para
  escribir contraseñas.

## PASO 11. NETFLIX Y YOUTUBE: QUÉ ESPERAR

- Netflix: en boxes genéricos suele verse como máximo en calidad SD
  (Widevine L3). No tiene arreglo por software. Avisarle al cliente.
- YouTube oficial suele andar mal en boxes viejos: usar SmartTube.

## PASO 12. VERIFICACIÓN FINAL (antes de entregar)

- [ ] adb reboot: arranca bien y en el launcher correcto.
    (esperá a que  adb shell getprop sys.boot_completed  dé 1)
- [ ] Temperatura en reposo (paso 3) por debajo de ~70 °C.
- [ ] Abren: juegos (si tiene), SmartTube, Netflix, Play Store.
- [ ] Las apps basura no volvieron después del reinicio.
- [ ] Hora, fecha y zona horaria correctas.
- [ ] Anotaste en el informe: lo que se hizo y lo que NO se pudo
    arreglar (malware de sistema, Netflix en SD, etc.).

## PASO 13. CERRAR LA DEPURACIÓN (SIEMPRE AL TERMINAR)

Si queda activada, cualquiera en el mismo WiFi puede manejar el box
(en algunos boxes, sin pedir permiso).
En el box, con el control:
  Ajustes > Opciones de desarrollador > desactivar "Depuración USB"
  y "Depuración por red".
Desde la PC (es lo que hace el script; SIN PROBAR TODAVÍA en un box
real, así que después confirmá en el box que quedó apagada):

```
adb shell settings put global adb_enabled 0
adb disconnect
```

Algunos firmwares la vuelven a activar al reiniciar: revisalo.
Para volver a usar el kit o restaurar.bat hay que activarla de nuevo.

## SI ALGO SALE MAL

- "No conecta": misma red, IP correcta (paso 1), depuración
  activada, cartel aceptado en la tele. Probá: adb kill-server  y
  después  adb connect IP:5555  de nuevo.
- "Una app dejó de andar": reinstalá su APK del backup:
  adb install -r NOMBRE.apk
  (si alguien la había deshabilitado: adb shell pm enable PAQUETE)
- "Se calienta mucho": medí con top (paso 3) qué app consume.
  Si es el launcher (me.efesser.flauncher), revisá el paso 8.3 o
  volvé al original (paso 8.6).
- "No arranca después del paso 9": esperá 2 minutos y probá
  adb connect; si conecta, borrá /data/local.prop (paso 9).
- Ante la duda: NO toques. Anotá el modelo y el problema y
  consultá antes de seguir.
