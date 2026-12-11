# Lanzador de Silver Palace para Mac (no oficial, experimental)

[English](../README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [ไทย](README.th.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · **Español** · [Русский](README.ru.md) · [Português (Brasil)](README.pt-BR.md) · [Bahasa Indonesia](README.id.md)

Un lanzador que ejecuta la versión para PC de Silver Palace en Mac con chip de Apple, usando Wine y D3DMetal (Apple GPTK).
Es un proyecto no oficial, sin relación con Elementa Games, Apple ni CodeWeavers. Cualquier riesgo para tu cuenta del juego es responsabilidad tuya.

## Requisitos

| | |
|---|---|
| Chip | Chip de Apple (M1 o posterior). No es compatible con Mac con Intel |
| macOS | 14 Sonoma o posterior |
| Rosetta 2 | Necesario. En Terminal: `softwareupdate --install-rosetta --agree-to-license` |
| Espacio en disco | 115 GB para el juego (requisito oficial para PC, unos 124 GB según el cálculo de macOS) y alrededor de 1 GB para Wine. El lanzador comprueba el espacio libre antes de descargar el juego |
| Apple GPTK | Recomendado (consulta [D3DMetal](#d3dmetal-apple-gptk) más abajo) |

## Instalación

1. Descarga `SilverPalaceLauncher.dmg` desde [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest).
2. Abre la imagen de disco y arrastra **Silver Palace Launcher** a la carpeta **Aplicaciones**.
3. Ábrelo desde Aplicaciones. La app no está notarizada, así que macOS bloquea la primera apertura: ve a **Ajustes del Sistema > Privacidad y seguridad** y haz clic una vez en **Abrir igualmente**.

## Primeros pasos

La primera vez que lo abres, el lanzador te pregunta el idioma. Puedes elegir entre los 12 idiomas del juego y cambiarlo después en **Configuración > Lanzador**.

El botón grande de abajo a la derecha muestra el siguiente paso. Solo tienes que pulsarlo en orden.

1. **Preparar**: descarga el Wine compilado para Silver Palace (Silver Wine) y crea el entorno de Windows.
2. **Descargar**: descarga el instalador para PC del [sitio oficial](https://silverpalace.elementagames.com), lo ejecuta en Wine para instalar el lanzador oficial y pasa directamente al paso 3. Si ya hay un instalador en la carpeta Descargas, usa ese y el botón muestra **Instalar juego**. Sigue tú mismo los pasos del instalador, incluida la aceptación de los términos.
3. **Descargar juego**: el lanzador oficial descarga el juego (unos 42 GB) en segundo plano, con su ventana oculta. El progreso aparece en la tarjeta de la izquierda.
4. **Jugar**: el lanzador oficial oculto inicia el juego. El juego solo funciona si lo inicia el lanzador oficial, así que este lanzador pulsa por ti su botón de inicio. El inicio de sesión en la cuenta se hace dentro del juego.

Las actualizaciones del juego también las hace el lanzador oficial en segundo plano. Para ver su pantalla, pulsa **Mostrar lanzador**.

## D3DMetal (Apple GPTK)

Silver Palace es un juego de Unreal Engine 5, así que el motor gráfico predeterminado es D3DMetal, compatible con DirectX 12. D3DMetal no se puede redistribuir, por lo que debes descargarlo tú: en [developer.apple.com](https://developer.apple.com/download/all/?q=Evaluation%20environment%20for%20Windows%20games) descarga «Evaluation environment for Windows games» con tu cuenta de Apple y déjalo en la carpeta Descargas; el lanzador lo encuentra y lo importa. Si lo descargas más tarde, impórtalo en **Configuración > Gráficos**. Sin él, el juego se inicia en modo DirectX 11 con DXMT.

## Configuración (⌘,)

- **Juego**: juego y lanzador oficial instalados, análisis de la carpeta del juego, DirectX (automático/DX11/DX12), argumentos del juego
- **Wine**: el Wine en uso, winecfg, terminal de Wine, unidad C
- **Gráficos**: D3DMetal/DXMT, MetalFX, importar D3DMetal, Retina, HUD de Metal, modo de juego de macOS
- **Lanzador**: idioma, qué hacer al terminar el juego, icono en la barra de menús y atajos, tiempo de juego, fondo, actualizaciones
- **Avanzado**: entrada, solución de problemas, antitrampas, carpeta de datos, limpieza, desinstalación

La **compatibilidad con tpshell** de **Avanzado > Antitrampas** está activada de forma predeterminada. Entrega al shell de protección de Tencent sustitutos para dos funciones de ntdll; si el antitrampas lo considera una manipulación, la cuenta podría ser suspendida.

## Funciones útiles

- **Icono en la barra de menús**: estado y tiempo de juego de hoy, Jugar, captura de pantalla, forzar cierre, informar de un problema
- **Atajos**: ⌘⇧9 hace una captura de la ventana del juego (se guarda en Imágenes > Silver Palace), ⌃⌥⌘G fuerza el cierre del juego, el lanzador oficial y Wine
- **Mientras juegas**: la ventana del lanzador baja al Dock y vuelve cuando termina el juego (se puede cambiar)
- **Tiempo de juego**: hoy, los últimos 7 días y el total. Se guarda solo en este Mac
- **Detección de bloqueos**: avisa cuando la ventana del juego no responde durante más de 30 segundos y, si quieres, cierra el juego tras un minuto más
- **Informar de un problema**: crea un informe en inglés con tus datos personales ocultos para enviarlo como issue de GitHub
- **Corrección de escritura**: evita que el coreano, el japonés o el chino que escribes en el juego se descompongan
- **Almacenamiento**: mover la carpeta de datos (Wine, entorno de Windows, juego) a un SSD externo, limpiar o desinstalar

## Actualizaciones del lanzador

Al iniciarse, el lanzador busca una versión nueva; si la hay, muestra las novedades y se actualiza. Comprueba la suma de verificación y la firma del archivo descargado y conserva la versión anterior, que puedes restaurar en **Configuración > Lanzador**.

## Si algo falla

- Si la pantalla del juego está negra o parece congelada, haz clic en la ventana del juego para traerla al frente. Cuando otras ventanas la tapan, el juego deja de dibujar.
- Si sigue sin funcionar, envía un informe desde **Configuración > Avanzado > Informar de un problema…**
- Los detalles técnicos (línea de comandos, compilación, runtime de Wine) están en el [README en inglés](../README.md).
