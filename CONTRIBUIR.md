# Cómo contribuir

## Mandar el informe de un box nuevo (lo más útil)

1. Ejecutá `optimizar.bat` en modo solo diagnóstico (no cambia nada):
   ```
   optimizar.bat 192.168.1.50 --diagnostico
   ```
2. Si el box no tiene perfil, se genera `salida\<modelo>_<fecha>\para_crear_perfil.zip`. Si no, comprimí vos
   `informe\tecnico.txt`, `informe\datos.json` y `backup\paquetes_original.txt`.
3. **Revisalo antes de mandarlo.** El zip ya reemplaza la IP del box por `IP-OCULTA`. Igual fijate que no haya nada personal: nombres, cuentas o redes Wi-Fi.
4. Abrí un *issue* en GitHub con:
   - el nombre comercial del box (como dice la caja) y lo que dice la caja (Android, RAM, almacenamiento);
   - el zip adjunto;
   - qué apps del box te molestan y cuáles usás (juegos, launcher, control).

## Crear un perfil vos mismo

Copiá `perfiles/q9max-s905w.json` y cambiá:

| Campo | Qué es |
|---|---|
| `coincide` | Cómo se reconoce el box: `modelo` (`ro.product.model`), `device` (`ro.product.device`), `plataforma` (`ro.board.platform`), `fingerprint_contiene`. Todo lo que pongas tiene que coincidir. |
| `ajustes` | Animaciones, hora automática y zona horaria. |
| `desinstalar_apps_usuario` | Descripción de apps basura de este box. **Solo cuentan las que también están en `listas/bloat_conocido.txt`**: el perfil no puede agregar otras. El script igual verifica que no sean de sistema, ni protegidas, ni **del cliente**, y hace backup del APK. |
| `ocultar_en_flauncher` | Apps de sistema que molestan: se ocultan del menú, no se tocan. |
| `proteger` | Paquetes que **nunca** se tocan: juegos, emuladores, frontend, launcher original, control remoto. |
| `instalar` | SmartTube / FLauncher, favoritos y fondo. |
| `sin_animacion_arranque` | Solo si tiene root y `ro.debuggable=1` **y lo probaste**. |
| `observaciones` | Todo lo que aprendiste (se muestra al técnico). |

Reglas para aceptar un perfil:
- Nada que desinstale apps de sistema, toque `/system`, la tarjeta de memoria o los juegos.
- Ante la duda, el paquete va a `proteger` o a `ocultar_en_flauncher`, nunca a desinstalar.
- Probado en un box real, con los juegos andando después del reinicio.

## Listas

- `listas/malware_conocido.txt`: `tipo|valor|descripción|nivel` (nivel 1 = app de usuario que se puede quitar; 2-3 = grave / de sistema, solo se informa).
- `listas/proteger_duro.txt` (nivel 1): palabras clave (`kw:`) y paquetes (`pkg:`) que **nunca** se pueden elegir. Solo sistema, launchers, Play Store / Google y malware que no se puede quitar. Si falta, el kit se frena.
- `listas/recomendadas.txt` (nivel 2): apps útiles, mismo formato. Aparecen sin tildar y se pueden quitar con confirmación y copia del APK.
- `listas/bloat_conocido.txt`: `paquete|qué es|categoría` (categoría opcional: `proxy`, o `IPTV/cine precargada`, que va en grupo propio y sin tildar). Las **únicas** apps de usuario que el kit propone quitar, si no están por nombre exacto en `proteger_duro.txt` o `recomendadas.txt` y no las instaló el cliente.
- `listas/instaladores_sospechosos.txt`: `paquete|qué es`. Servicios del box que instalan apps solos: lo que instalan va a "Preinstaladas por el fabricante", no a las del cliente. Solo clasifica, no quita nada.
- `listas/apps_conocidas.txt`: `paquete | nombre | qué es | veredicto` (basura / IPTV precargada / útil / desconocida). Catálogo de apps ya analizadas; solo informa, no tilda ni quita.
- `listas/servidores_bloquear.txt`: `dominio|IP|paquete`. Tabla "Servidores para bloquear en tu router" del informe del cliente, si el box tenía ese paquete. Solo informa.
- `listas/firmas_oficiales.txt`: `paquete|firma` de apps oficiales, solo para marcar "origen no oficial" en el informe técnico (nunca para quitar nada).
- **Regla de máxima prioridad:** las apps que instaló el cliente no se tocan nunca (ni desinstalar, ni deshabilitar, ni ocultar). No agregues a `bloat_conocido.txt` apps que el cliente pueda haber elegido instalar.
- `listas/juegos_keywords.txt`: palabras que identifican juegos y emuladores.

## Código

PowerShell 5.1 (el que trae Windows), sin módulos externos. Los `.ps1` con tildes se guardan en **UTF-8 con BOM**. Probá siempre primero con `--diagnostico`.
