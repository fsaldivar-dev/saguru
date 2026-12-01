# 9. Preguntas frecuentes

[← El CLI](08-cli.md) · [Índice](README.md)

### No aparece el botón `»`

Saguru se pega a la ventana del Simulador de iOS que esté a la vista. Comprueba que hay un simulador arrancado, que
su ventana está en el escritorio actual y que Saguru está abierto (`saguru` en la terminal).

### El panel quedó detrás de otra ventana

El panel va justo debajo de la ventana del Simulador. Trae el Simulador al frente y el panel viene con él.

### Red dice «Sin capturar» aunque la app está abierta

Solo captura si Saguru lanzó la app. Si la abriste desde Xcode o desde la pantalla de inicio, pulsa **Capturar**.

### Cambié de app y la lista de Red está vacía

Es lo esperado: cada app tiene su lista. Vuelve a la app anterior y ahí sigue la suya.

### Configuré algo y al volver ya no estaba

La app estaba en revisión temporal, que se olvida al cerrar Saguru o al elegir otra app. Guárdala como proyecto en
el inicio. Lo explica el [capítulo 2](02-proyectos.md).

### Mi mock no se aplica

- ¿Está activo su interruptor, y el escenario elegido lo incluye?
- ¿La dirección coincide? Se compara sin la query. `/users/:id` vale por un solo tramo.
- ¿El método es el mismo, o **Cualquiera**?
- Si la ruta tiene varias respuestas, ¿cuál está marcada como la de la ruta, y qué reglas tienen las demás?
- ¿La petición pasa por `URLSession`? Los WebSockets y `WKWebView` no se ven.

### La cámara se ve en negro en la app

- Pulsa **Dar la cámara** si la app no fue lanzada por Saguru.
- Mira en **Permisos** que Cámara no esté en **Nunca**.
- Si solo pasa en tu app, puede ser un fallo real: una sesión sin arrancar o sin la cámara añadida se ve en negro
  aquí igual que en un teléfono.
- Busca en **Registro** las líneas `Saguru camera:`; dicen qué pidió la app que la cámara no cubre.

### Las herramientas de diseño no hacen nada

Falta el permiso de Accesibilidad. Saguru lo pide en el inicio; macOS lo aplica tras relanzar Saguru. Si compilas
tú mismo sin un certificado «Apple Development», macOS lo vuelve a pedir tras cada compilación.

### Voy a compartir un proyecto y me avisa de tokens

Es un aviso, no un bloqueo. Con datos de prueba es normal. Si los tokens vinieron de un servidor real y no sabes si
han caducado, elige **Compartir con tokens de prueba**.

### ¿Saguru envía mis datos a algún sitio?

No. Lo que captura se queda en la carpeta temporal de tu Mac, y los proyectos en
`~/Library/Application Support/Saguru`. Bórralos si compartes el equipo.

### Encontré un límite que no está en la lista

[Abre un issue](https://github.com/fsaldivar-dev/saguru/issues/new) contando qué app o qué API usa y qué esperabas.
Si es de cámara, pega las líneas `Saguru camera:` del registro.
