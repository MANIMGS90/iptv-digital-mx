# IPTV DIGITAL MX

Reproductor IPTV para celular y Android TV (login Xtream Codes y URL M3U).
La app no incluye canales: cada usuario pone los datos de su propio proveedor.

## Compilar el APK (gratis, sin instalar nada)
1. Crea una cuenta en github.com y un repositorio nuevo (público, para que Downloader pueda bajar el APK).
2. Sube TODO el contenido de esta carpeta (incluida la carpeta oculta `.github`).
3. Entra a la pestaña **Actions** > **Compilar APK** > **Run workflow**.
4. Espera unos 8-10 minutos. Al terminar, el APK queda en **Releases**.

## Descargarlo con Downloader (Android TV / Fire TV)
Enlace directo, siempre apunta a la última versión:

    https://github.com/TU_USUARIO/TU_REPO/releases/latest/download/IPTV_DIGITAL_MX.apk

Pégalo en Downloader. Para un código corto, se puede registrar en AFTVnews.

## Control remoto en TV
- Arriba / abajo en el reproductor: cambiar de canal.
- OK: mostrar u ocultar la barra superior.
- Atrás: salir del canal.

## Escribir los datos sin teclear letra por letra (v1.1)
En la pantalla de login hay varias formas:
- **LLENAR DATOS DESDE MI CELULAR**: la TV muestra un QR, una direccion y un codigo de 4 digitos. Se abre en el celular (mismo WiFi), se escriben los datos con el teclado del celular y se envian a la TV.
- **Boton Pegar** en los campos de servidor y URL M3U (copiar en el celular o la PC y pegar).
- Pegar una URL M3U que ya trae usuario y contrasena: la app entra como Xtream sola.
- Perfiles guardados: se escriben una sola vez.
- Gratis, del sistema: app **Fire TV** (Fire Stick) o **Google TV / Android TV Remote** en el celular, que dan teclado y dictado por voz; o un teclado USB/Bluetooth.

## Peliculas y series (v1.2)
- Pestañas abajo: **En vivo**, **Peliculas** y **Series** (solo con login Xtream; una lista M3U solo trae canales).
- El catalogo se carga la primera vez que se abre cada pestaña.
- Peliculas: toca el poster para reproducir. Barra de progreso, pausa y +/-10 segundos.
- Series: toca la serie, elige temporada y episodio. Al terminar, pasa al siguiente episodio.
- Control remoto: OK = pausa/play, izquierda/derecha = -10/+10 s, arriba/abajo = episodio anterior/siguiente.
