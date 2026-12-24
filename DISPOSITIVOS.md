# Dispositivos probados

| Box (como se vende) | Chip / placa | Android que dice / real | RAM que dice / real | Perfil | Estado | Notas |
|---|---|---|---|---|---|---|
| Game TV Stick "Q9 Max" (GameBox, stick con juegos en micro SD) | Amlogic S905W (GXL), placa p212 | 12.1 / **7.1.2** | 2 GB / **1 GB** | [`perfiles/q9max-s905w.json`](perfiles/q9max-s905w.json) | ✅ Probado | Root abierto (userdebug). Malware de sistema `com.master.accessibility` (no se puede quitar sin riesgo). Juegos OK después de optimizar. Netflix L3 (máx. SD). FLauncher sin animación de resaltado: 87 °C → 65 °C. |
| MX10 (box genérico) | ? (sin diagnóstico todavía) | 14.1 / ? (parche de seguridad 2018: casi seguro mucho más viejo) | ? | - | ❌ No conecta por red | Responde al ping pero el **puerto 5555 está cerrado** y en Opciones de desarrollador solo trae "Depuración por USB". Soluciones, en orden: reiniciar; `setprop service.adb.tcp.port 5555; stop adbd; start adbd` desde una terminal con root; cable USB A-A al puerto OTG y `adb tcpip 5555` (el kit lo ofrece solo si ve el box por USB). |

¿Probaste otro box? Mandá tu informe: ver [CONTRIBUIR.md](CONTRIBUIR.md).

Estados: ✅ probado completo · 🟡 solo diagnóstico / modo seguro · ❌ problemas conocidos

---

## Game TV Stick "Q9 Max" (Amlogic S905W, p212): resultado final

**Qué quedó hecho**

- Fecha y hora automáticas, zona horaria, animaciones a 0.5x.
- 3 apps basura de usuario desinstaladas, con backup del APK: `com.master.xmessage`, `com.master.tv.market`, `com.android.mgstv` (IPTV disfrazada). No volvieron después de reiniciar.
  *Desde el 2026-12-18 (regla "apps del cliente no se tocan"): `com.master.tv.market` y `com.android.mgstv` tienen "tv" en el nombre, palabra clave protegida en `listas/proteger.txt`, así que el kit no las quitaba. Desde el 2026-12-24 "tv" ya no es palabra clave y esa lista se dividió en `proteger_duro.txt` y `recomendadas.txt`: como están por nombre exacto en `bloat_conocido.txt`, se vuelven a proponer (salvo que las haya instalado el cliente).*
- Sin video ni música de arranque (`/data/local.prop`, reversible): arranca en negro en ~40 s.
- SmartTube instalado.
- FLauncher como inicio, con fondo propio y una fila de Favoritos: GameBox (juegos), SmartTube, Netflix y Play Store.
- Ocultas en FLauncher, **no desinstaladas**: Clean Up, YouTube viejo, Galería, Música y Miracast. Corren como sistema o el launcher original las usa.
- RAM disponible en frío con FLauncher: ~850 MB.

**Juegos** (abiertos desde GameBox, sin joystick): Arcade/MAME, PS1, PSP y N64 arrancan y muestran imagen. No se escribió nada en la micro SD. Los emuladores crean sus configuraciones por defecto en la memoria interna la primera vez (normal).

**Temperatura (FLauncher)**

| Escenario (2 min quieto en el menú) | CPU total | Temperatura |
|---|---|---|
| FLauncher con la animación de resaltado (por defecto) | 78 %, con 2 de 4 núcleos apagados por calor | 87 °C prom. / 89 °C máx. |
| FLauncher sin la animación de resaltado | 5 % (FLauncher 1-3 %) | 65 °C prom. / 69 °C máx. |

No era el fondo de pantalla: sin el fondo seguía alto. `optimizar.ps1` desactiva la animación (con root). Recomendado: alargue HDMI para que el stick no quede pegado a la TV.

**Netflix**: versión de tablet preinstalada (8.143.5). Pide actualizar al abrir; con *Cancel* llega al login. **Widevine L3** (no hay `liboemcrypto`): calidad máxima **SD**, y Netflix podría dejar de aceptar el equipo en algún momento.

**Malware de sistema que no se puede quitar**: `com.master.accessibility`, escondido en `/system/app/NetflixMouseL`.

- Corre como UID system, está ofuscado (Jiagu), se actualiza solo, instala apps sin pedir permiso y vuelve a habilitar lo que se deshabilita (`pm disable-user` no persiste en este box).
- Declara `RemoteMouseService`: es el puntero del control que usa Netflix (versión tablet). Sacarlo puede dejar el control sin mouse, así que **no se toca**.
- `/system/preinstall` vuelve a instalar la tienda y la IPTV después de un reset de fábrica.
- Mitigación: bloquear `8.138.18.183` y `123.207.77.74` en el router y usar una **cuenta de Google secundaria**.

**Teclado de la PC (por scrcpy)**: funciona en el menú de GameBox (`J` = entrar, `K`/`Esc` = volver, flechas). No funciona dentro de los juegos de arcade: hace falta mando o control.
