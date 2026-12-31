# Lanzador de Silver Palace para Mac (no oficial, experimental)

[English](../README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [ไทย](README.th.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · **Español** · [Русский](README.ru.md) · [Português (Brasil)](README.pt-BR.md) · [Bahasa Indonesia](README.id.md)

👉 **[Empieza aquí](START.es.md)** · [Instalar en 4 pasos](START.es.md) · [¿El juego no se abre?](START.es.md#el-juego-no-se-abre) · [FAQ](FAQ.es.md)

Preguntas y problemas: únete a la [comunidad de Discord](https://discord.gg/y9mxJv2ctT).

Un lanzador que ejecuta la versión para PC de Silver Palace en Mac con chip de Apple, usando Wine y D3DMetal (Apple GPTK).
Es un proyecto no oficial, sin relación con Elementa Games, Apple ni CodeWeavers. Cualquier riesgo para tu cuenta del juego es responsabilidad tuya.

## Requisitos

| | |
|---|---|
| Chip | Chip de Apple (M1 o posterior). No es compatible con Mac con Intel |
| macOS | Se recomienda 27. Se ha comprobado que el juego abre en 26.6 o posterior. En macOS 26.2 la ventana del juego nunca aparece y su memoria no deja de crecer ([#6](https://github.com/SELCORE/silver-palace-launcher/issues/6)); el mismo Mac abre el juego tras actualizar a macOS 27. 26.3 a 26.5 no se han probado. El lanzador en sí se abre desde 14 Sonoma y, por debajo de 27, sugiere actualizar una vez antes de jugar |
| Rosetta 2 | Necesario. En Terminal: `softwareupdate --install-rosetta --agree-to-license` |
| Espacio en disco | 115 GB para el juego (requisito oficial para PC, unos 124 GB según el cálculo de macOS) y alrededor de 1 GB para Wine. El lanzador comprueba el espacio libre antes de descargar el juego |
| Apple GPTK | El launcher descarga e instala D3DMetal por ti (consulta [D3DMetal](#d3dmetal-apple-gptk) más abajo) |

### Especificaciones de Mac esperadas (estimaciones)

Son estimaciones, no límites probados. Siguen los informes de la tabla [Compatibilidad de Mac](#compatibilidad-de-mac-informes-recibidos-hasta-ahora) de abajo, que irá sumando cifras en el campo y en combate según lleguen. El juego es un juego de PC para Windows que funciona con Wine y Rosetta 2, así que un Mac necesita más margen que los requisitos oficiales de Windows (mínimo GTX 1060 y 12 GB de RAM, recomendado RTX 3060 y 16 GB).

| | Mínimo (estimación) | Recomendado (estimación) | Probado |
|---|---|---|---|
| Chip | M1 Pro, M2 Pro, M3 o M4 | M3 Max, M4 Pro, M5 Pro o posterior | M5 Pro (GPU de 16 núcleos) |
| Memoria | 16 GB (con 8 GB es muy difícil jugar, un M2 dio entre 1 y 10 FPS según un informe) | 24 GB o más | |
| macOS | 26.6 | 27 o posterior | 27 |
| Espacio libre | 115 GB para el juego + unos 1 GB para Wine | Igual, con margen para parches | |
| Silver Wine | Ligero (unos 56 MB de descarga, unos 1 GB menos en disco; no es más rápido) | Estándar | Ambos |
| Ajustes | Calidad baja, escalador activado, límite de 30 FPS | Calidad alta, DLSS (MetalFX), 60 FPS | Pantalla de título a 3600x2338, calidad alta: 60 FPS a 60 Hz (GPU unos 12 ms por fotograma); 107-120 FPS a 120 Hz con DLSS (MetalFX). El juego usaba unos 2,2-2,8 GB de memoria y 1,5-2,5 núcleos de CPU a 60 FPS |

### Compatibilidad de Mac (informes recibidos hasta ahora)

Lo que jugadores y el desarrollador vieron en sus propios Mac. Una fila por informe; un Mac que no aparece puede funcionar igualmente.

| Mac | Chip | Memoria | macOS | Gráficos | Resultado | Detalles | Fuente |
|---|---|---|---|---|---|---|---|
| MacBook Pro (Mac17,9) | M5 Pro, 16-core GPU | 24 GB | 27.0.1 | DXMT | ✅ Se puede jugar | Partidas del 14/12 medidas con Metal HUD (escenas sin anotar, imágenes limitadas a 60): 50-58 FPS de media; en las partidas más largas el peor segundo fue de 10-36 FPS. La memoria del proceso según Metal HUD llegó a unos 16 GB | desarrollador |
| Mac17,2 | M5 | 16 GB | 27.2.1 | D3DMetal 4.0 beta 4 | ✅ Se puede jugar | El mismo Mac que la fila de 26.2, tras actualizar macOS. Las páginas web del juego (User Center) cerraban el juego en DX11 hasta la v0.3.32 | [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6), [#12](https://github.com/SELCORE/silver-palace-launcher/issues/12) |
| Mac mini | M6 (as reported) | 16 GB | 27.2 | D3DMetal 4.0 beta 4 | ✅ Se puede jugar | Pantalla 4K a escala 1x: 3840x2160 con MetalFX desde la v0.3.21 | [#8](https://github.com/SELCORE/silver-palace-launcher/issues/8) |
| Mac16,9 | M4 Max | 64 GB | 27.2.1, 26.6.2 | DXMT, D3DMetal 3.0 | ⚠️ Se puede jugar, con un problema | La ventana del juego se abre en ambas. El inicio de sesión solo funcionó tras cambiar el navegador predeterminado de Safari a Chrome | [#7](https://github.com/SELCORE/silver-palace-launcher/issues/7) |
| MacBook Pro | M5 Max, 32-core GPU | — | 27.2.1 | D3DMetal 3.0 | ⚠️ Se puede jugar, con un problema | 4K Muy alto con DLSS Calidad: bloqueo de la GPU en una escena de diálogo tras unos 15 minutos. Sin problemas con MetalFX desactivado y niebla e iluminación volumétricas en Medio | Reddit |
| — | M4 Pro | — | 27.2.1 | D3DMetal, DX11 | ⚠️ Se puede jugar, con un problema | La página de inicio de sesión del juego se veía negra en DX11. Sin problemas con DirectX en Automático o DX12 | Discord |
| Mac17,3 | M5 | 16 GB | 26.6.2 | DXMT | ✅ Se puede jugar | La persona jugó y dijo que iba fluido | [#11](https://github.com/SELCORE/silver-palace-launcher/issues/11) |
| MacBook Pro 16" (MacBookPro18,1) | M1 Pro, 16-core GPU | 16 GB | 26.6.2 | D3DMetal 3.0, MetalFX | ✅ Se puede jugar | Ajustes equilibrados, escalado activado, 1728x1117, límite de 60 FPS: unos 30 FPS explorando las primeras zonas (según el informe). Registro del launcher: 51 FPS de media los primeros 5 minutos, 41 FPS después (GPU unos 23 ms por imagen), memoria del juego hasta 12 GB | [#15](https://github.com/SELCORE/silver-palace-launcher/issues/15) |
| Mac17,2 | M5 | 16 GB | 26.2 | DXMT, D3DMetal | ❌ No aparece la ventana del juego | La memoria crece unos 125 MB por segundo y la ventana nunca aparece, con ambos motores | [#5](https://github.com/SELCORE/silver-palace-launcher/issues/5), [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6) |
| Mac16,6 | M4 Max | 36 GB | 15.5 | D3DMetal 3.0 | ❌ No aparece la ventana del juego | La memoria crece unos 100 MB por segundo hasta 27 GB y la ventana nunca aparece | [#9](https://github.com/SELCORE/silver-palace-launcher/issues/9) |

Aún sin informes: macOS 26.3 a 26.5, chips M1 y M2 básicos con 16 GB, y FPS y memoria en el campo y en combate. **Añade tu Mac:** activa **Configuración > Gráficos > Metal HUD**, juega un rato con el juego al frente y luego elige **Informar de un problema > Funciona: compartir los resultados de mi Mac**. El informe incluye tu Mac, macOS y ajustes, y la memoria, la CPU y los FPS de cada minuto de la última partida (los primeros 5 minutos tras abrirse la ventana, normalmente el título y el inicio de sesión, se cuentan aparte). Sin Metal HUD solo incluye memoria y CPU.

## Instalación

1. Descarga `SilverPalaceLauncher.dmg` desde [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest).
2. Abre la imagen de disco y arrastra **Silver Palace Launcher** a la carpeta **Aplicaciones**.
3. Ábrelo desde Aplicaciones. La app no está notarizada, así que macOS bloquea la primera apertura: ve a **Ajustes del Sistema > Privacidad y seguridad** y haz clic una vez en **Abrir igualmente**.

## Primeros pasos

El launcher se abre en el idioma de tu Mac. Puedes elegir otro de los 12 idiomas del juego arriba en la primera pantalla o después en **Configuración > General**, también junto con el idioma de los textos del juego.

Pulsa **Instalar** una vez. El launcher usa los ajustes recomendados para tu Mac y hace seguidos los pasos 1 a 3. Si algo se interrumpe, el botón grande de abajo a la derecha muestra el siguiente paso:

1. **Preparar**: descarga el Wine compilado para Silver Palace (Silver Wine, unos 295 MB) y crea el entorno de Windows.
2. **Descargar**: descarga el instalador de PC del [sitio oficial](https://silverpalace.elementagames.com), lo ejecuta en Wine para instalar el launcher oficial y pasa directamente al paso 3. Sigue tú la ventana del instalador y acepta los términos.
3. **Descargar juego**: el launcher oficial descarga el juego (unos 42 GB) en segundo plano, con la ventana oculta. El progreso aparece en la tarjeta de la izquierda.
4. **Jugar**: el launcher oficial oculto abre el juego. El juego solo arranca si lo abre el launcher oficial, así que este launcher pulsa su botón de inicio por ti. Si el launcher oficial o el juego no aparecen, vuelve a pulsarlo a los 5, 10 y 20 segundos. El inicio de sesión de la cuenta se hace dentro del juego.

Las actualizaciones del juego también las hace el launcher oficial en segundo plano. Para ver su ventana, pulsa **Mostrar lanzador**.

La pantalla principal muestra los **Avisos** y **Notas del parche** oficiales, tu **Tiempo de juego** en este Mac y el **FPS promedio** de la última partida. El fondo es la imagen del launcher oficial y en **Configuración > General** puedes cambiarlo por el vídeo del sitio oficial. La imagen y el vídeo solo se guardan en este Mac.

## D3DMetal (Apple GPTK)

Silver Palace es un juego de Unreal Engine 5 con DX11 y DX12. El motor gráfico por defecto es D3DMetal, del GPTK de Apple, que hace los dos. DXMT solo hace DX11.

- En **Configuración > Gráficos > Obtener D3DMetal…** aceptas la licencia de Apple y el launcher lo descarga e instala: D3DMetal 4 (GPTK 4.0 beta) en macOS 27 y la 3.0 en versiones anteriores. Comprueba la suma de verificación y la firma de Apple antes de instalar.
- Si con la 4.0 beta la imagen se congela o el juego no arranca, cambia a la 3.0 en el mismo sitio.
- También puedes descargar tú mismo "Evaluation environment for Windows games" desde developer.apple.com e importarlo.
- Sin D3DMetal, el juego arranca en modo DX11 con DXMT.

## Configuración (⌘,)

Pestañas de uso diario:

- **General**: idioma, qué pasa al terminar el juego, ventana del launcher e icono de la barra de menús, vídeo de fondo, actualizaciones del launcher y volver atrás, atajos
- **Gráficos**: motor gráfico (D3DMetal/DXMT), DirectX, obtener D3DMetal, MetalFX (DLSS), niveles gráficos del juego (**Silencioso**, **Equilibrado**, **Rendimiento**) con copia de seguridad, silencioso con batería, Retina, Metal HUD, límite de fotogramas DX11, frecuencia del monitor
- **Juego**: juego instalado y launcher oficial, importar una carpeta del juego, carpeta de datos (moverla a un disco externo), limpieza, escritura de texto, mando

Pestañas **Para solucionar problemas** (normalmente no hace falta tocarlas):

- **Avanzado**: Modo para equipos modestos, cerrar automáticamente un juego congelado, registro de diagnóstico, reparar el launcher, informar de un problema, revisión, Wine (estándar/bajos recursos), búsqueda del juego, caché de shaders, variables de entorno y proxy, inicio del juego y launcher oficial, modo Juego de macOS, límite de memoria gráfica en Macs de 16 GB, borrado automático de registros, desinstalar
- **Experimental**: funciones poco probadas o que pueden hacer que te bloqueen la cuenta: compatibilidad tpshell, Metal 4, trazado de rayos, generación de fotogramas FSR con MetalFX, Wine arm64 (sin Rosetta), cambio de cuenta. Actívalas solo si sabes lo que hacen.

## Funciones útiles

- **Icono de la barra de menús**: estado y tiempo de juego de hoy, jugar, captura de pantalla, forzar salida, informar de un problema. Con el icono activado, el launcher se queda en la barra de menús aunque cierres la ventana
- **Atajos** (con el juego delante): ⌘⇧9 captura la ventana del juego (se guarda en Imágenes > Silver Palace), ⌃⌥⌘G fuerza la salida del juego, del launcher oficial y de Wine
- **Mientras juegas**: la ventana del launcher se va al Dock y vuelve cuando termina el juego (se puede cambiar)
- **Tiempo de juego**: hoy, últimos 7 días y total. Solo se guarda en este Mac
- **Niveles gráficos del juego**: solo cambian el límite de fotogramas y la calidad en el archivo de configuración del juego. La configuración anterior se guarda, y tras abrir en "silencioso" con batería, vuelve cuando conectas el Mac a la corriente
- **Detección de bloqueos**: avisa si la ventana del juego lleva más de 30 segundos sin responder y, si quieres, cierra el juego un minuto después
- **Guardián de memoria**: si antes de que aparezca la ventana del juego los procesos de Wine pasan del 70 % de la memoria del Mac (40 % con presión de memoria crítica), guarda un informe de memoria y cierra el juego. Un juego cuya ventana ya apareció nunca se cierra por memoria
- **Gestión del launcher oficial**: mientras la ventana del launcher está abierta, el launcher oficial se inicia oculto por adelantado y se pausa, así el juego arranca antes. Dos minutos después de que aparezca la ventana del juego, se cierra el launcher oficial, que si no ocupa un núcleo de CPU todo el rato (**Avanzado > Inicio del juego y lanzador oficial**)
- **Iconos de botones del mando**: el juego también ve el DualSense como un mando de Xbox. Elige PlayStation en **Juego > Mando** para ver los iconos de PS5
- **Páginas web dentro del juego**: para que el centro de usuario o la ventana de inicio de sesión no cierren el juego, se desactiva la aceleración por GPU de esas páginas en el archivo de configuración del juego (Engine.ini). Los archivos del juego no se tocan
- **Corrección de escritura**: evita que los caracteres coreanos, japoneses y chinos se separen dentro del juego
- **Modo Juego de macOS**: puede quedarse activado mientras juegas (necesita `gamepolicyctl`, que viene con Xcode)
- **Almacenamiento**: mover la carpeta de datos (Wine, entorno de Windows, juego) a un SSD externo, limpiar registros y archivos temporales, o desinstalar todo con o sin el juego

## Silver Wine

El launcher usa un solo Wine, compilado para Silver Palace (fuentes de CrossOver 26.3 + DXMT, con los parches de ACE). Cuando sale una versión nueva, el launcher la cambia en su sitio en cuanto el juego y el launcher oficial están cerrados. En **Avanzado > Wine** puedes elegir entre la versión estándar y la de bajos recursos (descarga más pequeña y menos espacio en disco). El Wine arm64, que funciona sin Rosetta, es una versión de prueba en **Experimental** (macOS 27 o posterior).

## Actualizaciones del lanzador

El launcher busca una versión nueva al abrirse y cada 30 minutos. Si **Configuración > General > Actualizar el lanzador automáticamente** está activado (por defecto), la descarga por adelantado y la instala con la ventana cerrada o al salir. Las actualizaciones pequeñas (0.4.5 → 0.4.6) entran sin aviso y sus cambios están en la [página de versiones](https://github.com/SELCORE/silver-palace-launcher/releases). Con las grandes aparece un aviso con **Actualizar** y **Ver novedades**. Si estás jugando, iniciando el juego o descargando, espera. Comprueba la suma de verificación y la firma del archivo, y guarda la versión anterior para que puedas volver a ella en **Configuración > General**. Las actualizaciones del juego las hace el launcher oficial.

## Si algo falla

- Si la pantalla del juego está negra o parece congelada, haz clic en la ventana del juego para traerla al frente. Si otras ventanas la tapan, el juego deja de dibujar.
- **Avanzado > Revisión > Comprobar todo** revisa Wine, el entorno de Windows, los archivos del juego, el espacio libre, el launcher oficial y la conexión a Internet sin cambiar nada, y muestra un botón para arreglar lo que se pueda.
- Si no basta, prueba **Avanzado > Reparar el lanzador**. Cierra los procesos de Wine que queden y vuelve a dejar bien Wine, el entorno de Windows y los archivos gráficos (sin tocar los archivos del juego).
- Si el juego se congela en las cinemáticas o los gráficos salen rotos, activa **Avanzado > Modo para equipos modestos**.
- Si sigue sin funcionar, envía con **Informar de un problema…** un informe en inglés, sin datos personales, como issue de GitHub. Puedes escribir la descripción en español. Si todo va bien, cuéntanoslo con **Funciona: compartir los resultados de mi Mac**.
- Preguntas frecuentes: [FAQ](FAQ.es.md). Detalles técnicos (línea de comandos, compilación, runtime de Wine): [README en inglés](../README.md).
