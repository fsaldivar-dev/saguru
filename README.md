<p align="center">
  <img src="assets/banner.png" alt="Saguru: superpoderes para el Simulador de iOS" width="100%">
</p>

<p align="center">
  <a href="README.md">Español</a> · <a href="README.en.md">English</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.ja.md">日本語</a>
</p>

<p align="center">
  <b>Mira la red de tu app, dale una cámara, mándale notificaciones y mídela al píxel.</b><br>
  Todo desde un panel pegado al Simulador de iOS. Sin proxy, sin certificados y sin tocar tu proyecto.
</p>

<p align="center">
  Interfaz en español, inglés, chino simplificado y japonés · sigue el idioma de tu sistema
</p>

<p align="center">
  macOS 14+ · Xcode · Licencia MIT · Gratis y abierto
</p>

<p align="center">
  <b><a href="docs/guia/README.md">Guía de usuario</a></b> · <a href="#instalar">Instalar</a> · <a href="#qué-hace">Qué hace</a> · <a href="#límites-conocidos">Límites</a>
</p>

---

**Saguru** (探る, «sondear») es un panel que se acopla a la ventana del Simulador de iOS y un CLI con las mismas
acciones. Reúne en un solo sitio lo que normalmente pide varias herramientas, un proxy con certificados o un
dispositivo real.

<p align="center">
  <img src="assets/red.gif" alt="Saguru se despliega junto al Simulador y captura las peticiones de la app" width="900">
</p>

## Lo más reciente: proyectos, mocks con varias respuestas y compartir

<p align="center">
  <img src="assets/guia/mocks.jpg" alt="Una ruta con varias respuestas" width="900">
</p>

- **Proyectos.** Mirar una app es una revisión temporal: empieza por defecto y no deja rastro. Si trabajas con ella
  a diario, la guardas como proyecto y todo lo que configures para esa app (mocks, enlaces, notificaciones, cámara,
  cuadrícula) se conserva y vuelve al elegirla. Cada app tiene lo suyo; nada es global.
- **Mocks como en un servidor de mocks.** Una ruta con comodines (`/users/:id`, `/catalogo/*`) y varias respuestas:
  por regla (según la query, una cabecera o el cuerpo), una tras otra o al azar. Una respuesta también puede ser la
  red fallando: sin conexión, tiempo agotado o conexión perdida.
- **Escenarios.** «Sin saldo», «servidor caído»: una situación con nombre que recuerda qué mocks están activos y qué
  responde cada ruta, a un clic.
- **Compartir un proyecto.** Un archivo para el resto del equipo. Antes de exportarlo, Saguru te muestra los tokens
  y datos personales que lleva y puede cambiarlos por un token de prueba. Admite un hook propio que puede detener
  la exportación.
- **Permiso de cámara.** Preguntar, Permitir o Nunca, para probar el flujo de permiso denegado en el simulador.
- **La red, sin alterar la app.** Con el agente dentro, la app sigue decidiendo si confía en un servidor, si sigue
  una redirección y qué contraseña da, igual que sin Saguru.

Todo está explicado paso a paso en la **[guía de usuario](docs/guia/README.md)**.

## La cámara de pruebas que mueves con la mano

<p align="center">
  <img src="assets/hero-0.2.jpg" alt="Saguru 0.2: varias imágenes, giroscopio y zoom" width="900">
</p>

Probar un flujo de captura siempre fue lo mismo: imprimir la credencial, sostener el teléfono, inclinarlo, buscar
luz, repetir. Con Saguru lo haces sentado, y en segundos:

- **Un caso por imagen.** Carga la credencial buena, la que no es una credencial y la que salió cortada. Cambias de
  una a otra con un clic (o ⌘1…⌘9) y tu app la recibe al instante, sin relanzar.
- **Un giroscopio sobre la imagen.** El anillo azul la gira, arrastrar por dentro la inclina en perspectiva y el
  centro la mueve. Es lo que haría tu mano con el teléfono, pero repetible.
- **Zoom para acercarte o alejarte**, con botones o pellizcando.
- **Una cámara que se comporta como la de un teléfono.** Tamaño del preset, fotogramas en YUV, giro y espejo de cada
  conexión, y todos los avisos de una foto. Probada con un flujo real de captura de identificaciones.

