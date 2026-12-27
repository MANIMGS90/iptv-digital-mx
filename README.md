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

## Lectura de nombres como en Roku + guia mas rapida (v1.6)
- Se paso a la app TODA la logica de nombres de la app de Roku (epg_config.brs): letras disfrazadas (circuladas, ancho completo, euro/epsilon, matematicas, cirilicas/griegas, subindices), numeros dentro de palabras (0->o 1->i 3->e 4->a 5->s 7->t 8->b 9->g), "T|N|T", separadores ("|", "/", ":", "-", ...), claves por pedazos del nombre y busqueda aproximada (nombres abreviados o con letras cambiadas; nunca mezcla espn2 con espn3).
- Simbolos extra: letras matematicas huecas (script/fraktur/doble trazo), cuadradas y circuladas negativas, banderas-letra, parentesis ⒜, numeros circulados ①-⑨, marcas combinantes y caracteres de ancho cero (se ignoran), y mas letras griegas/latinas.
- Mas rapido: la guia se lee y se indexa por nombre en otro hilo; se baja a la vez la version rapida "ahora" de tu guia (guide_roku_now.xml) que se usa solo mientras termina la completa; y el enlace canal-guia se hace por tandas para no trabar la pantalla.
- Se buscan canales por tvg-id, nombre completo, cada pedazo del nombre y, al final, nombre aproximado. El servidor sigue siendo la fuente principal; tu guia fija rellena los canales sin programacion vigente.

## TV en vivo directo en pantalla completa, como el Roku (v1.7)
- **TV en vivo** ya no abre una lista de canales: entra DIRECTO en pantalla completa con el ultimo canal visto (guardado por id estable, como en el Roku; si no hay, el primero). El mosaico muestra "Ultimo: nombre del canal".
- Al abrir la app reanuda solo el ultimo canal (Configuracion > "Abrir directo en el ultimo canal"; Atras regresa al Home).
- Los canales se buscan en la guia completa: menu (Izquierda en "ahora") > "Buscar canal...", categorias y favoritos.
- Reloj siempre visible en pantalla completa.
- Vigilante de reconexion (3 capas, como el Roku): imagen congelada ~20 s, ~90 s sin reproducir, y reconexion de seguridad cada ~30 min; si hay error, reintenta solo a los ~30 s.
- Se quitaron de la app la lista de canales de TV en vivo (live_tab.dart) y la guia en lista (guide.dart): se pueden borrar de GitHub, pero si quedan no estorban.

## Continuar viendo dentro de Peliculas y Series (v1.8)
- El Home ya no muestra "Continuar viendo". Ahora es la PRIMERA categoria dentro de **Peliculas** y de **Series** (como en el Roku), en cuadricula de posters con su barrita de avance; se abre sola si hay algo a medias.
- Tocar una pelicula abre su detalle con "Continuar desde mm:ss"; tocar una serie abre sus episodios con "Continuar T1 E2".
- Se arreglo el logo del Home en el celular (se veia cortado arriba).

## Tiempos en peliculas y series (v1.9)
- Reproductor: arriba de la barra sale "tiempo transcurrido / duracion total", a la derecha "Faltan ..." y la hora a la que termina.
- Detalle de pelicula: Duracion (del servidor o, si no la trae, la del video) y "Continuar desde 12:34 de 1:45:00".
- Series: cada episodio muestra su duracion cuando el servidor la trae.

## Cierre automatico de la guia (v1.10)
- Como en el Roku: la guia completa se cierra sola a los 8 s sin tocar nada y el video vuelve a pantalla completa, sin cambiar de canal. Cada tecla o toque reinicia la cuenta (no corre mientras se escribe en el buscador).

## Busqueda con categoria y canal/categoria/programacion que cuadran (v1.11)
- En la busqueda de la guia, cada canal muestra bajo su nombre la CATEGORIA a la que pertenece.
- Al elegir un canal desde una busqueda se sintoniza la categoria completa de ese canal: arriba/abajo recorren todos los canales de esa categoria, y la guia queda en esa categoria con ese canal enfocado.
- Al abrir la guia, categoria/favoritos siempre cuadran con el canal que se esta viendo (si no, pasa a la categoria de ese canal) y el filtro "solo con guia" nunca esconde el canal que se ve.
- El panel superior de la guia muestra la categoria del canal enfocado junto a su horario.

## Control parental con PIN (v1.12)
- Configuracion > Control parental: crear un PIN de 4 NUMEROS (teclado numerico propio, tambien acepta los numeros del control remoto). El PIN se guarda cifrado (hash con sal), nunca en texto.
- Bloquear categorias de canales en vivo, peliculas y series (Elegir categorias a bloquear), y bloqueo AUTOMATICO de categorias para adultos (ADULTOS, XXX, +18, 18+, PORN...).
- Las categorias bloqueadas salen con candado: piden el PIN para abrirse; sus canales/peliculas/series no aparecen en "Todos", busquedas, favoritos ni al cambiar de canal con arriba/abajo, ni se reanuda solo el ultimo canal si es de una categoria bloqueada. Un canal bloqueado tecleado por su numero tambien pide el PIN.
- Lo que se abre con el PIN queda abierto solo mientras la app esta abierta (o hasta "Volver a bloquear ahora").
- Quitar PIN y desbloquear todo: pide el PIN, confirma, y deja la app como al inicio. Si se olvida el PIN: desinstalar y volver a instalar la app lo restablece.
- Para entrar a Control parental, si ya hay PIN, tambien lo pide.

