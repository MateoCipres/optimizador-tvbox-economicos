# optiTECH TV Box

**by Troya Tech** · repositorio `optimizador-tvbox-economicos`

![optiTECH TV Box: pantalla de diagnóstico y plan](docs/app/2_diagnostico.png)

Herramienta para Windows que **revisa y acelera TV Box / TV Stick Android baratos** (los "genéricos" chinos), sin romper los juegos que traen, y que **avisa si el equipo trae malware de fábrica**.

Está pensada para técnicos y para usuarios que **nunca usaron ADB**: se hace doble clic en **`optiTECH TV Box.bat`**, se escribe la IP del box y el programa pregunta antes de cada cambio. Hay una **app con ventanas** y una **versión de consola** (`INICIAR.bat`) que hacen lo mismo.

> ⚠️ Leé el [AVISO](AVISO.md) antes de usarlo. No se distribuyen juegos ni ROMs.

---

## ¿Qué es ADB y para qué sirve acá?

**ADB** (Android Debug Bridge) es la herramienta **oficial de Google** para manejar un Android desde la computadora. Con ella la PC puede, por la red Wi-Fi:

- leer información real del equipo (chip, versión de Android, memoria, apps instaladas);
- cambiar ajustes, instalar o quitar apps de usuario y reiniciar.

No hace falta saber usarla: este programa da las órdenes por vos y te muestra todo en castellano.

## ¿Qué hace?

1. **Diagnóstico, solo lectura** (no cambia nada):
   - lo que dice la caja contra lo real: versión de Android, RAM, chip y almacenamiento;
   - si tiene root y Google Play, y el nivel de Widevine (calidad en Netflix);
   - qué juegos y emuladores tiene, para protegerlos;
   - **qué apps instaló el cliente** (Play Store, Downloader, APK/adb o después de la primera configuración del box): se listan como **"Apps del cliente (no se tocan)"**;
   - **señales de malware**: apps que se hacen pasar por el sistema, instaladores silenciosos, apps con nombres engañosos, conexiones a servidores raros.
   - Genera un **informe técnico** y un **informe para el cliente** (HTML lindo, para imprimir o mandar por WhatsApp).
2. **Muestra un plan** y pregunta si querés seguir.
3. Si aceptás, paso a paso y preguntando cada vez:
   - animaciones más rápidas, y fecha, hora y zona horaria automáticas;
   - **quita apps basura de usuario conocidas**: solo las de `listas\bloat_conocido.txt` que no estén protegidas (`listas\proteger_duro.txt`) ni sean del cliente, y las que el técnico tilde en "Elegir apps" (guarda una copia de cada una antes);
   - instala **SmartTube** (YouTube para TV sin publicidad);
   - instala **FLauncher** (launcher liviano) con tu fondo de pantalla y una fila de favoritos, y oculta las apps que molestan;
   - en boxes con perfil probado: quita el video o la animación de arranque (reversible).