<p align="center">
  <img src="assets/giroscopio.gif" alt="Se cambia de imagen y se gira e inclina la credencial con el giroscopio; la app lo recibe en vivo" width="900">
</p>

> **La primera vez**, Saguru te recibe con una introducción de cuatro pasos. Y cuando una herramienta necesita
> espacio (la red, el registro, los datos), el botón de ampliar pone a Saguru a pantalla completa con el simulador
> embebido a un lado; al reducir, el simulador vuelve a su sitio.

## Por qué Saguru

- **No toca tu app.** No hay SDK que integrar ni código que añadir. Lo que necesita estar dentro de la app (red y
  cámara) se carga solo cuando Saguru la lanza, y solo en el simulador.
- **Sin proxy ni certificados.** La red se ve desde dentro de la app, así que el HTTPS se lee tal cual, sin instalar
  un certificado raíz ni configurar el sistema.
- **Una cámara donde no la hay.** El simulador no tiene cámara. Saguru le da una a tu app, con la imagen que tú
  elijas: un QR, un documento, la cámara de tu Mac, tu iPhone o un Android.
- **Vive donde trabajas.** Un botón `»` junto al Simulador. Lo despliegas cuando lo necesitas y lo pliegas cuando no.
- **También es un CLI.** Las acciones sirven para scripts y para integración continua.

## Instalar

```bash
git clone https://github.com/fsaldivar-dev/saguru.git
cd saguru
scripts/build.sh --install
saguru
```

Crea `build/Saguru.app` y enlaza el comando `saguru` en `/usr/local/bin` o `~/.local/bin`. Requiere macOS 14 o
posterior y Xcode. Al abrirlo aparece un `»` junto al Simulador; no tiene icono en el Dock y se cierra con
`saguru quit` o desde el menú `…` del panel.

## Qué hace

### Red: mira y sustituye lo que tu app le pide al servidor

Cada petición con su método, estado, tiempo y tamaño. Petición y respuesta lado a lado, con cabeceras, parámetros
y cuerpo: JSON coloreado y con números de línea, texto, imágenes y binarios. Vista del mensaje HTTP crudo, filtro de
líneas y «Copiar cURL».

Con la app capturada, sigue decidiendo ella si confía en un servidor, si sigue una redirección y qué contraseña da:
el certificate pinning y los certificados de staging se comportan igual que sin Saguru.

Con **Crear mock**, una petición capturada se convierte en una ruta con su respuesta; con **Nuevo mock** la escribes
desde cero. Una ruta puede tener varias respuestas (cada una con su estado, cabeceras, cuerpo, espera y una regla
opcional) o fallar como falla la red, y un **escenario** recuerda una situación completa. Se aplica en la siguiente
petición, sin relanzar. Más en [Red y mocks](docs/guia/03-red-y-mocks.md).

<p align="center">
  <img src="assets/guia/pantallas/mocks.jpg" alt="Una ruta con dos respuestas, «disponible» y «agotado»" width="900">
</p>

### Registro: la consola que pierdes fuera de Xcode

Lanza la app desde Saguru y verás lo que imprime (`print`, `NSLog`) y los errores que el sistema registra para
ella, con filtro y copia. Si la app se cierra, Saguru busca el informe que macOS escribe, y te enseña el tipo de
fallo, el mensaje (`Fatal error: …`, la excepción sin atrapar) y la pila, con tu código destacado. Sin abrir Xcode
ni la app Consola.

### Cámara: lo que el simulador no tiene

Elige una imagen, la cámara de tu Mac, un iPhone o un Android por USB, y tu app la ve como si fuera su cámara: visor
en vivo, fotogramas para Vision y OCR, lectura de QR, foto, cámara frontal y trasera, y la pantalla de cámara del
sistema. Cambiar de fuente no requiere relanzar la app. Saguru encuadra la imagen al tamaño que pide tu app, rellenando el cuadro o
mostrándola completa.

Prepara un caso por imagen (una identificación, algo que no lo es, una recortada) y cambia de una a otra con un
clic o con ⌘1…⌘9 mientras la app sigue abierta. Sobre la imagen hay un giroscopio, como el de un editor 3D: el
anillo azul la gira, arrastrar por dentro la inclina en perspectiva y el centro la mueve; abajo tienes el zoom.
Todo eso también se aplica a las cámaras en vivo.

