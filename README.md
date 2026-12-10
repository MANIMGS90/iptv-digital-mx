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

## Home, detalle con "Continuar" y guia de programacion (v1.3)
- **Home** al entrar: logo grande y mosaicos (TV en vivo, Peliculas, Series, Guia de TV, Configuracion) y la fila **Continuar viendo**.
- **Peliculas**: al tocar la caratula se abre el detalle (caratula, sinopsis, director, genero, duracion) con **Reproducir** o **Continuar desde mm:ss**.
- **Series**: caratula y sinopsis arriba, boton **Continuar T1 E2** y temporadas/episodios. El progreso se guarda cada 5 s.
- **Guia de TV**: programa actual con barra de avance, el siguiente, y la programacion completa del canal al tocarlo. Fuentes en orden: servidor (xmltv.php o url-tvg de la lista), guia integrada IPTV DIGITAL MX, y las URL externas que agregue el usuario. Si ninguna trae un canal, se pide al servidor su guia corta.
- **Configuracion**: activar o apagar la guia del servidor y la integrada, agregar o quitar varias URL de guia externas, actualizar la guia, ver el estado de cada fuente y cambiar de lista.

## TV en vivo estilo Roku + guia tipo TiviMate (v1.4)
**Control remoto (TV)** - igual que la app de Roku:
- Arriba / Abajo: canal anterior / siguiente (sale la mini guia).
- OK: muestra u oculta la mini guia (se cierra sola a los 5 s).  Derecha: mini guia.
- Izquierda o Info: guia completa (con el video en miniatura arriba).
- Atras: cierra la mini guia; otra vez, sale al menu.
- Numeros: ir a un canal por su numero (2 s de espera).  0: canal anterior.  CH+ / CH-: siguiente / anterior.

**Guia completa**: Arriba/Abajo cambian de canal (rueda infinita), Derecha adelanta la hora, Izquierda la atrasa; en "ahora", una Izquierda mas abre el menu (solo con guia, favoritos, categorias). OK sintoniza el canal con foco. Info amplia la descripcion. Atras cierra menu, descripcion o guia.

**Celular (gestos tipo TiviMate)**: tocar = mini guia; deslizar arriba/abajo = siguiente/anterior; deslizar a la derecha = guia completa; a la izquierda = mini guia. En la guia: arrastrar a los lados mueve la hora, tocar un canal lo sintoniza, tocar un programa muestra su descripcion. Botones en la mini guia: guia, favorito y ajustar pantalla.

## Ajustes v1.5
- Guia: el SERVIDOR es la fuente principal; la guia integrada IPTV DIGITAL MX (fija, no se puede apagar ni borrar) rellena los canales que el servidor no trae; despues van las URL externas del usuario (se pueden agregar varias).
- Numeros del control: digitos libres (1, 2, 3, 4 o mas). Cambia directo cuando ningun otro canal puede continuar ese numero; si no, espera 1.2 s o se confirma con OK. 0 solo = canal anterior.
- La guia recuerda categoria, favoritos y "solo con guia" (tambien al cerrar la app), abre con foco en el canal que se esta viendo y el menu se abre sobre la categoria activa (marcada con una palomita).
- Celular: arrastrar a la derecha una vez mas en "ahora" (o el boton Menu) abre categorias y favoritos. Se quito deslizar a la izquierda; la mini guia sale al tocar y en cada cambio de canal.