4. **Reinicia y verifica** que todo siga funcionando.
5. Deja todo en `salida\<modelo>_<fecha>\`:
   - `informe\`: informe técnico (`tecnico.txt`), informe para el cliente (`informe_cliente.html`) y `datos.json`;
   - `backup\`: lista original de apps, ajustes originales y los APK quitados;
   - `restaurar.bat`: **deshace los cambios en ese box**;
   - `estado.json`: cómo terminó cada paso (OK, FALLÓ, SALTEADO o sin terminar), con el error real;
   - `log.txt`: todo lo que pasó en pantalla.

## ¿Qué NO hace? (nunca)

- ❌ **Tocar por su cuenta las apps que instaló el cliente**: ni desinstalar, ni deshabilitar, ni ocultar. Solo se quitan si el técnico las tilda y confirma. Ver [qué apps se pueden quitar](#qué-apps-se-pueden-quitar-del-cliente-protegidas-y-útiles).
- ❌ Formatear, hacer factory reset ni flashear.
- ❌ Tocar la **tarjeta de memoria** (ROMs, partidas) ni `/system`.
- ❌ Desinstalar o deshabilitar **apps de sistema**.
- ❌ Tocar **juegos, emuladores, el launcher original** ni paquetes desconocidos.
- ❌ Pedir, ver, guardar ni escribir contraseñas, ni iniciar sesión por el cliente (el inicio de sesión de Google asistido solo abre la pantalla: escribe el cliente).
- ❌ Usar root ni cambios avanzados en boxes que no tienen un perfil probado ("modo seguro").

## Requisitos

- Una PC con **Windows 10 u 11**. No hace falta instalar nada ni ser administrador.
- El box y la PC conectados al **mismo router** (Wi-Fi o cable).
- Internet **una sola vez**, para `descargas.bat`. Después funciona sin conexión, incluso desde un pendrive.
- En el box: **depuración USB / ADB activada** (ver abajo).

## Paso a paso

### 1. Bajar el programa

Botón verde **Code → Download ZIP** en GitHub. Descomprimilo, por ejemplo en el Escritorio o en un pendrive.

### 2. Bajar las herramientas (una sola vez, con internet)

Doble clic en **`descargas.bat`**. Baja adb (Google), FLauncher (GitLab oficial), SmartTube (GitHub oficial) y scrcpy (GitHub oficial) y verifica que cada archivo sea el original (SHA256):

```
Android SDK Platform-Tools r37.0.3 (adb) para Windows
  Fuente: Google - developer.android.com/tools/releases/platform-tools
  Descargado y verificado (SHA256 OK).
FLauncher 0.18.0 (launcher alternativo, código abierto, GPL-3.0)
  Descargado y verificado (SHA256 OK).
SmartTube 32.97 estable armeabi-v7a (YouTube para TV sin publicidad)
  Descargado y verificado (SHA256 OK).
scrcpy 5.1 para Windows (ver y manejar el box desde la PC, código abierto, Apache 2.0)
  Descargado y verificado (SHA256 OK).
Listo: herramientas descargadas y verificadas.
```

### 3. Activar la depuración en el box

1. **Ajustes → Preferencias del dispositivo → Información** (o "Acerca de").
2. Bajá hasta **"Compilación"** o "Número de compilación" y apretá **OK 7 veces** con el control, hasta que diga "Ya sos desarrollador".
3. Volvé a Ajustes → **Opciones de desarrollador** → activá **Depuración USB** y, si aparece, **Depuración por red / ADB por red**.
4. Anotá la **IP** del box: Ajustes → Red → (tu Wi-Fi) o Información → Estado. Por ejemplo `192.168.1.50`.

> En muchos boxes genéricos la depuración ya viene activada.

### 4. Ejecutar: la app (recomendado)

Doble clic en **`optiTECH TV Box.bat`**. Se abre la app (PowerShell + WPF, viene con Windows 10 y 11: no se instala nada y corre desde el pendrive). Tiene cinco pantallas:

| | |
|---|---|
| ![Conectar](docs/app/1_conectar.png) | ![Diagnóstico y plan](docs/app/2_diagnostico.png) |
| **1. Conectar:** IP o búsqueda en la red. Si no conecta, explica qué activar en el box. | **2. Diagnóstico y plan:** lo que dice la caja contra lo real, amenazas de fábrica, ficha técnica y los módulos para elegir. |
| ![Optimizando](docs/app/3_optimizando.png) | ![Resultado](docs/app/4_resultado.png) |
| **3. Optimizando:** estado de cada módulo y registro en vivo. Antes de cada cambio pide confirmación. | **4. Resultado:** temperatura, CPU, RAM y apps basura **medidas** antes y después, REINTENTAR lo que falló, informe, restaurar y desactivar depuración. |
| ![Herramientas](docs/app/5_herramientas.png) | |
| **5. Herramientas:** ver y manejar la pantalla, control remoto, captura, estado, instalar APKs, sesión de Google asistida, reintentar y desactivar depuración. | |

*(Capturas hechas con un box de demostración simulado, sin datos de clientes.)*

La app usa el mismo motor que la consola (`optimizar.ps1`, `herramientas.ps1` y `lib\`), con las mismas reglas: nada de contraseñas, nunca la tarjeta SD ni `/system` y confirmación antes de cada cambio. La ventana no se congela: el trabajo corre en segundo plano. Si la app no abre, usá `INICIAR.bat` y mirá `salida\optitech_error.txt`.

La marca (logo y fuentes Cinzel y Montserrat) se carga desde `marca\`. Las fuentes vienen en el repo con su licencia ([OFL](marca/fuentes/OFL.txt)); el logo no está en el repo: sin él la app muestra solo el nombre, con Segoe UI de respaldo.

### 4b. Ejecutar en consola

Doble clic en **`INICIAR.bat`**. Se abre un menú:

```
  ANTES DE EMPEZAR:
   - La PC y el TV Box conectados al MISMO WiFi / router.
   - Depuracion (ADB) activada en el box.
   - La IP del box anotada.
  (Detalles de cada cosa en la opcion 4: guia para tecnicos.)

  1. Diagnosticar y optimizar un TV Box (paso a paso, pregunta todo)
  2. Solo diagnostico (no cambia nada)
  3. Herramientas (ver pantalla, control remoto, capturas, estado, instalar APKs...)
  4. Abrir la guia para tecnicos
  5. Modo manual (abrir la guia para hacerlo a mano, sin script)
  6. Reintentar lo que fallo en un box (lista las corridas con pasos fallidos)
