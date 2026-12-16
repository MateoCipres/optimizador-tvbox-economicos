# Aviso

- **Usalo bajo tu propio riesgo.** El script es conservador (diagnostica primero, pregunta antes de cada cambio, hace backup y genera un `restaurar.bat`), pero estos boxes tienen firmwares raros y modificados. Nadie puede garantizar que no pase nada.
- **No se distribuyen ROMs, juegos, BIOS ni firmwares.** Este proyecto no incluye, enlaza ni ayuda a conseguir ningún juego. Solo protege los que el box ya trae para que no se toquen.
- **No incluye binarios de terceros.** `descargas.bat` baja adb (Google), FLauncher (GitLab oficial) y SmartTube (GitHub oficial) y verifica el SHA256 de cada uno.
- **Malware de fábrica.** Muchos boxes económicos traen software espía o instaladores silenciosos *dentro del sistema*, y en general no se pueden quitar sin flashear. Recomendación: **usá una cuenta de Google secundaria** en el box (nunca la principal ni la del banco), no guardes contraseñas en él y bloqueá en el router las IPs que marque el diagnóstico.
- El script **nunca**: formatea, hace factory reset, flashea, desinstala apps de sistema, escribe en la tarjeta de memoria o en `/system`, ni inicia sesión en cuentas.
- Este proyecto no tiene relación con Google, Netflix, YouTube, Amlogic ni con los fabricantes de los boxes. Las marcas son de sus dueños.