<p align="center">
  <img src="assets/giroscopio.gif" alt="Varias imágenes y un giroscopio para girar e inclinar lo que ve la app" width="820">
</p>

**iPhone por cable, sin wifi ni iCloud.** La Cámara de Continuidad de Apple exige la misma cuenta de iCloud en el
iPhone y en la Mac. Saguru evita esa cuenta usando la pantalla del iPhone: conecta el cable, pulsa «Confiar» y abre
la app Cámara en el teléfono. En el panel aparece «Pantalla de (tu iPhone)»: Saguru recibe la pantalla como lo hace
QuickTime y recorta el visor, sin los botones. Sin instalar nada: es lo más parecido a lo de Android que iOS
permite, porque un iPhone no deja ejecutar nada que no sea una app instalada.

Si conectas una cámara, un iPhone o un Android con la herramienta abierta, aparece sola en la lista, marcada como nueva; si al Android le falta aceptar la depuración USB, Saguru te lo dice ahí mismo.

<p align="center">
  <img src="assets/camara.gif" alt="La app del simulador recibe una cámara, lee un QR y toma una foto" width="820">
</p>

De paso, Saguru hace que Vision lea códigos de barras en el simulador, donde por defecto no devuelve nada.

### Todo lo demás, en el mismo panel

<p align="center">
  <img src="assets/recorrido.gif" alt="Recorrido por notificaciones, galería, ubicación, apariencia, barra de estado y accesibilidad" width="820">
</p>

| | Herramienta | Qué hace |
|---|---|---|
| Inyectar | **Notificación push** | Título, subtítulo, texto, badge, sonido y datos propios, con vista previa del aviso y el payload en vivo. Vista JSON para editarlo o abrir un `.apns`. Avisa antes de enviar si la app no tiene permiso |
| | **Galería** | Las fotos y videos del simulador: añadir (botón o arrastrando), seleccionar varias, exportar a Finder y eliminar |
| | **Deep links** | Abre URLs y deep links. Muestra los esquemas y dominios que declara la app, y guarda favoritos e historial por app |
| | **Ubicación** | Un mapa donde eliges el punto con un clic, buscador de lugares y coordenadas editables |
| | **Permisos** | Los permisos que la app declara y su estado real, en una cuadrícula: Preguntar, Limitado, Permitir o Nunca. Incluye el de la cámara de Saguru, para probar el permiso denegado |
| Dispositivo | **Apariencia** | Claro u oscuro, y «Comparar»: las dos apariencias a la vez con un tirador para deslizar |
| | **Barra de estado** | Hora, Wi‑Fi, red celular, tipo de datos y batería, con vista previa. «Valores de catálogo» pone 9:41 y todo lleno |
| | **Accesibilidad** | Navegador en el orden de VoiceOver, árbol de elementos con identificadores, auditoría con puntuación y ajustes (texto, contraste, movimiento, animaciones lentas…) |
| | **Datos de la app** | User Defaults editables, bases SQLite (Core Data, SwiftData) con consultas, archivos del contenedor, borrar datos y reiniciar en otro idioma |
| Diseño | **Cuadrícula** | Rejilla y columnas de maquetación, con medidas por jerarquía como en una herramienta de diseño |
| | **Reglas** | Coordenadas del cursor y guías para medir distancias, sin estorbar a la app |
| | **Colores** | La paleta de la pantalla, los colores con nombre del catálogo de la app y un cuentagotas. Un clic copia el `Color` de SwiftUI |

<p align="center">
  <img src="assets/datos-diseno.gif" alt="Archivos de la app, cuadrícula y paleta de colores" width="820">
</p>

### Proyectos: lo que configuras es de la app, y solo se guarda si quieres

<p align="center">
  <img src="assets/guia/proyectos.jpg" alt="Una revisión temporal y un proyecto guardado" width="820">
</p>