```

Elegí **1** y escribí la IP (si no la sabés, apretá Enter y el programa busca los boxes en la red). La primera vez **mirá la TV**: va a aparecer el cartel **"¿Permitir depuración USB?"**. Marcá "Permitir siempre" y aceptá con el control.

Ejemplo de lo que vas a ver:

```
======================================================================
  Paso 1: diagnóstico (solo lectura, no cambia nada)
======================================================================
===== DIAGNÓSTICO: Game-Box =====
Chip      : Amlogic S905X/S905W/S905L (familia GXL) (4 núcleos Cortex-A53)
Android   : dice 12.1 | real 7.1.2 (SDK 25)
RAM       : dice 2,0 GB | real ~1,0 GB | libre 848 MB
Build     : userdebug/test-keys | root: True | GMS: sí | Play Store: sí
Widevine  : Widevine sin liboemcrypto: L3 (solo software)
Juegos    : 12 apps, 26 carpetas
Señales de malware: 9 (graves: 8)
  - [ALTA] com.master.accessibility: Servicio de accesibilidad con permisos: INSTALL_PACKAGES, ...
NIVEL RECOMENDADO: 3
======================================================================
  Paso 2: tipo de box
======================================================================
  [OK] Box reconocido: Game TV Stick Q9 Max (GameBox) - Amlogic S905W p212
======================================================================
  Paso 3: plan propuesto
======================================================================
       1. Ajustes: animaciones a 0.5x, hora automática, zona America/Argentina/Buenos_Aires.
       2. No hay apps basura de usuario conocidas para quitar.
       3. Instalar SmartTube (YouTube sin publicidad): opcional
       4. Instalar FLauncher (launcher alternativo con fondo propio): opcional
       5. Quitar el video/animación de arranque con /data/local.prop (reversible).
  ¿Empezamos con el plan? Te voy a preguntar antes de cada paso (S/N):
