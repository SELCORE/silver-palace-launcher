# Silver Palace Launcher para Mac: preguntas frecuentes

[English](FAQ.en.md) · [한국어](FAQ.ko.md) · [日本語](FAQ.ja.md) · [简体中文](FAQ.zh-Hans.md) · [繁體中文](FAQ.zh-Hant.md) · [ไทย](FAQ.th.md) · [Français](FAQ.fr.md) · [Deutsch](FAQ.de.md) · **Español** · [Русский](FAQ.ru.md) · [Português (Brasil)](FAQ.pt-BR.md) · [Bahasa Indonesia](FAQ.id.md)

Problemas comunes, qué hacer y qué ajuste usar. Los ajustes tienen cinco pestañas: **General**, **Gráficos** y **Juego** para el día a día, **Avanzado** y **Experimental** para solucionar problemas. Si nada de esto ayuda, envía un informe desde el launcher o pregunta en [Discord](https://discord.gg/y9mxJv2ctT).

## Instalación y descarga

### 1. macOS no deja abrir la app la primera vez

Ábrela desde Aplicaciones. La app no está notarizada, así que macOS bloquea el primer inicio: ve a **Ajustes del Sistema > Privacidad y seguridad** y pulsa **Abrir igualmente** una vez.

### 2. La descarga se queda en «Comprobando el instalador oficial»

En algunas redes el servidor oficial no responde. El launcher espera como mucho 45 segundos por intento y luego baja el instalador directo del CDN oficial, así que primero actualiza el launcher. ¿Sigue igual? Descarga tú el instalador de PC desde la web oficial y elígelo con **Juego > Instalar desde el instalador…**.

### 3. Primera instalación: ¿qué pasa cuando se abre el launcher oficial?

En una instalación nueva, el launcher pulsa por ti el botón de descarga del launcher oficial. Si no lo hace (por ejemplo, porque antes sale otra ventana), la ventana del launcher oficial se queda abierta para que lo pulses tú. El progreso sale en la pantalla principal en ambos casos.

### 4. Dice «Descarga detenida» mientras el launcher oficial muestra «Instalando» (p. ej. parado en 44,1 GB)

La descarga terminó y el launcher oficial está descomprimiendo. La carpeta no crece durante ese paso, por eso las versiones antiguas creían que estaba parada. Ahora muestra «Descomprimiendo archivos del juego». No pulses **Reanudar**, solo espera y deja espacio libre suficiente para descomprimir.

### 5. Al instalar en un disco externo, el instalador dice `Storage available: -1B`

Arreglado en Silver Wine sp12. Mira la versión en **Avanzado** > Wine. Deja la carpeta de instalación por defecto `C:\Program Files\SilverPalaceLauncherGlobal`: está en el disco donde están los datos del launcher, así que acaba en el disco externo igualmente.

### 6. Quiero el juego en otro disco

Usa **Juego > Mover a otro disco…**. Mueve los datos del launcher (Wine, el entorno de Windows y el juego) y antes comprueba el espacio libre. Si ese disco se desconecta, el launcher te dice cuál volver a conectar.

### 7. El juego está instalado, pero el launcher quiere descargarlo otra vez (unos 123 GB)

El launcher perdió la pista del juego. Mientras está abierto busca de nuevo cada 30 segundos; para buscar ya, pulsa **Avanzado > Buscar y comprobar el juego > Buscar de nuevo**. Si aun así no lo encuentra, usa **Avanzado > Buscar y comprobar el juego > Elegir ejecutables manualmente**, o **Juego > Importar carpeta del juego…** si la carpeta del juego está en otro sitio. Envía un informe antes de bajar 123 GB otra vez. ([#11](https://github.com/SELCORE/silver-palace-launcher/issues/11))

### 8. ¿Cómo compruebo o reparo los archivos del juego?

El launcher nunca toca los archivos del juego. Descargar, parchear y reparar es cosa del launcher oficial; para verlo pulsa **Mostrar lanzador** en la pantalla principal.

### 9. ¿Puede el launcher descargar por adelantado la próxima actualización?

Todavía no. El launcher oficial de Silver Palace no ha ofrecido predescarga hasta ahora. Cuando lo haga, el launcher se enganchará. Los parches en sí se descargan solos, mira **Avanzado > Inicio del juego y lanzador oficial > Buscar parches del juego automáticamente**.

## Iniciar y cerrar

### 10. Pulsar Jugar no hace nada, y Show Launcher dice «no Qt platform plugin could be initialized»

Al launcher oficial le falta un archivo (d3d9.dll) tras cambiar de motor. Ahora se repone solo al pulsar Jugar. Si sigue pasando, pulsa **Avanzado > Solución de problemas > Reparar el lanzador**. Cierra los procesos de Wine que queden y rehace Wine, el entorno de Windows y los archivos gráficos; los archivos del juego no se tocan.

### 11. La ventana del juego nunca aparece y la memoria no deja de subir

Pasa en macOS 26.2 y anteriores (también 15). Actualizar a macOS 27 lo arregló para todos los que lo probaron. La vigilancia de memoria del launcher (siempre activa) detiene el juego antes de que se coma toda la memoria.

### 12. El juego se congeló, o Wine sigue funcionando después de salir

Pulsa el botón rojo **Forzar salida** de la pantalla principal, o ⌃⌥⌘G desde cualquier sitio (**Forzar salida del juego**). Detiene el juego, el launcher oficial oculto y todos los procesos de Wine que queden de este launcher, incluso si Wine mismo está colgado. Otras apps (CrossOver, Whisky, …) no se tocan. Para hacerlo solo, activa **Avanzado > Solución de problemas > Cerrar automáticamente el juego congelado**: si el juego está delante y no responde durante 30 s, espera un minuto más y lo cierra.

### 13. ¿Puede el juego arrancar en cuanto abro el launcher?

Sí, activa **General > Iniciar el juego al abrir el lanzador**. Para que arranque más rápido deja activado **Avanzado > Inicio del juego y lanzador oficial > Abrir antes el lanzador oficial al abrir este lanzador**: el launcher oficial se inicia oculto, busca actualizaciones y luego descansa sin usar CPU. No hay forma de saltarse el launcher oficial: el juego solo acepta un inicio que venga de él.

### 14. Jugar falla de vez en cuando

**Avanzado > Inicio del juego y lanzador oficial > Reintentar si falla al jugar** vuelve a pulsar hasta tres veces (a los 5, 10 y 20 s).

### 15. La pantalla del juego está negra o parece congelada

Haz clic en la ventana del juego para traerla al frente. Cuando otras ventanas la tapan, el juego deja de dibujar.

### 16. Abrir el User Center muestra un «fatal error» y el juego se cierra

Las páginas web del juego usan un navegador integrado que no puede usar la GPU con Wine. El launcher pone `r.CEFGPUAcceleration=0` en Engine.ini antes de cada inicio, así que solo actualiza. ([#12](https://github.com/SELCORE/silver-palace-launcher/issues/12))

### 17. Modo Juego de macOS

**Avanzado > Inicio del juego y lanzador oficial > Activar el modo de juego de macOS mientras juegas** fuerza el Modo Juego mientras juegas y lo devuelve al terminar. Necesita Xcode instalado (usa gamepolicyctl de Xcode).

## Inicio de sesión y cuentas

### 18. Iniciar sesión termina en «Authentication failed»

El inicio de sesión se abre en tu navegador predeterminado. Con Safari como predeterminado falló a algunos; poner Chrome u otro navegador como predeterminado lo arregló.

### 19. La ventana de inicio de sesión del juego está negra

Es DX11. Pon **Gráficos > Motor gráfico** > DirectX en **Automático** o DX12.

### 20. El inicio de sesión falla con el error -21001, o la página no termina de cargar

El juego no llega a sus servidores de configuración o de inicio de sesión. A los jugadores de Windows también les pasa, así que es la red, no Wine. Comprueba que `login.elementagames.com` abre en tu navegador y prueba otra red (a un jugador le funcionó el punto de acceso del móvil) o una VPN a Singapur o Japón. Si usas un proxy, ponlo en **Avanzado > Variables de entorno > Proxy** como `host:puerto` o `socks5://host:puerto`. Se le pasa al launcher oficial, al juego y a su página de inicio de sesión, pero aún no está confirmado cuáles lo usan de verdad. Déjalo vacío para apagarlo.

### 21. Juego con varias cuentas. ¿Puedo cambiar rápido?

Hay una opción experimental: activa **Experimental > Cuentas > Cambio de cuenta**. Inicia sesión en el juego, ciérralo y pulsa **Guardar sesión actual**. Más tarde elige una cuenta y pulsa **Usar esta**. El estado anterior al cambio se guarda como «anterior». **Lee la advertencia:** copia los archivos de sesión y los valores de registro del juego, y si la empresa lo considera compartir cuenta, te la podrían banear. Las cuentas guardadas se quedan solo en este Mac (nunca van en informes ni exportaciones). Solo puedes cambiar entre cuentas guardadas con el mismo tipo de Wine. Si tras cambiar el juego te pide iniciar sesión de nuevo, hazlo y vuelve a guardar esa cuenta.

## Imagen y gráficos

### 22. ¿Qué motor uso?

**Gráficos > Motor gráfico > Motor**: D3DMetal (por defecto) mueve DX11 y DX12 y tiene MetalFX. DXMT solo mueve DX11 y tiene algunos fallos conocidos. Si D3DMetal 4.0 beta se congela o no arranca, cambia a 3.0 en la misma sección.

### 23. La imagen se ve lavada, demasiado clara y gris

Es la salida HDR del juego. El launcher apaga el HDR antes de cada inicio, así que cierra y vuelve a abrir desde el launcher. ¿Sigue igual? Usa D3DMetal.

### 24. Manchas negras o agujeros en árboles, pelo, columnas

Problema conocido de DXMT. Pon el motor en D3DMetal. ([#10](https://github.com/SELCORE/silver-palace-launcher/issues/10))

### 25. En un monitor 4K el juego renderiza a 8K

Desactiva **Gráficos > Pantalla > Resolución Retina (más nítida pero más exigente)**. Se desactiva solo cuando el escalado de macOS es 1x.

### 26. El juego se congela del todo (cuelgue de GPU), a veces con un aviso «Desactivar Metal 4»

Todos los cuelgues de GPU vistos hasta ahora fueron con Metal 4. Ahora viene apagado; si lo encendiste, apaga **Experimental > Gráficos > Renderizar con Metal 4** o pulsa **Desactivar Metal 4** en el aviso. Si aún se congela en escenas pesadas, apaga también **Gráficos > Motor gráfico > Escalador MetalFX (DLSS)** y baja la niebla volumétrica y la iluminación en el juego.

### 27. Se congela en las cinemáticas, gráficos rotos, o un Mac modesto

Prueba primero **Avanzado > Solución de problemas > Modo para equipos modestos**. Un solo interruptor apaga Metal 4, MetalFX, el trazado de rayos y la generación de fotogramas FSR, baja la memoria gráfica, pone los gráficos del juego en **Silencioso** y elige el Wine ligero si está listo. Al apagarlo vuelve justo lo que tenías.

### 28. ¿Puedo limitar los FPS en DX11?

Sí, **Gráficos > Pantalla > Límite de fotogramas DX11** (30/40/60/90/120 o Automático). Solo funciona con DXMT (y en Wine arm64). Automático divide tu frecuencia de pantalla a partes iguales: 120 Hz → 60, 144 Hz → 72. Va aparte del límite del juego.

### 29. ¿Cómo veo los FPS?

Activa **Gráficos > Pantalla > Metal HUD (muestra FPS y tiempo de GPU)**.

### 30. Las primeras partidas dan muchos tirones

El motor gráfico está creando su caché de shaders. Se pasa tras unas cuantas partidas y sobrevive a reinstalar el launcher y Wine. En **Avanzado > Caché de shaders** puedes hacer **Copia de seguridad** (se guardan dos) y **Restaurar copia** si una actualización de macOS o D3DMetal la borró. **Exportar…** / **Importar…** la llevan a otro Mac; solo se usa si coinciden la generación de GPU y la versión de D3DMetal, el nombre del archivo indica la versión del juego y el chip.

### 31. ¿Trazado de rayos en el juego?

Experimental: **Experimental > Gráficos > Trazado de rayos**. El juego solo muestra la opción en tarjetas NVIDIA de gama alta, así que el launcher le dice al juego que este Mac es una NVIDIA RTX 5090. Es muy pesado y el antitrampas (ACE) podría no verlo bien, así que hay riesgo de baneo. Solo D3DMetal.

### 32. ¿Generación de fotogramas FSR con MetalFX?

Experimental: **Experimental > Gráficos > Generación de fotogramas FSR con MetalFX (experimental)**. MetalFX de Apple crea los fotogramas extra. Necesita el escalador MetalFX activado. El juego usa el archivo del launcher en vez del firmado por AMD, y ACE podría marcarlo: riesgo de baneo.

## Mandos, escritura y sonido

### 33. El mando no se detecta, o los botones van mal

Comprueba en **Avanzado** > Wine que Silver Wine es sp11 o más nuevo y vuelve a conectar el mando. ¿Sigue mal? Activa **Juego > Mando > Compatibilidad de mando (leer con SDL)**, lee el mando solo por SDL. Se aplica desde el siguiente inicio.

### 34. Uso un DualSense pero veo botones de Xbox (Y A X)

Elige PlayStation en **Juego > Mando > Iconos de botones**. Se aplica con el juego cerrado.

### 35. El coreano / japonés / chino sale roto en el chat

Deja activado **Juego > Entrada > Corregir la escritura de texto en el juego (coreano, japonés, chino)**. Si la última letra coreana solo aparece tras pulsar Espacio, pulsa Espacio una vez antes de Intro.

### 36. Quiero que Comando funcione como Ctrl

Activa **Juego > Entrada > Usar la tecla Comando izquierda como Ctrl**.

### 37. Las esquinas activas saltan en pantalla completa / el sonido chasquea o se corta

Las dos cosas están arregladas en Silver Wine sp14 (launcher 0.4.2): las esquinas activas ya no saltan en pantalla completa ([#14](https://github.com/SELCORE/silver-palace-launcher/issues/14)) y los chasquidos cuando el juego abre su ayudante web desaparecieron. Actualiza, el nuevo Wine se pone solo.

## Rendimiento, Wine y ajustes avanzados

### 38. Menos de 16 GB de memoria, y el juego da tirones o se cierra

El juego pide 16 GB o más. Cierra otras apps y prueba **Avanzado** > Wine > **Tipo** > **Equipos modestos**, deja **Avanzado > Gráficos > Reducir la memoria gráfica en Mac de 16 GB** activado, o simplemente activa **Avanzado > Solución de problemas > Modo para equipos modestos**.

### 39. Los ventiladores suenan mucho

Elige **Gráficos > Gráficos del juego > Silencioso** (60 FPS, menos calidad) y activa **Usar «Silencioso» con batería**. Deja también **Avanzado > Inicio del juego y lanzador oficial > Cerrar el lanzador oficial cuando aparezca la ventana del juego** activado; si no, el launcher oficial tiene un núcleo de CPU ocupado todo el rato.

### 40. ¿Qué es Wine arm64?

**Experimental > Wine > Wine arm64 (sin Rosetta)** ejecuta Wine y los gráficos sin Rosetta. Necesita macOS 27 o más nuevo. Es experimental: solo se comprobó hasta la ventana del juego, dibuja con otro traductor en lugar de D3DMetal (MetalFX solo si eliges DirectX 11), y aún no se sabe cómo lo ve el antitrampas. Al apagarlo vuelves al Wine normal.

### 41. Variables de entorno propias

**Avanzado > Variables de entorno**: escribe `NOMBRE=valor` separados por espacios y pulsa Intro. Wine, el launcher oficial y el juego las reciben, desde el siguiente inicio. **Añadir un valor sugerido** trae valores listos (Metal HUD, límite DX11 60/30 fps). Los nombres que Wine necesita para arrancar (DYLD_*, WINEPREFIX, PATH, …) están bloqueados. Si el juego deja de arrancar, vacía el campo.

### 42. Reinstalar Wine o apagarlo

**Avanzado** > Wine > **Reinstalar Silver Wine** lo vuelve a bajar. **Herramientas** > **Cerrar todo Wine** detiene todos los procesos de Wine de este launcher, **Carpeta de registros** abre los registros.

### 43. Wine deja procesos después de salir

Pulsa **Forzar salida** (o **Cerrar todo Wine**). Si pasa a menudo, envía un informe.

## Sobre este launcher

### 44. No entiendo nada, arréglalo tú

Sinceramente, entonces juega en un PC con Windows. Esto es un launcher de Mac no oficial, sin soporte oficial, que ejecuta un juego de Windows con Wine, así que a veces algo se va a romper. Para arreglar algo necesitamos que nos cuentes qué pasó y envíes **Avanzado > Solución de problemas > Informar de un problema…**. Si eso es demasiado lío, Windows es mucho más fácil y es la opción correcta.

## ¿Sigue sin arreglarse?

- Activa **Avanzado > Solución de problemas > Registro de diagnóstico (ralentiza el juego)**, reproduce el problema una vez, envía **Avanzado > Solución de problemas > Informar de un problema…** (cualquier idioma vale) y luego vuelve a apagar el registro.
- Pregunta en la [comunidad de Discord](https://discord.gg/y9mxJv2ctT).
- Problemas conocidos y otros informes: [GitHub Issues](https://github.com/SELCORE/silver-palace-launcher/issues).