Una app que solo miras es una **revisión temporal**: todo empieza por defecto y se olvida al cerrar o al elegir
otra. Una app con la que trabajas se guarda como **proyecto**, y entonces sus mocks, enlaces, notificaciones,
imágenes de cámara, barra de estado y cuadrícula se conservan en una carpeta legible. El inicio dice en cuál de los
dos casos estás.

Un proyecto se **comparte** como un archivo `.saguru`. Antes de escribirlo, Saguru revisa si lleva tokens,
contraseñas, cookies o correos, te los enseña y te deja compartir tal cual o con tokens de prueba. Un hook
`pre-export` propio puede añadir tus reglas. Más en [Proyectos](docs/guia/02-proyectos.md).

### Un inicio que te dice qué app tienes delante

El panel se abre en el inicio: ahí eliges la app sobre la que actúa todo (con buscador, y se recuerda por simulador),
ves si es una revisión temporal o un proyecto guardado,
y ves su ficha: versión, **número de compilación**, iOS mínimo, cuándo se compiló, SDK, tamaño y esquemas de URL. Si
falta el permiso de Accesibilidad, lo pide ahí mismo y explica para qué sirve.

<p align="center">
  <img src="assets/inicio.png" alt="Inicio de Saguru con la ficha de la app" width="820">
</p>

## El CLI

Las mismas acciones, para la terminal y para scripts:

```bash
saguru devices
saguru apps
saguru push com.miempresa.miapp -t "Pedido en camino" -b "Llega en 10 minutos"
saguru push com.miempresa.miapp --payload payload.json
saguru media foto.jpg video.mp4
saguru url miapp://perfil/42
saguru location 19.4326 -99.1332        # o: saguru location clear
saguru privacy grant photos com.miempresa.miapp
saguru appearance toggle
saguru statusbar clean                  # o: reset
saguru textsize accessibility-large     # o: increment / decrement
saguru contrast on
saguru data open com.miempresa.miapp
saguru data erase com.miempresa.miapp --yes
saguru defaults com.miempresa.miapp
saguru defaults com.miempresa.miapp onboardingVisto true --type bool
saguru defaults com.miempresa.miapp onboardingVisto --delete
saguru relaunch com.miempresa.miapp --lang en --region US
saguru query com.miempresa.miapp "SELECT * FROM ZUSUARIO LIMIT 10" --db default.store
```

Con varios simuladores arrancados hay que elegir uno con `-d "iPhone 17"` (nombre o UDID); Saguru no adivina.

`push` comprueba que la app esté instalada y avisa si iOS no va a mostrar la notificación porque la app no tiene
permiso de notificaciones (denegado, o nunca lo pidió). `--payload` acepta cualquier JSON de APNs: subtítulo,
sonido, `thread-id`, datos propios.

## Cómo funciona

- Las acciones pasan por `xcrun simctl` (`Simctl.swift`); no se usan frameworks privados.
- La galería lee la fototeca del simulador directamente de sus archivos en esta Mac (solo lectura), y los permisos
  de notificaciones, del archivo donde iOS los guarda.
- El panel localiza la ventana del Simulador con la lista pública de ventanas del sistema y se coloca a su lado.
- La capa de diseño usa la API de Accesibilidad para leer el rectángulo de la pantalla del dispositivo.
- Red y cámara necesitan que la app arranque con el agente dentro, así que comparten un único lanzamiento: lo
  pida la herramienta que lo pida, la app sale con la red vigilada y con la cámara si se le dio alguna vez. Activar
  una no quita la otra, ni tampoco «Reiniciar» desde Datos. Saguru vigila ese proceso: si la app se cierra o se
  lanza desde Xcode o la pantalla de inicio, lo avisa en la herramienta en vez de seguir diciendo que captura.
- La cámara usa el mismo agente (`agent/SaguruCamera.m`): dentro de la app sustituye a la cámara que falta, y recibe
  los fotogramas de Saguru por un archivo que ambos mapean en memoria. `experiments/camera/app.m` y `experiments/network/app.m` son las apps
  mínimas con las que se probó cada caso y se grabaron las demostraciones de este README.