```

### Opciones (por línea de comandos)

```
optimizar.bat 192.168.1.50 --diagnostico                 solo revisa e informa, no cambia nada
optimizar.bat 192.168.1.50 --perfil perfiles\q9max-s905w.json
optimizar.bat 192.168.1.50 --modo-seguro                 ignora los perfiles: solo lo básico
optimizar.bat 192.168.1.50 --caja-android "Android 12" --caja-ram "4 GB" --caja-almacenamiento "64 GB"
```

Sin `--perfil`, el programa busca solo un perfil que coincida con el box. Si no encuentra ninguno usa el **modo seguro** (diagnóstico, ajustes, apps basura de usuario conocidas, SmartTube y FLauncher opcional; el root solo se usa, si el box lo tiene, para apagar la animación de FLauncher) y genera `para_crear_perfil.zip` para que se pueda crear el perfil (ver [CONTRIBUIR.md](CONTRIBUIR.md)).

### Niveles del diagnóstico

| Nivel | Qué significa |
|---|---|
| 1 | Box limpio o con basura de usuario: se puede optimizar tranquilo. |
| 2 | Malware dentro del sistema, pero hay root: se puede mitigar con cuidado. |
| 3 | Malware de sistema que maneja el control o corre como sistema, o sin root: **solo mitigar y avisar al cliente** (cuenta de Google secundaria, bloquear IPs en el router). |

## Qué apps se pueden quitar: del cliente, protegidas y útiles

Reglas en `lib/proteccion.ps1` (el orden exacto está al principio de ese archivo):

- El kit solo **propone** (tilda) quitar las apps de usuario de `listas/bloat_conocido.txt` que no estén protegidas ni sean del cliente. Todo lo demás aparece **sin tildar** en "Elegir apps": si nadie lo tilda, queda intacto. Las del cliente piden una confirmación extra.
- **App del cliente** = app de usuario instalada por Play Store (`com.android.vending`), Downloader (`com.esaba.downloader`) o el instalador de paquetes (APK), o instalada (también por adb) **después de la primera configuración del box** (`pm list packages -i` y `firstInstallTime`; la primera configuración es la instalación más vieja de las apps de sistema, + 1 hora). Si la instaló un servicio del box, no cuenta como del cliente (punto siguiente).
- **Preinstaladas por el fabricante** = apps que instaló un servicio del box y no el cliente: el instalador está en `listas/instaladores_sospechosos.txt` o `listas/malware_conocido.txt`, o es una app de sistema que no es Play Store, Downloader, el instalador de paquetes ni adb, o es una app que vino por esa misma vía. Aparecen en "Elegir apps" **sin tildar**, con un aviso de quién las instaló. `listas/apps_conocidas.txt` agrega nombre, descripción y veredicto de las ya analizadas (solo informa).
- **Cine/IPTV precargada** (UniTV, UniTVnet, YouCine; categoría `IPTV/cine precargada` en `listas/bloat_conocido.txt`): grupo propio en "Elegir apps", **sin tildar**, con la nota "Preguntá al cliente si la usa o la paga". Si la instaló el cliente, cuenta como del cliente.
- **Proxy** (categoría `proxy`): si aparece una app que usa el internet del cliente, el informe del cliente lo explica en una sección propia, con lo que se hizo y lo que falta.
- **YouTube de TV** (`com.google.android.youtube.tv`): está entre las apps útiles; si SmartTube está instalado, avisa que ya lo reemplaza.
- Se muestran como **"Apps del cliente (no se tocan)"** en el diagnóstico, en el plan, en la app (fila CLIENTE de la ficha) y en los informes técnico y del cliente. Tampoco se ocultan en FLauncher.
- **Nivel 1, `listas/proteger_duro.txt`: nunca se puede elegir.** Launchers, FLauncher, teclados, root, Play Store, servicios de Google y el malware que no se puede quitar sin riesgo. También, sin estar en la lista: launcher original, juegos y emuladores, lo que marque el perfil y las apps de sistema (nunca se desinstalan). Si el archivo falta, el kit se frena.
- **Nivel 2, `listas/recomendadas.txt`: apps útiles.** Kodi, AirScreen, Netflix, YouTube, SmartTube, Downloader, VLC, MX Player, Vertex, Disney+, Prime Video, Flow, Pluto TV y Twitch. Aparecen en "Elegir apps" **sin tildar**; se pueden quitar con confirmación ("Es una app útil, ¿seguro?") y copia del APK. Si vienen como app de sistema, quedan protegidas.
- Tener **mod, player, stream o iptv** en el nombre ya no protege por sí solo: esas apps aparecen sin tildar, en "Preinstaladas por el fabricante" o "Instaladas por el cliente".
- Apps modificadas o de origen no oficial (nombre con "mod", firma distinta a la de `listas/firmas_oficiales.txt`, instaladas por APK): no se proponen quitar; el informe técnico las marca como **"origen no oficial"**, solo como dato.

## Menú Herramientas (`INICIAR.bat` → 3)

| Opción | Para qué sirve |
|---|---|
| 1. Ver y manejar el box en la PC | Ventana con la pantalla de la TV ([scrcpy](https://github.com/Genymobile/scrcpy)), con mouse y teclado. Útil para menús largos y para que **el cliente** escriba su contraseña. |
| 2. Ver y manejar + grabar | Igual, y graba un `.mp4` en `grabaciones\` (se guarda al cerrar la ventana). |
| 3. Con la pantalla de la TV apagada | Manejás el box desde la PC con la TV en negro. |
| 4. Buscar TV Box en la red | Encuentra los boxes con depuración activada y te deja elegir uno. |
| 5. Control remoto virtual | Flechas, OK, Atrás, Home, Menú, volumen, captura y reiniciar (también con el teclado). |
| 6. Escribir texto en el box | Manda texto al campo seleccionado (sin tildes ni ñ: para eso, opción 1 y `Ctrl+V`). |
| 7. Captura de pantalla | `.png` en `capturas\`. Netflix y algunos logins salen en negro (están protegidos). |
| 8. Estado del box | RAM, almacenamiento, **temperatura** y señal Wi-Fi. |
| 9. Instalar los APK de `apks_para_instalar\` | Instala o actualiza todos juntos. **Sin probar todavía.** |
| 10. Desactivar la depuración | Para el final del service (ver abajo). **Sin probar todavía.** |
| 11. Inicio de sesión de Google asistido | Abre en el box la pantalla de agregar cuenta y la ventana de scrcpy en la PC: **el cliente** escribe su correo y contraseña con el teclado de la PC. Al cerrar la ventana verifica si quedó una cuenta de Google (solo cuántas hay, nunca el correo). También se ofrece, opcional, al final de la optimización. |

**Atajo:** `VER_PANTALLA_DEL_BOX.bat` abre directo la opción 1 (pide la IP).

**Inicio de sesión de Google asistido (opción 11, y opcional al final de la optimización).** El programa **nunca** pide, recibe, guarda ni escribe
contraseñas (no usa `adb input text` para esto): abre la pantalla de agregar cuenta (`android.settings.ADD_ACCOUNT_SETTINGS` o, si ese box no la
tiene, Cuentas o Ajustes) y scrcpy sin grabar y sin copiar el portapapeles del box a la PC. Lo que el cliente tipea va directo de la ventana al box.
Al cerrar la ventana cuenta las cuentas de Google con `dumpsys account` **dentro del box**, así que el correo nunca llega a la PC ni al log.
Recomendado: cuenta de Google **secundaria** (estos boxes pueden traer malware de fábrica). Si el box no tiene servicios de Google, avisa y no hace nada.

**Atajos de scrcpy:** clic = tocar/OK · **clic derecho = Atrás** · **clic con la ruedita = Home** · **`Ctrl+V` pega** lo copiado en la PC (sirve con tildes y ñ) · **arrastrar un `.apk`** a la ventana lo instala · `Alt+O` apaga la pantalla de la TV · para **grabar**, opción 2.

**Teclado de la PC en boxes con GameBox** (lo único confirmado): en el menú de GameBox funcionan `J` = entrar, `K` o `Esc` = volver y las flechas (`Enter`, `Espacio` y `Retroceso` no). **Dentro de los juegos de arcade el teclado no funciona**: hace falta mando o control. Las demás consolas no se probaron con teclado.

## Temperatura: FLauncher y el alargue HDMI

La **animación de resaltado** de FLauncher (el borde brillante animado) redibuja la pantalla sin parar. Medido en un stick Amlogic S905W con el menú quieto:

| FLauncher | CPU total | Temperatura |
|---|---|---|
| Con la animación (por defecto) | 78 % (el kernel apagó 2 de 4 núcleos por calor) | 87 °C promedio, 89 °C máx. |
| Sin la animación | 5 % | 65 °C promedio, 69 °C máx. |

- Con root, `optimizar.ps1` la desactiva solo (`flutter.app_highlight_animation_enabled=false`), la vuelve a leer con FLauncher abierto y después de reiniciar, y si no quedó en `false` marca FALLÓ para reintentar. Sin root, avisa al técnico para que la apague a mano: engranaje de FLauncher → *App highlight animation*.
- **Más de 85 °C en reposo**: el programa avisa en rojo, no recomienda FLauncher y lo pone en el informe del cliente ("El equipo calienta demasiado: mejorar ventilación").
- **Medí antes y después**: 2 minutos quieto en el menú y Herramientas → 8 (Estado). Para el CPU: `herramientas\platform-tools\adb.exe -s IP:5555 shell top -n 1 -m 5`.
- Recomendá un **alargue HDMI** para que el stick no quede pegado a la TV (la parte de atrás de la TV también calienta).

## Al terminar: desactivar la depuración

Con la depuración por red activada, cualquier PC autorizada de la misma red (y en algunos boxes **cualquier PC, sin pedir permiso**) puede ver la pantalla, instalar apps y controlar el box. Al cliente no le sirve: es una puerta abierta. Al final de la optimización el programa pregunta si la desactiva (por defecto Sí); también está en Herramientas → 10, o a mano en Opciones de desarrollador. Para volver a usar `restaurar.bat` hay que activarla de nuevo. Algunos firmwares la reactivan al reiniciar.

> **Sin probar todavía:** la desactivación automática y la instalación de APKs en lote. Después de desactivarla, confirmá en el box que quedó apagada.

## Reintentar solo lo que falló

Durante la optimización, cada paso queda anotado en `salida\<modelo>_<fecha>\estado.json` (se actualiza después de cada uno):
**OK**, **FALLÓ** (con el error real), **SALTEADO** (respondiste N o no aplica en ese box) o **sin terminar** (la corrida se cortó).
Los pasos que necesitan root y no se pudieron hacer porque nadie aceptó el cartel de Superuser quedan como **FALLÓ**.

- Al conectar con un box (opción 1), si la última corrida de **ese mismo box** quedó con pasos fallidos o sin terminar, pregunta:
  `1) Reintentar solo lo que falló  2) Empezar de cero  3) Cancelar`.
- **`INICIAR.bat` → 6** lista todas las corridas con pasos fallidos (la más nueva de cada box) y deja elegir una.

El reintento no repite el diagnóstico ni el plan: se conecta, comprueba que sea el mismo box, confirma root si hace falta y corre solo esos pasos,
con las mismas preguntas S/N. Usa la misma carpeta de `salida`: actualiza `estado.json`, el informe del cliente y agrega lo nuevo a `restaurar.bat`.

"Mismo box" = mismo modelo y mismo número de serie. Muchos boxes baratos (por ejemplo el Game-Box) traen el serial vacío: en ese caso se usa
la MAC de la placa de red. `estado.json` guarda la IP, el serial y la MAC del box: queda solo en `salida\`, que no se sube ni se comparte.

## Modo manual (sin script)

[**GUIA_MANUAL.md**](GUIA_MANUAL.md) explica cómo hacer todo a mano con `adb`, paso a paso, con los mismos comandos que usa `optimizar.ps1`: diagnóstico, backup, ajustes, quitar apps basura, SmartTube, FLauncher (sin recalentar), video de arranque y desactivar la depuración. Sirve si el script falla, si el box es distinto o para entender qué hace cada paso. También se abre desde `INICIAR.bat` → 5.

**Un solo adb:** todo el kit (`optimizar.ps1`, `herramientas.ps1` y `VER_PANTALLA_DEL_BOX.bat`) usa `herramientas\platform-tools\adb.exe`, y scrcpy recibe ese mismo adb (variable `ADB`). scrcpy trae su propio adb de otra versión; si se mezclan, se cortan entre ellos ("adb server version doesn't match").

## Cómo deshacer

En `salida\<modelo>_<fecha>\` está **`restaurar.bat`**, generado para ese box. Deshace los ajustes y pregunta si querés:

- volver al launcher original;
- desinstalar FLauncher y SmartTube;
- volver a activar el video de arranque.

Las apps quitadas tienen su APK en `backup\apks\`, con la línea para reinstalarlas comentada en el `.bat`.

## Personalizar (fondo y marca)

Ver [`marca/LEEME.txt`](marca/LEEME.txt): poné `marca\fondo.png` y, si querés, `marca\marca.json` con el texto del pie del informe. El informe del cliente sale siempre con la marca Troya / optiTECH (logo y fuentes van adentro del HTML: se ve igual sin internet) y tiene versión para imprimir.

## Lo que aprendimos (útil aunque no uses el script)

- **`pm disable-user` no siempre persiste.** Hay firmwares donde el malware de sistema (UID 1000) re-habilita todo al reiniciar. Por eso el script no deshabilita: solo quita apps de *usuario* (con backup) y oculta las de sistema en el launcher.
- **La caja miente.** Android "12" puede ser 7.1, y 2 GB de RAM pueden ser 1 GB. El diagnóstico lo mide de verdad (`ro.build.version.sdk`, el tamaño de los bloques de `/proc/iomem`).
- **Malware en `/system`** con nombres engañosos (por ejemplo `NetflixMouseL`) que se hace pasar por el driver del mouse del control. Sacarlo puede dejar el control sin puntero: el script lo informa y no lo toca.
- **Netflix en boxes no certificados** funciona como máximo en SD (Widevine L3), y a veces solo con la versión de tablet.
- **FLauncher puede recalentar boxes de gama baja** por su animación de resaltado (87 °C → 65 °C al desactivarla).
- **Juegos**: los emuladores crean sus configuraciones por defecto en la memoria interna la primera vez que se abren. Es normal, no son cambios del script.

## Preguntas frecuentes

**¿Me puede borrar los juegos?** No. El script no escribe en la tarjeta de memoria y tiene una lista de palabras (`listas/juegos_keywords.txt`) para no tocar ningún juego, emulador ni frontend. Igual, si tenés partidas importantes, copialas antes.

**No conecta con el box.** El programa muestra en pantalla los pasos para activar la depuración y encontrar la IP, y pregunta "¿Ya lo hiciste? (S/N)": con S vuelve a intentar (otra IP, Enter = la misma, B = buscar en la red).

**Dice "No encuentro ningún equipo en esa IP".** La PC y el box tienen que estar en el mismo router. Revisá la IP en el box: puede cambiar al reiniciarlo.

**Dice "El box responde (ping), pero el puerto 5555 ... está CERRADO".** Caso real: box MX10 que dice "Android 14.1" con parche de 2018 y solo trae "Depuración por USB" (sin depuración por red). El programa muestra 3 soluciones, en este orden: 1) reiniciar el box; 2) abrir el puerto con una app de terminal y root (`su`, y después `setprop service.adb.tcp.port 5555; stop adbd; start adbd`); 3) cable USB A-A al puerto OTG y `adb tcpip 5555`. **Si la PC ve un box por USB, ofrece hacer `adb tcpip 5555` automáticamente** y se conecta por red. Detalle en [GUIA_TECNICOS.html](GUIA_TECNICOS.html#puerto5555) y [GUIA_MANUAL.md](GUIA_MANUAL.md). En Android 11 o más nuevo (de verdad) también puede usarse "Depuración inalámbrica" con código de vinculación: el programa te guía.

**No aparece el cartel "Permitir depuración".** En Opciones de desarrollador tocá "Revocar autorizaciones de depuración USB", desactivá y activá "Depuración USB", y ejecutá de nuevo. Si sigue igual, reiniciá el box.

**¿Por qué no saca el malware?** Porque cuando está dentro del sistema, sacarlo sin flashear puede romper el control, el launcher o los juegos. El informe explica qué hacer: cuenta de Google secundaria y bloquear sus servidores en el router.

**¿Funciona sin internet?** Sí, después de ejecutar `descargas.bat` una vez. Podés copiar la carpeta a un pendrive y usarla en cualquier PC.

**¿Necesito root?** No. Con root (y un perfil probado) se pueden hacer algunas cosas más, como quitar la animación de arranque o poner el fondo automáticamente.

**Mi box no está en la lista.** Usá `--diagnostico` y mandá el informe: ver [CONTRIBUIR.md](CONTRIBUIR.md). Los boxes probados están en [DISPOSITIVOS.md](DISPOSITIVOS.md).

## Contribuir

Los informes de boxes nuevos son lo más útil. Ver [CONTRIBUIR.md](CONTRIBUIR.md).

## Licencia

[MIT](LICENSE). FLauncher (GPL-3.0), SmartTube, scrcpy (Apache 2.0) y las platform-tools de Google son de sus autores y se descargan de sus fuentes oficiales; no están incluidos en este repositorio.

---

## English (short)

**optiTECH TV Box, by Troya Tech: cheap Android TV Box optimizer** for Windows (PowerShell 5.1, no install, no admin rights). Double-click `optiTECH TV Box.bat` for the desktop app (WPF, five screens: connect, diagnostic and plan, progress, measured before/after result, tools) or `INICIAR.bat` for the console version; both use the same engine.

- **Diagnostic first, read-only.** It compares what the box claims (Android version, RAM) with what it really has, detects games and emulators so they are protected, and flags factory malware: system-UID apps from unknown vendors, silent installers, deceptive `/system` folder names, suspicious connections. It writes a technical report and a client-friendly HTML report.
- **Then it shows a plan and asks** before every step:
  - faster animations and automatic time;
  - removal of known junk *user* apps, with an APK backup;
  - SmartTube;
  - FLauncher with a custom wallpaper and favorites;
  - on boxes with a tested profile, removal of the boot animation via `/data/local.prop`.
- **Never does:** factory reset, flashing, uninstalling or disabling system apps, writing to the SD card or `/system`, or touching games, emulators, the stock launcher or unknown packages.
- **Top-priority rule: apps the customer installed are never touched on the kit's own initiative**. The kit only pre-selects known bloat (`listas/bloat_conocido.txt`) that the customer did not install. Useful apps (`listas/recomendadas.txt`) and customer apps are listed unticked and need an extra confirmation; `listas/proteger_duro.txt`, games, launcher and system apps can never be selected for removal. Customer apps come from Play Store, Downloader, APK/adb, or installed after the box's first setup. They are listed as "Apps del cliente (no se tocan)" in the diagnostic, the app and the reports.
- **Box answers ping but port 5555 is closed** (e.g. an "Android 14.1" MX10 with only "USB debugging"): it detects it and shows 3 fixes in order (reboot; open the port from a root terminal app; USB A-A cable to the OTG port + `adb tcpip 5555`), and offers to run `adb tcpip 5555` itself when a box is connected over USB.
- **Device profiles** live in `perfiles/`. Unknown boxes run in *safe mode* and produce a zip to share so a profile can be created.
- **Downloads** (`descargas.bat`) fetch adb, FLauncher, SmartTube and scrcpy from their official sources and verify SHA256. No third-party binaries are in the repo.
- **Manual mode:** [GUIA_MANUAL.md](GUIA_MANUAL.md) (Spanish) does everything by hand with `adb`, using the same commands as the script.
- **Tools menu** (`INICIAR.bat` → 3): screen mirroring/control/recording with scrcpy, network scan, virtual remote, text input, screenshots, box status (RAM, storage, temperature, Wi-Fi). Batch APK install and *disable ADB when done* are included but **not tested yet**.
- **Heat:** FLauncher's *app highlight animation* kept a S905W stick at 87 °C; disabling it dropped it to 65 °C. The script disables it (root) or tells the technician to. An HDMI extender helps too.
- Each run writes `salida\<model>_<date>\` with the report, a backup, a box-specific `restaurar.bat` (undo) and `estado.json` (result of every step).
- **Retry only what failed**: when the same box (model + serial, or MAC if the serial is blank) has a run with failed or unfinished steps, it offers to retry just those steps, skipping diagnosis and plan (`INICIAR.bat` → 6 lists them).

Usage: run `descargas.bat` once (online), enable ADB on the box, then double-click `INICIAR.bat` (menu), or run `optimizar.bat <ip> [--diagnostico] [--perfil file] [--modo-seguro]` or `optimizar.bat --reintentar`. Use at your own risk (see [AVISO.md](AVISO.md)). MIT license.