## Ajustes v1.13
- Al abrir la app (despues de cerrarla por completo) entra al HOME; el interruptor "Abrir directo en el ultimo canal" (Configuracion) ahora viene apagado y se puede encender si se quiere. El mosaico "TV en vivo" sigue abriendo el ultimo canal en pantalla completa.
- Guia en el celular: el panel de arriba muestra la descripcion completa (2 lineas; al tocar un programa el panel crece y se puede deslizar para leerla toda). Con la descripcion abierta, la guia espera 25 s antes de cerrarse sola.

## Perfiles independientes, buscador corregido y Home (v1.14)
- **Cada perfil guarda sus propios datos** (servidor + usuario): favoritos, "Continuar viendo" de peliculas y series, ultimo canal y preferencias de la guia. Dos cuentas del mismo servidor ya no comparten nada. Al borrar un perfil tambien se borran sus datos.
- **Buscador de la guia** (menu > Buscar canal...): busca en TODOS los canales (antes solo buscaba dentro de la categoria abierta), filtra mientras se escribe, no distingue mayusculas/acentos/signos, acepta palabras en cualquier orden o pegadas ("hbofamily"), entiende nombres disfrazados (E$PN) y, si no hay resultados, tolera letras mal escritas. Cada resultado muestra su categoria.
- **Home**: el mosaico "TV en vivo" ya no muestra el ultimo canal. Se quito el interruptor de Configuracion: al abrir la app SIEMPRE entra al Home.

## Vigencia de la cuenta y mosaico TV en vivo (v1.15)
- El mosaico "TV en vivo" del Home ya no muestra texto debajo.
- Configuracion > cuenta activa: Vencimiento (fecha y dias/horas restantes; en naranja si faltan 7 dias o menos, en rojo si vencio), Estado de la cuenta (activa, vencida, prueba) y Conexiones (en uso de maximo). Lo informa el servidor (Xtream: exp_date, status, max_connections, active_cons); las listas M3U no lo informan.
- Si la cuenta esta vencida (o suspendida) al abrir la app o al iniciar sesion, no entra: cierra la sesion y vuelve a la pantalla de inicio con el aviso "Tu cuenta vencio el dd/mm/aaaa. Entra con otra cuenta." para entrar con otro perfil.

## Audio en todos los canales: motor mpv + FFmpeg (v1.16)
- Antes la app usaba el reproductor normal de Android (ExoPlayer), que en muchos equipos NO trae el decodificador de audio Dolby Digital (AC3), Dolby Digital Plus (E-AC3) ni DTS: el canal se veia pero no se oia, y en VLC u otros si.
- Ahora el video se reproduce con **media_kit (mpv + FFmpeg)**, como VLC: decodifica por software AC3, E-AC3, DTS, MP2, AAC-LATM, etc. El video sigue usando aceleracion por hardware.
- Audio 5.1 se mezcla a estereo con volumen normalizado, para que siempre se oiga; el User-Agent de reproductor IPTV se manda en todas las peticiones.
- Aplica a TV en vivo y a peliculas/series. La app pesa mas (incluye las librerias FFmpeg/mpv) y la primera compilacion tarda mas.

## Guia: programacion "continua" del servidor y interruptor (v1.17)
- Si el servidor manda para un canal un solo "programa" larguisimo o de relleno (ej. BITME 01:00-07:00 "Programacion continua, sin horario fijo": 5 horas o mas, o que diga programacion continua / sin horario / 24 horas / 24/7) NO cuenta como programacion real: ese canal se llena con la guia integrada (o la siguiente fuente), que si trae los programas de verdad. Si ninguna fuente trae algo mejor, se sigue mostrando lo del servidor.
- Interruptor "Usar la guia del servidor" (Configuracion): una sola guia alimenta la mini guia y la guia completa. Al apagarlo tambien se deja de usar la guia corta del servidor (antes seguia mostrando programacion vieja del servidor).
- Configuracion muestra cuantos canales con programacion trajo cada fuente.

## Orden de categorias como en el Roku (v1.18)
- TV en vivo: Mexico, Cine, Infantil, Musica, Cultura, Deportes y eventos, 24/7, las demas (incluye radio) y al final Adultos.
- Siempre entra primero al Home. La primera vez que se abre TV en vivo empieza en el primer canal de Mexico.

## Logos de canales
- Al compilar, tools/fetch_logos.py mete los logos de Mexico y las cadenas mas comunes dentro del APK.
- Si el servidor no trae logo (o no carga): se usa el de otro canal con el mismo nombre, el de la guia, el de iptv-org y, al final, las iniciales.