- El monitor de red relanza la app con una pequeña biblioteca dentro (`agent/SaguruAgent.m`, cargada con
  `DYLD_INSERT_LIBRARIES`; nada se añade a tu proyecto). Esa biblioteca ve las peticiones de `URLSession`, las
  escribe en una carpeta temporal que Saguru lee, y responde con los mocks activos. Cada petición la lleva una
  sesión configurada como la de la app, y lo que la red pregunta por el camino (confianza, contraseña, redirección)
  se le pasa a la app para que conteste ella.
- Un proyecto es una carpeta en `~/Library/Application Support/Saguru/Ambientes/<bundle id>/`: un `ambiente.json`
  con lo que guardan las herramientas, los mocks al lado y las imágenes de cámara. Una revisión temporal vive en
  memoria y en la carpeta temporal.


Las herramientas de diseño y el inspector necesitan el permiso de **Accesibilidad** de macOS: es la única forma de
saber dónde está la pantalla del dispositivo dentro de la ventana del Simulador. El resto no pide ningún permiso,
salvo el de cámara si eliges la de tu Mac como fuente.

## Límites conocidos

Saguru prefiere decir lo que no hace. Lo mismo aparece dentro de cada herramienta donde importa.

**¿Tu app choca con alguno de estos límites, o encontraste uno que no está en la lista?**
[Abre un issue](https://github.com/fsaldivar-dev/saguru/issues/new) y cuéntanos qué app o qué API usa y qué esperabas; si es de cámara, pega las líneas
`Saguru camera:` del registro. Con eso decidimos qué ampliar primero.

<details>
<summary>Ver la lista completa</summary>

- La cuadrícula combina dos fuentes: los elementos que la app expone a accesibilidad y los contenedores que detecta
  por su fondo en una captura. Un contenedor sin fondo propio (un simple `VStack`) no se ve, y los bordes detectados
  tienen medio punto de margen de error.
- Los nombres de color salen del catálogo de recursos compilado. Los colores definidos en código no conservan nombre.

- Las bases de datos se abren en solo lectura: se consultan, no se modifican. Los cambios en User Defaults los lee
  la app la próxima vez que arranca.

- La hora de la barra de estado debe ir como `9:41`; el simulador rechaza otros formatos y, curiosamente, las horas
  en punto (`12:00`).

- Eliminar fotos reconstruye la fototeca: el simulador no permite borrar una foto suelta, así que Saguru la vacía y
  vuelve a añadir todo lo que no elegiste (también las fotos ocultas, que vuelven como visibles). Se pierden los
  álbumes, favoritos, ediciones y el video de las Live Photos, y Fotos vuelve a mostrar su pantalla de bienvenida.

- El radio de las esquinas de la capa de diseño es aproximado.
- El inspector de accesibilidad lee el árbol que el Simulador expone a macOS, así que necesita el permiso de
  Accesibilidad y que la ventana del Simulador esté en el escritorio actual. VoiceOver no se enciende: el orden y lo
  que «se leería» se deducen del árbol. El contraste de la auditoría es una estimación sobre una captura.
- Los ajustes de accesibilidad que `simctl` no cubre se escriben en las preferencias del simulador. Falta la
  escala de grises: no se pudo confirmar que surta efecto.
- Saguru pide el permiso de Accesibilidad en el inicio del panel si no lo tiene; macOS lo aplica tras relanzar. `scripts/build.sh`
  firma con tu certificado «Apple Development» si existe, y así el permiso sobrevive a las recompilaciones; sin
  certificado la firma es local y macOS lo vuelve a pedir tras cada build.
- El monitor de red solo ve lo que pasa por `URLSession` (también Alamofire y similares). No ve gRPC (Firestore),
  WebSockets, `WKWebView` ni sockets propios. Solo captura si Saguru lanzó la app: al lanzarla desde Xcode hay que
  volver a pulsar Capturar. De cada cuerpo se guardan como mucho 8 MB. Las subidas por archivo o stream largo no se
  han probado. La regla de una respuesta es «contiene un texto»; no hay expresiones regulares ni plantillas con
  datos dinámicos.
- La alerta de permiso de cámara la dibuja Saguru, no iOS: se parece, pero no es idéntica. Tomar una foto con el
  permiso denegado a media sesión todavía no falla.
- El revisor que actúa antes de compartir un proyecto avisa de lo que reconoce (tokens, contraseñas, cookies,
  tarjetas, correos); no garantiza que no quede nada sensible.
- La cámara cubre las apps que la manejan con `AVCaptureSession` (cámara trasera y frontal, que muestran la misma
  fuente) y `UIImagePickerController` con la cámara como origen, cuya pantalla se sustituye por una sencilla con la
  imagen en vivo, disparador y cancelar. Los fotogramas llegan como en un teléfono: en el tamaño del preset de la
  sesión (4K se entrega a 1080p), acostados salvo que la app gire la conexión, en el formato de píxel que pida (YUV
  por defecto) y con la frontal espejada en el visor. No están cubiertos el escáner de documentos de VisionKit ni
  `DataScanner`: una app que abra el escáner de documentos con la cámara activa se cierra. El aviso de códigos de
  iOS (`AVCaptureMetadataOutput`) solo entrega QR. No hay video grabado (pedirlo termina la grabación con un error, sin cerrar la app) ni profundidad; el micrófono no se toca; zoom, linterna, enfoque y
  exposición se aceptan y se recuerdan, pero no cambian la imagen. Los cambios de enfoque o exposición no se
  notifican a quien los observe. Se ha probado con apps de prueba y con un flujo real de captura de
  identificaciones, usando una credencial ficticia; no con todas las formas de usar la cámara.
- `scripts/test-camera.sh` pasa el agente de cámara por dieciséis formas de usar una cámara (montar y desmontar,
  cambiar de frontal a trasera, fotos con las tres generaciones de API, códigos, sesiones cableadas a mano, varios
  hilos a la vez…), cada una en su proceso. Si tu app hace algo que no está ahí y falla, ese es el issue que más ayuda.
- La cámara simulada responde con «nada» (nil, cero) a cualquier método de `AVCaptureDevice` y compañía que no
  tenga respuesta propia, en vez de cerrar la app, y lo anota una vez en el registro de la app:
  `Saguru camera: -[AVCaptureDevice …] has no stand-in`. Si tu app se comporta raro con la cámara, busca esas líneas. Un
  Android como fuente necesita `adb`, depuración USB y Android 12 o posterior; usa su cámara trasera. El video lo
  entrega el servidor de scrcpy, que va incluido en Saguru (`vendor/scrcpy`, licencia Apache 2.0). La app solo recibe
  la cámara si Saguru la lanzó.
- Vision en el simulador: las versiones nuevas de algunos detectores no funcionan ahí. Con el agente cargado
  (`agent/SaguruVision.m`), las peticiones de códigos de barras y de caras se pasan a una versión anterior que sí
  funciona; texto, rectángulos y documentos ya funcionaban. Puntos de la cara, personas y clasificación de imágenes
  no tienen versión que funcione en el simulador y siguen fallando. La API nueva de Vision en Swift (iOS 18) no se
  ha probado.
- Idiomas: la interfaz está escrita en español y traducida a inglés, chino simplificado y japonés (menú `…` ›
  Idioma). Las traducciones no las ha revisado un hablante nativo. Los mensajes del CLI y lo que escribe el agente
  en el registro de la app siguen en español o inglés. Un texto sin traducción se muestra en español.
- Fuera de alcance por ahora: captura de pantalla o video (ya lo hace el Simulador).


</details>

## Licencia

[MIT](LICENSE). Incluye el servidor de [scrcpy](https://github.com/Genymobile/scrcpy), con licencia Apache 2.0
(`vendor/scrcpy`), para usar un Android como cámara.

**Marcas.** Saguru es un proyecto independiente: no está afiliado a Apple ni a Google, ni cuenta con su respaldo.
iPhone, iOS, Xcode y Mac son marcas de Apple Inc.; Android y Pixel son marcas de Google LLC. Se nombran solo para
describir con qué funciona Saguru. La credencial que aparece en las demostraciones es inventada.

**Tus datos.** Saguru no envía nada a ningún servidor. El monitor de red guarda en la carpeta temporal de tu Mac lo
que captura (cabeceras y cuerpos, con los tokens que lleven), y los proyectos en
`~/Library/Application Support/Saguru`. Bórralos si compartes el equipo. Un proyecto solo sale de tu Mac cuando tú
lo compartes, y antes Saguru te enseña lo que lleva.
