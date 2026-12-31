# Lanzador de Silver Palace para Mac: preguntas frecuentes

[English](FAQ.en.md) · [한국어](FAQ.ko.md) · [日本語](FAQ.ja.md) · [简体中文](FAQ.zh-Hans.md) · [繁體中文](FAQ.zh-Hant.md) · [ไทย](FAQ.th.md) · [Français](FAQ.fr.md) · [Deutsch](FAQ.de.md) · **Español** · [Русский](FAQ.ru.md) · [Português (Brasil)](FAQ.pt-BR.md) · [Bahasa Indonesia](FAQ.id.md)

Busca tu problema. Cada respuesta explica la causa, la solución y el ajuste que toca (lanzador 0.5.0). Abre los ajustes con el botón **Configuración** de la pantalla principal o con ⌘,. Hay siete pestañas: **General**, **Gráficos**, **Juego** y **Espacio** para el día a día, y **Solución de problemas**, **Avanzado** y **Experimental** para resolver problemas. Los ajustes poco usados están plegados en una línea, haz clic para abrirlos. ¿No sabes por dónde empezar? Pulsa **Solución de problemas > Arreglar automáticamente** y luego **Solo revisar**. Si no se arregla, informa del problema o pregunta en [Discord](https://discord.gg/y9mxJv2ctT).

- [Antes de empezar](#antes-de-empezar) (9)
- [Instalación y descarga](#instalación-y-descarga) (18)
- [Actualizaciones](#actualizaciones) (8)
- [Iniciar y cerrar](#iniciar-y-cerrar) (14)
- [Inicio de sesión y cuenta](#inicio-de-sesión-y-cuenta) (7)
- [Pantalla y gráficos](#pantalla-y-gráficos) (21)
- [Mando, controles y sonido](#mando-controles-y-sonido) (13)
- [Idioma](#idioma) (4)
- [Rendimiento, calor y memoria](#rendimiento-calor-y-memoria) (8)
- [Wine y ajustes avanzados](#wine-y-ajustes-avanzados) (8)
- [Usar el lanzador](#usar-el-lanzador) (4)
- [Informes y ayuda](#informes-y-ayuda) (7)

## Antes de empezar

### 1. ¿Qué es este lanzador? ¿Es oficial?

No es oficial. Es un lanzador gratuito que ejecuta la versión de Windows de Silver Palace en Mac con Apple Silicon, usando Wine (software que ejecuta programas de Windows en Mac) y D3DMetal de Apple. No tiene relación con Elementa Games, Apple ni CodeWeavers.

La descarga, la instalación y los parches del juego los sigue haciendo el lanzador oficial de la compañía. Este lanzador lo ejecuta oculto en segundo plano y lo ajusta todo para tu Mac. El soporte del juego no atiende Mac, así que cuéntanos aquí los problemas del lanzador.

### 2. ¿Me pueden banear por usarlo?

Nadie puede prometer que sea seguro. La compañía no da soporte oficial a Mac ni a Wine, y desde fuera no se puede saber cómo decide el antitrampas (ACE). Lo que le pase a tu cuenta corre por tu cuenta.

Para bajar el riesgo, no toques la pestaña **Experimental**. El trazado de rayos, MetalFX para la generación de fotogramas FSR, el tratamiento de tpshell, el Wine arm64 y el cambio de cuenta llevan cada uno su propio aviso de baneo. Si no te puedes permitir perder la cuenta, lo más seguro es Windows.

### 3. ¿Funciona en mi Mac?

- **Chip**: solo Apple Silicon (M1 o posterior). Los Mac con Intel no sirven.
- **macOS**: se recomienda la 27. También está confirmado que el juego arranca desde la 26.6. En 26.2 y 15.5 la ventana del juego nunca apareció. De la 26.3 a la 26.5 aún no hay informes. El lanzador en sí se abre desde macOS 14.
- **Memoria**: el mínimo son 16 GB. Con 8 GB es muy difícil jugar: en un M2 con 8 GB, alguien obtuvo solo entre 1 y 10 FPS, incluso con **Equipos modestos** activado y los gráficos al mínimo.
- **Espacio libre**: unos 124 GB para la primera descarga, más unos GB para Wine y el entorno de Windows.
- **Rosetta 2**: imprescindible.

Los Mac que ya se han probado están en la [tabla de compatibilidad](README.es.md#compatibilidad-de-mac-informes-recibidos-hasta-ahora).

### 4. ¿Cuántos FPS tendré?

Depende mucho del Mac, la resolución y la escena. Algunos informes:

- **M1 Pro 16 GB** (Equilibrado, escalado, 1728x1117, límite de 60): unos 30 en las primeras zonas, y de 41 a 51 FPS de media según el lanzador
- **M5 Pro 24 GB** (límite de 60): de 50 a 58 FPS de media en sesiones largas, con bajadas a 10-36 en los momentos pesados

Las primeras veces va más lento porque aún se están creando los shaders. Para compartir tu resultado, abre **Informar de un problema…** y elige **Funciona: compartir los resultados de mi Mac**.

### 5. El juego ocupa 42 GB. ¿Por qué necesito 124 GB?

La descarga es de unos 42 GB, pero los trozos comprimidos y los archivos ya extraídos conviven un tiempo en el disco. Los requisitos oficiales de PC también piden 115 GB (contados como en Windows), que en Mac son unos 124 GB.

El lanzador comprueba el espacio antes de la primera descarga. Si falta, te avisa y puedes elegir **Descargar de todos modos**, pero si el disco se llena a mitad, la instalación falla. Si no te cabe, pásalo a un SSD externo antes de descargar.

### 6. ¿Cómo instalo Rosetta 2?

Abre Terminal, pega esta línea y pulsa Intro.

`softwareupdate --install-rosetta --agree-to-license`

Después vuelve al lanzador y pulsa otra vez el botón grande. Solo hace falta una vez. En **Solución de problemas > Solo revisar** puedes ver si está instalado.

### 7. ¿Puedo traer el juego desde mi PC con Windows?

Sí. Copia la carpeta del juego al Mac, por ejemplo con un disco externo, y elígela con **Juego > Importar carpeta del juego…**. Se copia a `C:\Games\SilverPalace`, dentro del entorno de Windows del lanzador.

- Primero termina de preparar Wine con **Preparar**.
- Si ya hay un juego en ese sitio, se sustituye.
- Si viene de otro disco, necesitas espacio libre para el juego entero.
- Si el lanzador oficial no reconoce la carpeta, puede que igualmente pida descargarlo de nuevo.
- Para jugar también hace falta el lanzador oficial. Si no lo tienes, instálalo con **Descargar** o **Juego > Instalar desde el instalador…**.

### 8. Ya tengo CrossOver o Whisky. ¿Pasa algo?

No. Este lanzador usa su propio Wine y su propio entorno de Windows, y **Forzar salida** solo cierra sus propios procesos. Si ya descargaste el juego allí, **Juego > Buscar un juego ya descargado…** lo encuentra y lo trae. También busca en discos externos.

### 9. ¿Dónde se guardan los archivos?

Wine, el entorno de Windows, el juego, los ajustes y los registros están en una sola carpeta.

`~/Library/Application Support/Silver Palace Launcher`

En **Espacio > Carpeta de datos** ves cuánto ocupa y con **Mostrar en Finder** la abres. No borres ni muevas nada de dentro a mano. Para moverla usa **Mover a un SSD externo…**, y para liberar espacio usa **Limpieza**.

## Instalación y descarga

### 10. ¿Cómo lo instalo todo de principio a fin?

- Descarga `SilverPalaceLauncher.dmg` de la [página de versiones](https://github.com/SELCORE/silver-palace-launcher/releases/latest), ábrelo y arrastra la app a **Aplicaciones**.
- Ábrela desde Aplicaciones. Si macOS la bloquea, mira la siguiente pregunta.
- Pulsa **Instalar** una vez. Usa los ajustes recomendados para tu Mac y lo descarga todo, también el juego. Al pulsarlo aceptas también la licencia de D3DMetal de Apple, que puedes leer justo debajo del botón.
- Acepta tú las condiciones de la empresa del juego e inicia sesión cuando te lo pida. Cuando el botón diga **Jugar**, ya puedes jugar.

Hay una guía con imágenes en [Empieza aquí](START.es.md).

### 11. macOS no me deja abrir la app la primera vez

La app no está notarizada, así que macOS la bloquea una vez. Es normal.

- Abre el lanzador desde Aplicaciones y pulsa **OK** cuando salga el aviso. No pulses **Trasladar a la Papelera**.
- Abre **Ajustes del Sistema > Privacidad y seguridad**, baja hasta el final y pulsa **Abrir igualmente**.
- Pulsa **Abrir igualmente** otra vez y pon la contraseña del Mac o usa Touch ID si te lo pide.

Si dice que la app está dañada, bórrala y descarga otra vez el dmg de la página de versiones.

### 12. ¿Necesito la configuración personalizada?

No. **Instalar** ya usa los ajustes recomendados para tu Mac. **Configuración personalizada**, justo debajo, es para quien quiera elegir desde el principio el motor gráfico, DirectX, el comportamiento al jugar y los controles. En ambos casos puedes cambiarlo todo después en los ajustes.

### 13. La preparación (entorno de Windows) se atasca o da un error de kernel32.dll

Pasa cuando el disco se llena o la preparación se corta a la mitad. En nuestras pruebas, los dos casos daban exactamente el mismo `could not load kernel32.dll (c0000135)`. ([#17](https://github.com/SELCORE/silver-palace-launcher/issues/17))

- Actualiza el lanzador a la 0.4.6 o posterior. Detecta un entorno a medio hacer y lo crea de nuevo.
- Libera al menos 2,5 GB.
- Pulsa otra vez el botón grande, o **Solución de problemas > Arreglar automáticamente**.
- Crearlo tarda 1 o 2 minutos. No cierres nada mientras tanto.

Después puede que tengas que iniciar sesión otra vez.

### 14. La descarga se queda en «Comprobando el instalador oficial»

En algunas redes, el servidor del instalador de la compañía no responde. El lanzador espera como mucho 45 segundos por intento y luego descarga directamente del CDN oficial.

- Actualiza el lanzador y dale uno o dos minutos.
- Prueba otra red, como compartir internet desde el móvil.
- ¿Sigue igual? Descarga tú el instalador de PC de la [web oficial](https://silverpalace.elementagames.com) y elígelo con **Juego > Instalar desde el instalador…**.

### 15. Ha salido una ventana de instalación. ¿Qué pulso?

Es el instalador oficial de la compañía. Lee y acepta las condiciones y pulsa Instalar. Tienes que aceptarlas tú, por eso el lanzador no lo pulsa por ti.

Deja la ubicación por defecto, `C:\Program Files\SilverPalaceLauncherGlobal`. Esa unidad C: es una unidad virtual dentro de la carpeta de datos del lanzador. Si has movido esa carpeta a un disco externo, el juego también se guarda allí.

### 16. En la primera instalación, ¿qué pasa cuando se abre el lanzador oficial?

El lanzador pulsa por ti el botón de descarga del lanzador oficial. Si antes sale una ventana pequeña y no puede pulsarlo, el lanzador oficial se queda abierto: comprueba la ubicación y sigue tú. En los dos casos, el progreso se ve en la pantalla principal de este lanzador.

### 17. La descarga falla con «Failed to fetch settings (- 4 )»

El lanzador oficial envió los datos de tu equipo al servidor de la compañía y el servidor los rechazó. Llegó al servidor, así que no es que no tengas internet. Aún no sabemos por qué lo rechaza. Puedes probar esto (nada es una solución confirmada):

- Mira en **Ajustes del Sistema > General > Fecha y hora** que la hora se ajuste automáticamente
- Si usas VPN, apágala. Si no, prueba otra red
- Inténtalo de nuevo un poco más tarde

Si sigue igual, informa del problema y añade tu país y si usas VPN.

### 18. El lanzador oficial dice que mi equipo no llega a los requisitos

Compara las piezas de tu Mac con las de un PC con Windows, por eso puede salir ese aviso. Pulsa Confirmar y sigue. No bloquea ni la descarga ni el juego. Para saber si de verdad se puede jugar, mira mejor la [tabla de compatibilidad](README.es.md#compatibilidad-de-mac-informes-recibidos-hasta-ahora).

### 19. La descarga va muy lenta

Descarga el lanzador oficial, así que la velocidad depende del servidor de la compañía y de tu conexión.

- Usa cable o acércate al router. Si usas VPN, compara con ella y sin ella.
- Si el Mac entra en reposo, la descarga también se para. Enchúfalo y desactiva el reposo automático.
- Si el número lleva mucho sin moverse, mira «La descarga se detuvo» más abajo.

### 20. ¿Puedo cerrar el lanzador o apagar el Mac mientras descarga?

Sí. Lo descargado se conserva y la próxima vez sigue desde ahí. Si solo cierras la ventana, el lanzador se queda en la barra de menús y continúa. Después de apagar o de un reposo, abre el lanzador y pulsa **Reanudar**.

No cierres nada mientras se extraen archivos o se mueve la carpeta de datos.

### 21. Dice que la descarga se detuvo

Pulsa **Reanudar** y el lanzador oficial sigue descargando. Si no funciona, abre su ventana con **Mostrar lanzador** y pulsa Continuar allí. Si en esa ventana hay un error, esa es la causa. No puede continuar mientras el juego está abierto.

### 22. El lanzador oficial dice «Installing», pero aquí pone que se detuvo (por ejemplo, en 44,1 GB)

La descarga ha terminado y el lanzador oficial está extrayendo los archivos. La carpeta no crece mientras tanto, así que las versiones antiguas creían que se había parado. Ahora indica que está extrayendo los archivos del juego. No pulses **Reanudar**, solo espera. Según el Mac y el disco puede tardar mucho, y sigue haciendo falta espacio libre.

### 23. ¿Puedo instalarlo en un SSD externo?

Sí. Lo más rápido es usar **Espacio > Mover a un SSD externo…** antes de descargar el juego.

- El disco tiene que ser **APFS** o **Mac OS Plus**. exFAT y NTFS no sirven. Formatearlo con Utilidad de Discos lo borra todo, así que haz antes una copia.
- Déjalo conectado mientras juegas. Si falta, el lanzador te dice qué disco necesita.
- Los discos duros y las memorias USB lentas tardan en cargar y dan tirones, no los recomendamos.

### 24. Quiero mover el juego instalado a otro disco

Pulsa **Espacio > Mover a un SSD externo…** y elige un sitio. Wine, el entorno de Windows y el juego se mueven juntos, y en el sitio antiguo solo queda un enlace. Primero comprueba el espacio, copia, compara con el original y solo entonces vacía el sitio antiguo. Si la copia falla, tus datos siguen como estaban.

Antes cierra el juego y el lanzador oficial. No cierres el lanzador ni desconectes el disco hasta que acabe. Para volver atrás, pulsa **Devolver a este Mac** en el mismo sitio.

### 25. El instalador muestra `Storage available: -1B`

Leía mal el espacio libre en rutas de discos externos. Está arreglado en Silver Wine sp12. Comprueba en **Avanzado** > Wine que tienes sp12 o posterior y deja la carpeta de instalación por defecto.

### 26. El juego está instalado, pero el lanzador quiere descargarlo otra vez

El lanzador ha perdido la pista de dónde está el juego. Antes de descargar de nuevo, prueba en este orden. ([#11](https://github.com/SELCORE/silver-palace-launcher/issues/11))

- Si usas un disco externo, comprueba que esté conectado
- Pulsa **Juego > Buscar el juego > Buscar de nuevo** (con el lanzador abierto también busca solo cada 30 segundos)
- En el mismo sitio, elige el programa del juego con **Elegir ejecutables manualmente**
- Si la carpeta del juego está en otro lado, usa **Juego > Importar carpeta del juego…**

### 27. ¿Cómo compruebo o reparo los archivos del juego?

De los archivos del juego se encarga el lanzador oficial. Abre su ventana con **Mostrar lanzador** en la pantalla principal y hazlo allí. **Arreglar automáticamente** y **Solo revisar** de este lanzador solo miran Wine y el entorno, no si los archivos del juego están dañados por dentro.

## Actualizaciones

### 28. ¿Cómo se actualiza el lanzador?

Solo, mientras **General > Actualizar el lanzador automáticamente** esté activado (por defecto). Comprueba al abrirse y cada 30 minutos, descarga en segundo plano y se sustituye cuando cierras la ventana o sales del lanzador. Si estás jugando, espera. Las actualizaciones pequeñas llegan sin aviso.

Para hacerlo ya, pulsa **General > Buscar ahora**. Las novedades están en la [página de versiones](https://github.com/SELCORE/silver-palace-launcher/releases).

### 29. El lanzador no se actualiza

- Tiene que estar en la carpeta **Aplicaciones**. Si lo abriste desde Descargas o desde el dmg, muévelo y ábrelo otra vez.
- No se sustituye mientras el juego o el lanzador oficial estén abiertos. Ciérralos y prueba de nuevo.
- En redes que bloquean GitHub no encuentra versiones nuevas.

Si nada funciona, descarga tú el dmg y sustituye la app en Aplicaciones. El juego y los ajustes están en otra carpeta y no se tocan.

### 30. La versión nueva va mal. ¿Puedo volver a la anterior?

Sí, se guarda la versión anterior a la actualización. Pulsa el botón con la versión en **Solución de problemas > Volver a una versión anterior**. Si nunca has actualizado desde la app, el botón no aparece. Después cuéntanos qué iba mal para poder arreglarlo.

### 31. ¿Cómo se instalan los parches del juego?

Pulsa **Jugar**. El lanzador oficial busca un parche y lo descarga. Cuando termine, pulsa **Jugar** otra vez. Para mirarlo antes, pulsa **Buscar actualizaciones del juego** en la pantalla principal.

Con **Avanzado > Inicio del juego y lanzador oficial > Buscar parches del juego automáticamente** activado (por defecto), también busca y descarga cada 6 horas si la ventana está cerrada, el lanzador sigue en la barra de menús y el Mac está enchufado.

### 32. La actualización empieza de cero cada vez que pulso Jugar

Las versiones antiguas podían pausar o cerrar el lanzador oficial mientras aún aplicaba un parche. Desde la 0.4.6, el lanzador espera a que los archivos del juego dejen de cambiar. Actualízalo y deja que el parche termine una vez.

Si sigue pasando, mantén abierto el lanzador oficial con **Mostrar lanzador** hasta que acabe la actualización, e informa del problema.

### 33. El juego bajó una actualización pequeña, se cerró y no volvió

El juego descarga él mismo los parches rápidos, se cierra y espera que el lanzador oficial lo abra otra vez. Las versiones antiguas a veces cerraban antes el lanzador oficial. Desde la 0.4.7 se queda abierto hasta que acaba la comprobación, y si el juego aun así no vuelve, el lanzador lo abre una vez más. Si te pasa después de actualizar, pulsa **Jugar** otra vez.

### 34. ¿Puedo predescargar la próxima versión?

Todavía no. Hasta ahora no hemos visto que el lanzador oficial de Silver Palace ofrezca predescarga. Cuando la tenga, la añadiremos aquí.

### 35. ¿Tengo que actualizar también Wine?

No, lo hace el lanzador. Cuando sale un Silver Wine nuevo, lo cambia con el juego y el lanzador oficial cerrados. Para hacerlo ya, pulsa **Reemplazar ahora** en **Avanzado** > Wine. El juego y la sesión se conservan. Un Wine que hayas instalado tú no se toca.

## Iniciar y cerrar

### 36. El juego no arranca. ¿Qué hago primero?

- Lee el mensaje junto al botón grande, casi siempre dice el motivo.
- Pulsa **Solución de problemas > Arreglar automáticamente**. Los archivos del juego no cambian.
- Pulsa **Solución de problemas > Solo revisar**. Si sale un botón junto a una línea, púlsalo
- Si tienes macOS 26.2 o anterior, actualiza macOS
- Abre el lanzador oficial con **Mostrar lanzador** y mira si hay otra ventana o un error
- Reinicia el Mac y prueba otra vez
- Si sigue igual, usa **Solución de problemas > Informar de un problema…**

### 37. ¿Cuánto tarda en salir la ventana del juego?

En el Mac del desarrollador, unos 16 a 26 segundos en frío y de 9 a 13 segundos si el lanzador oficial ya espera en segundo plano. Puede tardar más según el Mac, el disco y los parches. La primera vez de todas puede llevar unos minutos por los shaders. Si en el registro en directo se mueven la memoria o la CPU, espera un poco más.

### 38. A veces falla al iniciar

Con **Avanzado > Inicio del juego y lanzador oficial > Reintentar si falla al jugar** activado (por defecto), lo intenta hasta tres veces más, a los 5, 10 y 20 segundos. Si fallan las tres, mira el lanzador oficial con **Mostrar lanzador**. Muchas veces hay una actualización o un aviso esperando.

### 39. Sale «no Qt platform plugin could be initialized»

Tras cambiar de motor gráfico, falta un archivo que necesita el lanzador oficial (d3d9.dll). Las versiones actuales lo devuelven a su sitio cuando pulsas **Jugar**. Si sigue saliendo, pulsa **Solución de problemas > Arreglar automáticamente**.

### 40. La ventana del juego no sale nunca, pero la memoria no para de subir

Es un problema visto en macOS 26.2 y 15.5. Cambiar de motor no sirvió, pero el mismo Mac pudo abrir el juego tras actualizar a macOS 27. Actualiza en **Ajustes del Sistema > General > Actualización de software**. ([#6](https://github.com/SELCORE/silver-palace-launcher/issues/6)) ([#9](https://github.com/SELCORE/silver-palace-launcher/issues/9))

Para que el Mac no se congele, el lanzador cierra el juego si pasa del 70 % de la memoria antes de que salga la ventana (40 % si la presión de memoria es crítica). Una vez que la ventana ha salido, nunca lo cierra por la memoria.

### 41. El juego está abierto, pero no encuentro la ventana

Puede estar en otro escritorio, en pantalla completa o minimizada en el Dock. Búscala con Mission Control (F3 o ⌃↑) o con el icono del juego en el Dock, y mira también el monitor externo. El registro en directo de la pantalla principal dice dónde está.

### 42. La ventana del juego está negra o parece congelada

Haz clic en ella para ponerla delante. Si otras ventanas la tapan del todo, el juego deja de dibujar. Si el clic no cambia nada y solo oyes sonido, mira la siguiente pregunta.

### 43. Se queda en el aviso de epilepsia (se oye el sonido)

macOS ha dejado de aceptar las órdenes gráficas del juego, así que esperar no sirve. ([#18](https://github.com/SELCORE/silver-palace-launcher/issues/18))

- Desde la 0.4.6, el lanzador te avisa en 10 a 40 segundos y reinicia el juego una vez si pasa en los primeros 5 minutos.
- Para hacerlo tú, pulsa **Forzar salida** e inicia otra vez. A algunas personas les funcionó al volver a iniciar.
- Si pasa a menudo, desactiva **Gráficos > Motor gráfico > Escalador MetalFX (DLSS)**, y también **Renderizar con Metal 4** y **Generación de fotogramas FSR con MetalFX (experimental)** en **Experimental > Gráficos** si los habías activado.

Todavía estamos buscando la causa exacta.

### 44. El juego se cierra poco después de iniciar

- Actualiza el lanzador a la 0.4.6 o posterior. Antes, el trazado de rayos podía seguir activo en los ajustes del juego aunque lo apagaras en el lanzador, y el juego fallaba en menos de un minuto. Ya está arreglado.
- Elige **Equipos modestos** en **Gráficos > Modo de rendimiento** y prueba otra vez. Si así funciona, la causa es un ajuste gráfico.
- Si has escrito algo en **Avanzado > Variables de entorno**, vacíalo.
- Si se sigue cerrando, informa del problema justo después. Así llevará los datos de tu última sesión.

### 45. El juego se ha congelado. ¿Cómo lo cierro?

Pulsa el **Forzar salida** rojo de la pantalla principal o ⌃⌥⌘G. Cierra el juego, el lanzador oficial oculto y todos los procesos de Wine que queden de este lanzador, aunque el propio Wine esté atascado. No toca otras apps. Puedes perder lo que no se haya guardado.

Para que sea automático, activa **Solución de problemas > Cerrar automáticamente el juego congelado**. Si el juego no responde durante 30 segundos estando delante, espera 1 minuto más y lo cierra.

### 46. Siguen procesos de Wine después de cerrar el juego

Puede que solo sea el lanzador oficial descansando en segundo plano para el próximo inicio. En ese caso casi no usa CPU. Para cerrarlo todo, pulsa **Forzar salida**, o **Avanzado** > Wine > **Herramientas** > **Cerrar todo Wine**. Si cierras procesos uno a uno en Monitor de Actividad o fuerzas el cierre del lanzador, es más fácil que queden restos.

### 47. ¿Puedo saltarme el lanzador oficial?

No. El juego solo funciona si lo abre el lanzador oficial, así que este lanzador lo inicia oculto y pulsa los botones por ti. Con **Avanzado > Inicio del juego y lanzador oficial > Abrir antes el lanzador oficial al abrir este lanzador** comprueba las actualizaciones antes y espera, y el juego arranca más rápido.

### 48. ¿Puede empezar el juego al abrir el lanzador?

Activa **General > Iniciar el juego al abrir el lanzador**. Justo encima, **Cuando el juego termine** decide si el lanzador vuelve a salir, se cierra o se queda como está al terminar de jugar.

### 49. Al abrir el centro de usuario, el juego se cierra con «fatal error»

Las páginas web del juego no podían usar la GPU con Wine. Las versiones actuales desactivan la GPU para esas páginas en cada inicio, en el archivo de ajustes del juego (Engine.ini). Actualiza el lanzador y abre siempre el juego desde él. ([#12](https://github.com/SELCORE/silver-palace-launcher/issues/12))

## Inicio de sesión y cuenta

### 50. Al iniciar sesión sale «Authentication failed»

El inicio de sesión se abre en tu navegador por defecto. A una persona le fallaba con Safari y le funcionó al cambiar a Chrome. Aún no sabemos qué lo impide en Safari. ([#7](https://github.com/SELCORE/silver-palace-launcher/issues/7))

- Pon Chrome u otro navegador en **Ajustes del Sistema > Escritorio y Dock > Navegador web por omisión**
- Vuelve a iniciar sesión desde el juego

### 51. La ventana de inicio de sesión está negra

Pasa con DX11. Cierra el juego, pon DirectX en **Automático** o DX12 en **Gráficos > Motor gráfico** e inicia otra vez. El motor DXMT solo admite DX11, así que cambia también el motor a D3DMetal.

### 52. El inicio de sesión falla con -21001 o carga sin parar

El juego no llega al servidor de configuración o de inicio de sesión. También pasa en Windows y es un problema de red.

- Mira si `login.elementagames.com` se abre en el navegador
- Prueba otra red. A alguien le funcionó compartir internet desde el móvil
- Prueba una VPN en Singapur o Japón
- Si ya usas una VPN, apágala

### 53. Quiero usar un proxy

Pon `host:port` o `socks5://host:port` en **Avanzado > Variables de entorno > Proxy** y pulsa Intro (ejemplo: `127.0.0.1:7890`). Se pasa al lanzador oficial, al juego y a las páginas de inicio de sesión, pero aún no hemos comprobado cuáles lo usan de verdad. Si no funciona, una VPN para todo el Mac es más fiable. Déjalo vacío para desactivarlo.

### 54. Me pide iniciar sesión cada vez

Una vez tras una actualización o tras rehacer el entorno de Windows es normal. También puede pasar al activar o desactivar el Wine arm64. Si pasa siempre, sal desde el menú del juego en vez de con **Forzar salida**, y si sigue, informa del problema.

### 55. ¿Puedo cambiar rápido entre varias cuentas?

Hay una función experimental. Activa **Experimental > Cuentas > Cambio de cuenta** y luego:

- Inicia sesión en el juego, ciérralo y pulsa **Guardar sesión actual**.
- Más tarde elige una cuenta y pulsa **Usar esta**. El estado de antes del cambio se guarda como **Antes del último cambio**.

**Lee esto antes de activarla.** Copia los archivos de sesión y valores del registro del juego. Si a la compañía no le gusta, pueden banear tu cuenta. Las cuentas guardadas nunca salen de este Mac ni van en los informes. Solo puedes cambiar entre cuentas guardadas con el mismo tipo de Wine.

### 56. ¿Puedo usar mi cuenta de Windows o del móvil?

Inicias sesión con tu cuenta de la compañía. Este lanzador ejecuta la versión normal de Windows, así que usa la misma cuenta y servidor que en Windows. Cómo se comparte el progreso entre dispositivos lo decide la compañía, mira los avisos del juego. El lanzador nunca pide ni envía tu contraseña. Si un lanzador te la pide, es falso.

## Pantalla y gráficos

### 57. ¿D3DMetal o DXMT?

Se elige en **Gráficos > Motor gráfico > Motor**.

- **D3DMetal (por defecto, recomendado)**: hecho por Apple, admite DX11 y DX12 y puede usar MetalFX.
- **DXMT**: solo DX11. Sirve para comparar si D3DMetal da problemas. Tiene fallos de puntos negros y de ventana de inicio de sesión negra.

El motor nuevo se usa desde el próximo inicio.

### 58. ¿Cómo instalo D3DMetal?

Pulsa **Gráficos > Obtener D3DMetal…**, lee y acepta la licencia de Apple, y el lanzador lo descarga e instala: 4.0 beta en macOS 27 y 3.0 en versiones anteriores. También comprueba la suma de verificación y la firma de Apple.

También puedes descargar «Evaluation environment for Windows games» de Apple y añadir la imagen de disco con **Importar…**. Sin D3DMetal, el juego arranca con DXMT.

### 59. ¿D3DMetal 4.0 beta o 3.0?

En macOS 27 lo normal es la 4.0 beta. Si la imagen se congela o el juego no arranca, cambia a la 3.0 en **Gráficos > Versión de D3DMetal**. Descarga esa versión y la sustituye. Tras el cambio se rehacen los shaders, así que las primeras veces puede dar tirones. **Renderizar con Metal 4** y las opciones experimentales de generación de fotogramas solo funcionan con la 4.0. Si parpadean líneas azules, actualiza primero macOS y prueba la 3.0 si siguen ahí.

### 60. DirectX: ¿Automático, DX11 o DX12?

Déjalo en **Automático**. DX11 puede dejar negra la ventana de inicio de sesión del juego, así que elígelo solo si tienes un motivo. Con el motor DXMT tiene que ser DX11.

### 61. ¿Qué es MetalFX (DLSS) y cómo lo activo?

El juego dibuja a menor resolución y la tecnología de Apple amplía la imagen, lo que sube los FPS.

- Activa **Gráficos > Motor gráfico > Escalador MetalFX (DLSS)** y reinicia el juego. En instalaciones nuevas viene desactivado.
- En los gráficos del juego, elige DLSS en el suavizado de bordes.

Alguien informó de un congelamiento tras unos 15 minutos con ajustes muy pesados (4K Ultra). Si te pasa, desactiva MetalFX y elige TSR o FSR en el juego.

### 62. Los FPS son bajos. ¿Cómo los subo?

Prueba de una en una, empezando por lo que más ayuda.

- Juega unas cuantas veces más. Al principio va lento por la creación de shaders.
- Desactiva **Gráficos > Pantalla > Resolución Retina (más nítida pero más exigente)**
- Usa un escalador en el juego (DLSS, TSR, FSR) con calidad Equilibrado o Rendimiento
- Pulsa **Equilibrado** o **Silencioso** en **Gráficos > Modo de rendimiento**
- Baja en el juego la niebla volumétrica, la iluminación y las sombras
- Enchufa el Mac, quita el modo de bajo consumo y cierra apps pesadas como el navegador

### 63. ¿Qué cambian los botones Silencioso, Equilibrado y Rendimiento?

Los tres primeros solo cambian el límite de FPS y el nivel de calidad en el archivo de ajustes del juego. La resolución, el suavizado y la generación de fotogramas no cambian. **Equipos modestos** también apaga funciones pesadas como MetalFX y el trazado de rayos.

- **Silencioso**: 60 FPS, calidad baja. Bueno para los ventiladores y la batería.
- **Equilibrado**: 60 FPS, calidad media. Con batería pasa a «Silencioso» al iniciar.
- **Rendimiento**: 120 FPS, calidad alta. Con batería pasa a «Silencioso» al iniciar.
- **Equipos modestos**: 60 FPS, calidad baja. Sin las funciones pesadas y con el Wine para equipos modestos.

Si los botones están en gris, el juego está abierto. Ciérralo y pulsa otra vez. Si nunca has iniciado el juego, los gráficos se aplican en el segundo inicio. Tus ajustes anteriores del juego se guardan y **Volver**, justo debajo, los recupera. Si has cambiado cosas por separado y no coincide con ninguno de los cuatro, ningún botón está encendido y la línea de abajo dice qué cambia.

### 64. ¿Cómo veo los FPS?

Activa **Gráficos > Pantalla > Metal HUD (muestra FPS y tiempo de GPU)** y reinicia el juego. En una esquina verás los FPS y el tiempo de GPU. Aunque lo tengas apagado, la pantalla principal del lanzador muestra los FPS medios de tu última sesión.

### 65. Los FPS se quedan en 48 o 60

- Mira el límite de FPS y el V-Sync del juego. **Silencioso** y **Equilibrado** limitan a 60.
- En una pantalla de 60 Hz es normal no pasar de 60.
- Si DXMT se queda en 48 FPS en un monitor de 144 Hz, elige el valor real en **Gráficos > Pantalla > Frecuencia del monitor**.

### 66. ¿Puedo limitar los FPS en DX11?

Elige 30, 40, 60, 90, 120 o **Según la pantalla** en **Gráficos > Pantalla > Límite de fotogramas DX11**. «Según la pantalla» divide la frecuencia de forma regular: 60 en 120 Hz y 72 en 144 Hz. Solo aparece con DXMT (y con el Wine arm64). Con D3DMetal usa el límite de FPS del juego.

### 67. Las primeras veces da muchos tirones

El motor gráfico está creando la caché de shaders. Se nota más al ver por primera vez una zona o un enemigo, y mejora tras unas sesiones. La caché sobrevive a la reinstalación del lanzador o de Wine, pero puede rehacerse si cambian macOS o D3DMetal.

### 68. ¿Puedo guardar o mover la caché de shaders?

Sí, en **Espacio > Caché de shaders**.

- **Copia de seguridad**: guarda las 2 últimas copias dentro del lanzador. Recupéralas con **Restaurar copia**.
- **Exportar…** / **Importar…**: para pasarla a otro Mac. Solo se usa si coinciden la generación de GPU y la versión de D3DMetal.
- **Borrar…**: pruébalo si la imagen se ve rota. Las siguientes veces volverá a dar tirones.

Solo funciona con el juego cerrado. No importes archivos de caché de desconocidos.

### 69. La imagen se ve lavada (demasiado clara y grisácea)

La salida HDR del juego está activada. El lanzador desactiva el HDR en cada inicio, así que cierra el juego y ábrelo desde el lanzador. No actives el HDR en el juego. Si sigue igual, cambia el motor a D3DMetal.

### 70. Hay puntos negros o agujeros en árboles, pelo o columnas

Es un problema conocido de DXMT. Pon **Gráficos > Motor gráfico > Motor** en D3DMetal y DirectX en **Automático**. ([#10](https://github.com/SELCORE/silver-palace-launcher/issues/10))

### 71. El juego se congela del todo (bloqueo de la GPU)

Todos los bloqueos de GPU que vimos en el Mac del desarrollador pasaron con Metal 4 activado. Ahora viene desactivado.

- Desactiva **Experimental > Gráficos > Renderizar con Metal 4**
- Desactiva **Escalador MetalFX (DLSS)** y elige TSR o FSR en el juego
- Pon en media la niebla volumétrica y la iluminación
- Si usas D3DMetal 4.0 beta, prueba la 3.0

Una vez congelado, esperar no sirve. Usa **Forzar salida**.

### 72. Las cinemáticas se atascan o la imagen se rompe

Primero elige **Equipos modestos** en **Gráficos > Modo de rendimiento**. Con una pulsación apaga Metal 4, MetalFX, el trazado de rayos y la generación de fotogramas FSR, reduce la memoria gráfica, pone los gráficos del juego como en **Silencioso** y usa el Wine ligero. **Volver a los ajustes de antes de «Equipos modestos»** recupera tus ajustes.

Si mejora, vuelve a activar las cosas de una en una y encontrarás la causa.

¿Parpadean líneas azules brillantes en la imagen? Actualiza primero macOS (**Ajustes del Sistema > General > Actualización de software**). Si siguen ahí, cambia a la 3.0 en **Gráficos > Versión de D3DMetal**. Nos lo contaron desde un Mac M6 con la 4.0 beta: con la 3.0 desaparecieron, y tras actualizar macOS tampoco salían con la 4.0.

### 73. El texto es diminuto o la imagen se ve borrosa

Activa **Gráficos > Pantalla > Resolución Retina (más nítida pero más exigente)** y reinicia el juego. Son muchos más píxeles y mucha más carga, así que usa también el escalador del juego. Una calidad de escalado demasiado baja también se ve borrosa.

### 74. En un monitor 4K el juego se dibuja en 8K

Desactiva **Resolución Retina (más nítida pero más exigente)**. Si la escala de macOS es 1x (4K usado directamente a 3840x2160), se desactiva solo. ([#8](https://github.com/SELCORE/silver-palace-launcher/issues/8))

### 75. El notch del MacBook tapa la parte de arriba

La pantalla completa usa también la zona junto al notch. Activa **Gráficos > Pantalla > Mostrar el juego debajo del notch** en los ajustes y reinicia el juego. Las franjas junto al notch quedan en negro mientras juegas, y la pantalla vuelve a la normalidad al cerrar el juego. La opción solo aparece en los Mac con notch.

### 76. ¿Puedo usar el trazado de rayos?

Existe **Experimental > Gráficos > Trazado de rayos** como experimento, pero no lo recomendamos. El juego solo muestra la opción en tarjetas NVIDIA potentes, así que el lanzador le dice que tu Mac es una RTX 5090. Los FPS bajan mucho y, si al antitrampas no le gusta, pueden banear tu cuenta. Solo funciona con D3DMetal.

### 77. ¿Puedo usar la generación de fotogramas?

Existe **Experimental > Gráficos > Generación de fotogramas FSR con MetalFX (experimental)** como experimento. Necesita D3DMetal 4 y el escalador MetalFX activado. En el M5 Pro del desarrollador, en campo abierto, los fotogramas mostrados subieron de 79 a unos 97, pero los que se dibujan de verdad bajaron a unos 49. Se ve más fluido, pero no responde más rápido.

En el juego se usa un archivo del lanzador en lugar del firmado por AMD, así que hay riesgo de baneo. Mientras está activo, el límite de FPS del juego queda bloqueado, así que limita con **Límite de fotogramas de la generación de fotogramas**.

## Mando, controles y sonido

### 78. ¿Qué mandos funcionan?

El DualSense funciona en el juego, está comprobado. El juego ve todos los mandos como un mando de Xbox. Conéctalo primero al Mac por Bluetooth o USB y luego inicia el juego. Otros mandos quizá funcionen, pero no los hemos probado todos. Cuéntanos cuáles van y cuáles no.

### 79. No detecta el mando o los botones están cambiados

- Mira la conexión en **Ajustes del Sistema > Bluetooth**, desconéctalo y conéctalo otra vez
- Cierra el juego e inícialo con el mando conectado
- Comprueba en **Avanzado** > Wine que Silver Wine sea sp17 o posterior
- Activa **Juego > Mando > Compatibilidad de mando (leer con SDL)** y reinicia el juego
- Cierra los programas de reasignación de botones y Steam

### 80. Uso un DualSense, pero salen los botones de Xbox (Y A X)

Elige PlayStation en **Juego > Mando > Iconos de botones** y verás ✕ ○ □ △. Se cambia con el juego cerrado y los botones siguen haciendo lo mismo.

### 81. Las indicaciones cambian todo el rato entre teclado y mando

En versiones antiguas de Silver Wine lo causaban movimientos mínimos del stick. Está arreglado en sp11. Mira tu versión en **Avanzado** > Wine. Si pasa con la última, comprueba que no toques el ratón o el trackpad y que el stick no tenga deriva.

### 82. El coreano, japonés o chino sale mal o no se ve en el chat

Deja **Juego > Entrada > Corregir la escritura de texto en el juego (coreano, japonés, chino)** activado. El texto que estás escribiendo puede no verse hasta que pulses la barra espaciadora. Es un problema conocido. Para no perder el último carácter, pulsa espacio una vez antes de Intro.

Con el Wine arm64, escribir en coreano en el chat aún no funciona bien.

### 83. WASD no funciona si el teclado no está en inglés

El Silver Wine normal y el Wine arm64 (0.4.4 o posterior) están hechos para que WASD llegue con cualquier fuente de entrada. Si no va, comprueba que el lanzador y Wine estén al día y, de momento, pon el Mac en una fuente de entrada inglesa. Si pasa con la última versión, dinos qué fuente de entrada usas.

### 84. Quiero usar Comando como Ctrl

**Juego > Entrada > Usar la tecla Comando izquierda como Ctrl** convierte el ⌘ izquierdo en el Ctrl de Windows dentro del juego. Viene activado, desactívalo si no te gusta.

### 85. El puntero del Mac se queda en pantalla mientras juego

A veces no se va el puntero que salió en un menú. Seguimos trabajando en ello. Casi siempre se quedaba tras tocar el ratón o el trackpad jugando con mando, y desaparecía al mover un poco el ratón otra vez. También puede salir por el Dock si el puntero toca el borde de abajo.

### 86. Las esquinas activas saltan en pantalla completa

Está arreglado en Silver Wine sp14. Mira tu versión en **Avanzado** > Wine. Si sigue pasando, desactívalas de momento en **Ajustes del Sistema > Escritorio y Dock > Esquinas activas**. ([#14](https://github.com/SELCORE/silver-palace-launcher/issues/14))

### 87. El sonido chasquea o se corta

Los chasquidos al arrancar y a los 3 minutos están arreglados en Silver Wine sp14. Si aún los tienes:

- Mira si solo pasa cuando los FPS caen mucho. En ese caso, baja los gráficos
- Con auriculares Bluetooth, compara con los altavoces del Mac o con cable
- Cierra otro software de audio (dispositivos virtuales, grabadoras)

### 88. No hay ningún sonido

- Mira el volumen del Mac y el dispositivo en **Ajustes del Sistema > Sonido > Salida**
- Si conectaste los auriculares después de iniciar el juego, reinícialo
- Mira en el juego el volumen general y el de las voces

Si las demás apps suenan y el juego no, informa del problema.

### 89. ¿Cómo hago una captura de pantalla?

Pulsa ⌘⇧9 con el juego delante. Solo se captura la ventana del juego y se guarda en **Imágenes > Silver Palace** de tu carpeta de inicio. La primera vez pide permiso para grabar la pantalla. Si dijiste que no, activa el lanzador en **Ajustes del Sistema > Privacidad y seguridad > Grabación de pantalla y audio del sistema** y ábrelo de nuevo. También sirve ⌘⇧4 de macOS.

### 90. Quiero desactivar los atajos

Al desactivar **General > Usar atajos de teclado** se apagan a la vez ⌘⇧9 (captura) y ⌃⌥⌘G (forzar cierre). Va bien si chocan con otra app. Las dos cosas siguen disponibles en el icono de la barra de menús.

## Idioma

### 91. ¿Cómo cambio el idioma del lanzador?

Elige entre 12 idiomas en **General > Idioma del lanzador**. El lanzador se abre de nuevo para aplicarlo. Si una traducción suena rara, dínoslo en Discord o GitHub.

### 92. ¿Cómo cambio el idioma del texto del juego?

Con **General > Cambiar también el idioma del juego** activado, el texto del juego sigue el idioma del lanzador. Si quieres otro, desactívalo y cámbialo en los ajustes del juego. Si lo dejas activado, el próximo inicio vuelve a poner el idioma del lanzador. Las voces no cambian.

### 93. El juego sale en otro idioma

El ruso, francés, alemán, tailandés, español, portugués e indonesio se mezclaban. Está arreglado en la 0.4.7, así que actualiza y pulsa **Jugar** otra vez. Si sigue mal, dinos qué idioma elegiste y cuál salió. De momento puedes desactivar **Cambiar también el idioma del juego** y elegirlo en el juego.

### 94. ¿Cómo cambio el idioma de las voces?

En los ajustes del juego. El lanzador no cambia las voces. Si eliges unas nuevas, el juego puede descargar más archivos de voz.

## Rendimiento, calor y memoria

### 95. Los ventiladores hacen ruido y el Mac se calienta

Es normal cuando el juego usa toda la GPU, pero se puede bajar mucho. En el Mac del desarrollador, los ventiladores se calmaron al limitar a 60 FPS, quitar la generación de fotogramas y poner el modo de energía en Automático.

- Pulsa **Silencioso** en **Gráficos > Modo de rendimiento** o pon a 60 el límite de FPS del juego
- En **Ajustes del Sistema > Batería**, cambia el modo de energía de alta potencia a Automático
- Deja **Avanzado > Inicio del juego y lanzador oficial > Cerrar el lanzador oficial cuando aparezca la ventana del juego** activado. Si no, el lanzador oficial ocupa siempre un núcleo de la CPU

### 96. Quiero jugar más tiempo con batería

Activa **Gráficos > Modo de rendimiento > Usar «Silencioso» con batería**. Si inicias con batería, pasa a 60 FPS y calidad baja, y si inicias enchufado vuelven tus ajustes. Si desenchufas a mitad de la partida no cambia al momento. Bajar el brillo también ayuda.

### 97. 16 GB de memoria o menos, y da tirones o se cierra

- Cierra el navegador, Discord y otras apps
- Activa **Gráficos > Reducir la memoria gráfica en Mac de 16 GB**. Le dice al juego que la memoria gráfica es la mitad de la del Mac. Solo aparece en Mac de 16 GB o menos y solo sirve con D3DMetal
- Baja la calidad de texturas en el juego
- Desactiva **Resolución Retina (más nítida pero más exigente)**

Para hacerlo todo de una vez, elige **Equipos modestos** en **Gráficos > Modo de rendimiento**.

### 98. Cuanto más juego, más lento va

- Puede que el Mac baje la velocidad por el calor, sobre todo un MacBook Air sin ventilador. Cambia a **Silencioso** y compara.
- Puede que falte memoria y esté usando el disco. Si la presión de memoria sale amarilla o roja en Monitor de Actividad, cierra otras apps.
- Mira si se arregla reiniciando el juego

Los informes incluyen la memoria, la CPU y los FPS de cada minuto de tu última sesión, así que enviar uno justo después de que se ponga lento ayuda mucho.

### 99. ¿Qué tiene de distinto el Wine ligero?

Quita partes que el juego casi no usa. Se elige en **Gráficos > Modo de rendimiento > Elegir por separado > Tipo de Wine**. La descarga es de unos 56 MB (el normal, unos 295 MB) y ahorra cerca de 1 GB de disco. No sube los FPS. Si da problemas, vuelve a **Estándar** cuando quieras. El juego y la sesión se conservan.

### 100. ¿Uso el Modo Juego de macOS?

El Modo Juego da prioridad al juego en la CPU y la GPU y reduce el retraso del mando y los AirPods. macOS muchas veces no reconoce los juegos de Wine, así que **Avanzado > Inicio del juego y lanzador oficial > Activar el modo de juego de macOS mientras juegas** lo activa solo mientras juegas. La opción solo sale si tienes Xcode instalado. No es imprescindible.

### 101. Todo el Mac va lento después de cerrar el juego

Si usaste la opción del Modo Juego, puede que se haya quedado activado, y entonces van más lentas las apps que no están delante. Desde la 0.4.8, el lanzador comprueba si de verdad volvió a la normalidad y, si no, lo intenta cada minuto mientras esté abierto. Actualiza y deja el lanzador abierto un rato. Si nunca usaste esa opción, cierra los procesos que queden con **Forzar salida**.

### 102. Quiero liberar espacio en el disco

En **Espacio > Limpieza** puedes elegir borrar registros, archivos temporales y versiones antiguas de Wine. No borra el juego ni los ajustes. Antes cierra el juego y el lanzador oficial.

Para que no se acumulen registros, elige en **Espacio > Borrar registros e informes de problemas automáticamente** cuánto tiempo y cuánto tamaño guardar. Viene desactivado.

## Wine y ajustes avanzados

### 103. ¿Qué hace «Arreglar automáticamente»? ¿Borra el juego?

No borra el juego. **Solución de problemas > Arreglar automáticamente** cierra los procesos de Wine que queden, reinstala Wine si está roto y restaura los ajustes de Windows y los archivos gráficos. No se puede usar mientras el juego está abierto o descargando. Si algo va mal, es el botón que puedes probar primero sin miedo.

### 104. ¿Qué es «Solo revisar»?

**Solución de problemas > Solo revisar** mira Wine, el entorno de Windows, Rosetta, macOS, la memoria, el motor gráfico, dónde está el juego, el espacio libre e internet. Solo mira, no cambia nada. Lo que se pueda arreglar tendrá un botón al lado.

### 105. ¿Cómo reinstalo Wine?

Cierra el juego y el lanzador oficial y pulsa **Avanzado** > Wine > **Reinstalar Silver Wine**. Se conservan el juego, la sesión y la caché de shaders. **Arreglar automáticamente** es más rápido, pruébalo primero.

### 106. ¿Puedo usar otro Wine o CrossOver?

No hay un ajuste para eso. Solo usa Silver Wine, hecho para Silver Palace. Lleva arreglos de controles, sonido, discos externos y antitrampas, así que con otro Wine podrían volver los problemas de esta página.

### 107. ¿Qué es el Wine arm64? ¿Es más rápido?

**Experimental > Wine > Wine arm64 (sin Rosetta)** es una versión de prueba que ejecuta Wine y los gráficos sin Rosetta. De momento recomendamos el Wine normal.

- Necesita macOS 27 o posterior.
- Dibuja con otro sistema en lugar de D3DMetal. MetalFX solo funciona si eliges DX11.
- La primera vez, preparar los shaders puede tardar muchísimo y dar muchos tirones.
- Hay riesgo de baneo, porque no sabemos cómo lo ve el antitrampas.

Al desactivarlo vuelve el Wine normal.

### 108. ¿Qué es el tratamiento de tpshell? ¿Lo necesito?

Da sustitutos de dos funciones de Windows que busca la protección del juego (**Experimental > Antitrampas**). Si el juego arranca bien, no lo toques. Si el antitrampas lo ve como una manipulación, pueden banear tu cuenta. En instalaciones nuevas está desactivado, pero si llevas tiempo usándolo puede estar activado.

### 109. Quiero poner variables de entorno

Escribe `NAME=value` en **Avanzado > Variables de entorno**, separadas por espacios, y pulsa Intro (ejemplo: `MTL_HUD_ENABLED=1`). Desde el próximo inicio las reciben Wine, el lanzador oficial y el juego. En **Añadir un valor sugerido** hay valores listos para usar.

No se admiten nombres que Wine necesita para arrancar, como DYLD_*, WINEPREFIX y PATH. Si el juego deja de arrancar, vacía primero esa casilla. No pongas valores de internet que no entiendas.

### 110. ¿Cómo desinstalo el lanzador?

Si solo tiras la app a la papelera, el juego y Wine se quedan en el disco. Usa **Avanzado > Desinstalar el lanzador…**.

- **Quitar y conservar el juego**: si lo vuelves a instalar, sigues jugando sin más. Se borran las cuentas guardadas, los ajustes del lanzador y las copias de shaders.
- **Quitar todo, incluido el juego**: borra toda la carpeta de datos. No se puede deshacer.

Las capturas se quedan en la carpeta Imágenes. Tu progreso está en los servidores del juego.

## Usar el lanzador

### 111. He cerrado la ventana, pero el lanzador sigue abierto

Está en la barra de menús. Desde ahí puedes ver el estado y el tiempo de juego, iniciar el juego, hacer capturas, forzar el cierre e informar de problemas. Para salir del todo, haz clic en el icono y elige **Salir del lanzador**. Si quieres que se cierre con la ventana, desactiva **General > Mostrar el icono en la barra de menús**.

### 112. La ventana del lanzador desaparece al empezar el juego

Se guarda en el Dock para no estorbar y vuelve al salir del juego. En **General > Cuando el juego termine** puedes cambiarlo a **Cerrar el lanzador** o **No hacer nada**. Con la última opción, la ventana también se queda al empezar el juego.

### 113. ¿Cómo se miden el tiempo de juego y los FPS medios?

El tiempo de juego es lo que has jugado con este lanzador. Se guarda solo en este Mac y no cuenta Windows ni otros Mac. Los FPS medios solo cuentan mientras la ventana del juego está delante, sin el título ni el inicio de sesión. Para ver los FPS en directo, activa **Gráficos > Pantalla > Metal HUD (muestra FPS y tiempo de GPU)**.

### 114. ¿El fondo puede ser un vídeo?

Activa **General > Usar el video del sitio oficial como fondo**. Descarga el vídeo una vez de la web oficial, lo guarda en este Mac y lo pausa mientras juegas. Al desactivarlo vuelve la misma imagen que en el lanzador oficial.

## Informes y ayuda

### 115. ¿Cómo informo de un problema?

- Pulsa **Solución de problemas > Informar de un problema…** justo después de que pase.
- Elige el tipo de problema y escribe qué pasó, en el idioma que quieras.
- Pulsa **Abrir un issue en GitHub** y se abrirá una página ya rellenada. Revísala y envíala.
- Si el informe es muy largo, aparece un archivo en el Finder. Arrástralo a la casilla del informe del lanzador, al final de la página.

No pongas solo «no va». Decir cuándo, dónde y qué hiciste, por ejemplo «ayer iba y desde la actualización se queda en el aviso», lo hace todo mucho más rápido.

### 116. No tengo cuenta de GitHub

Pregunta en [Discord](https://discord.gg/y9mxJv2ctT). Pon el modelo de Mac, la versión de macOS y del lanzador, el texto exacto de la pantalla y lo que ya has probado. También puedes copiar el informe con **Copiar** en la ventana de informe. Léelo antes de publicarlo.

### 117. ¿El informe lleva datos personales?

Se ocultan los correos, tu nombre de usuario, la ruta de tu carpeta de inicio y los tokens de inicio, y nunca van las cuentas guardadas. Lleva el modelo de Mac, macOS, los ajustes, los registros recientes y datos de rendimiento. Los issues de GitHub son públicos, así que léelo antes de enviarlo y no escribas nunca contraseñas ni datos de la cuenta. No se sube nada hasta que lo envías.

### 118. ¿Cuándo uso el registro de diagnóstico?

Solo si el juego no arranca y no sabes por qué, o si te lo pedimos. Activa **Solución de problemas > Registro de diagnóstico (ralentiza el juego)**, inicia el juego una vez para que se repita el problema y envía un informe. Hace el juego más lento y los registros más grandes, así que desactívalo después.

### 119. ¿Dónde están los registros?

Abre **Registro** en la pantalla principal para ver lo más reciente y pulsa **Carpeta de registros** dentro para ver los archivos. No publiques los registros en bruto. **Informar de un problema…** oculta los datos personales y es más seguro.

### 120. ¿Cuesta dinero? ¿Cómo ayudo?

Es gratis. Si alguien lo vende, es una estafa. Lo que más ayuda es contar cómo te va con **Funciona: compartir los resultados de mi Mac**, enviar informes detallados o mejorar las traducciones. Está explicado en [CONTRIBUTING](../CONTRIBUTING.md).

### 121. No tengo ni idea, arregladlo y ya

Sinceramente, entonces juega en un PC con Windows. Esto es un lanzador no oficial para Mac, sin soporte oficial, que ejecuta un juego de Windows con Wine, así que es normal que haya problemas. Para arreglarlos necesitamos que nos cuentes qué pasó y envíes **Solución de problemas > Informar de un problema…**. Si hasta eso es demasiado, Windows es mucho más fácil y es la opción correcta.

## ¿Sigue sin arreglarse?

- Envía un informe con **Solución de problemas > Informar de un problema…** (en cualquier idioma).
- Pregunta en la [comunidad de Discord](https://discord.gg/y9mxJv2ctT).
- Problemas conocidos y otros informes: [GitHub Issues](https://github.com/SELCORE/silver-palace-launcher/issues).
