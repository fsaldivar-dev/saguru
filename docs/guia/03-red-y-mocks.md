<p align="center">
  <img src="../../assets/guia/mocks.jpg" alt="Una ruta con varias respuestas" width="100%">
</p>

# 3. Red y mocks

[← Proyectos](02-proyectos.md) · [Índice](README.md) · [Cámara →](04-camara.md)

La herramienta **Red** tiene dos pestañas: **Peticiones**, lo que la app le pide al servidor, y **Mocks**, lo que
Saguru contesta en su lugar.

## Capturar

Pulsa **Capturar**. Saguru relanza la app con su agente dentro y, desde ese momento, cada petición aparece en la
lista con su estado, método, servidor, ruta, tipo, tamaño y tiempo.

- **Sin proxy ni certificados.** El agente ve las peticiones desde dentro de la app, así que el HTTPS se lee tal
  cual.
- **La app se comporta igual que sin Saguru.** Si tu app decide si confía en un servidor (certificate pinning, un
  certificado propio de staging), si sigue una redirección o qué contraseña da, lo sigue decidiendo ella.
- **Relanzar** vuelve a lanzar la app y captura desde su arranque. **Limpiar** vacía la lista.
- Si la app se cierra o la lanzas desde Xcode, Saguru avisa de que ya no captura: pulsa Capturar otra vez.

La lista es de la app elegida. Si eliges otra, la de la anterior se guarda aparte y vuelve cuando regreses a ella.

<p align="center">
  <img src="../../assets/guia/pantallas/red.jpg" alt="La lista de peticiones y, abajo, la petición y la respuesta lado a lado" width="820">
</p>

1. Cada petición es una fila. Selecciona una y abajo aparecen, lado a lado, lo que envió la app y lo que
   contestó el servidor.
2. **Crear mock** convierte esa respuesta en un mock que puedes cambiar.

### Leer una petición

Selecciona una y abajo aparecen petición y respuesta lado a lado: cabeceras, parámetros de la query y cuerpo. El
JSON sale coloreado y con números de línea; las imágenes se ven como imágenes. Puedes filtrar líneas, ver el
mensaje HTTP crudo, **Copiar cURL** y guardar el cuerpo.

Arriba, el buscador filtra por URL o método, y los botones por estado: 2xx, 3xx, 4xx, 5xx, Error y Mock.

### Qué ve y qué no

Ve lo que pasa por `URLSession`, que incluye Alamofire y similares. No ve gRPC (Firestore), WebSockets, `WKWebView`
ni sockets propios. De cada cuerpo guarda como mucho 8 MB.

## Mocks

Un mock es **una ruta y las respuestas que puede dar**. Mientras está activo, la app recibe esa respuesta sin pasar
por la red. Se aplica en la siguiente petición, sin relanzar.

### Crear uno

- **Desde una petición capturada:** selecciónala y pulsa **Crear mock**. Se queda con el estado, el cuerpo y las
  cabeceras que le importan a la app; las propias del servidor (caché, trazas) se dejan fuera.
- **Desde cero:** en la pestaña Mocks, **Nuevo mock**. Sirve para una respuesta que el servidor todavía no da.

### La ruta

Arriba del editor:

- **Método:** GET, POST, PUT, PATCH, DELETE o **Cualquiera**.
- **Dirección**, sin la query. Admite comodines:

| Escribes | Contesta a |
|---|---|
| `https://api.tienda.com/saldo` | Esa dirección exacta, lleve la query que lleve |
| `https://api.tienda.com/users/:id` | `/users/42`, `/users/abc`… un tramo cualquiera, pero no `/users/42/pedidos` |
| `https://api.tienda.com/catalogo/*` | Todo lo que empiece así |
| `/salud` | Esa ruta en cualquier servidor |

- **Para qué sirve esta ruta:** una nota opcional que aparece en la lista.

Si dos rutas valen para la misma petición, gana la de dirección exacta.

### Las respuestas

Debajo de la ruta están todas sus respuestas, a la vista. `+` añade otra. Cada una tiene cuatro pestañas:

<p align="center">
  <img src="../../assets/guia/pantallas/mocks.jpg" alt="Una ruta con dos respuestas, «disponible» y «agotado», y la segunda abierta en la pestaña Cuerpo" width="820">
</p>

1. **La ruta:** el método y la dirección que atiende.
2. **Sus respuestas:** aquí «disponible» (200) y «agotado» (404). `+` añade otra; el círculo verde marca la que
   da la ruta.
3. **La respuesta elegida:** su estado, la espera, el nombre y el cuerpo.
4. **El interruptor** activa o apaga el mock sin borrarlo.

| Pestaña | Qué editas |
|---|---|
| **Cuerpo** | El estado (200 OK, 404 Not Found…), la espera en milisegundos, un nombre («pagado», «sin saldo») y el cuerpo. Si el cuerpo es una imagen o un archivo, se muestra y se cambia con **Cambiar archivo…** |
| **Cabeceras** | Nombre y valor de cada una |
| **Regla** | Cuándo se da esta respuesta: si la query, una cabecera o el cuerpo de la petición contiene un texto |
| **Ajustes** | Que esta respuesta sea un fallo de red en vez de una respuesta, y cómo elige la ruta entre las suyas |

Con la respuesta «agotado» puesta como la de la ruta, la siguiente vez que la app pide el producto recibe el 404
y muestra su pantalla de error, sin tocar el servidor:

<p align="center">
  <img src="../../assets/guia/pantallas/mock-funcionando.jpg" alt="La app muestra su pantalla de error porque el mock respondió 404" width="820">
</p>

### Cuál contesta

La ruta elige de una de estas tres formas (pestaña **Ajustes**):

- **Por reglas** (lo normal): contesta la respuesta cuya regla cumple la petición. Si ninguna la cumple, contesta
  la de la ruta, que es la marcada con el círculo verde. Para cambiarla, elige otra y pulsa **Que la ruta dé esta**.
- **Una tras otra:** la primera petición recibe la primera respuesta, la siguiente la segunda, y vuelta a empezar.
  Útil para probar reintentos: falla, falla, funciona.
- **Al azar:** una cualquiera en cada petición.

Ejemplo: `POST /pago` con dos respuestas, «pagado» (200) y «sin saldo» (402) con la regla *el cuerpo contiene
`"monto":999999`*. Los pagos normales reciben 200 y el de ese monto recibe 402.

### Fallos de red

En **Ajustes**, una respuesta puede ser la red fallando: **Sin conexión**, **Tiempo agotado** o **Conexión
perdida**. La app recibe el mismo error que le daría iOS. La espera en milisegundos se aplica antes.

## Escenarios

<p align="center">
  <img src="../../assets/guia/escenarios.jpg" alt="Varios escenarios, uno activo" width="100%">
</p>

Un escenario es una situación con nombre: recuerda **qué mocks están activos y qué respuesta da cada ruta**. Al
elegirlo, todo vuelve a quedar así con un clic.

1. Deja los mocks como quieres: activa los que toca y, en cada ruta, marca la respuesta que debe dar.
2. En la barra de la pestaña Mocks, abre **Escenario** y elige **Guardar cómo están los mocks como escenario…**.
3. Ponle nombre: «sin saldo», «servidor caído», «usuario nuevo».

Mientras un escenario está elegido, activar o apagar un mock, o cambiar la respuesta de una ruta, lo actualiza.
**Ninguno** deja los mocks a mano.

Los mocks y los escenarios se guardan con el proyecto de la app y viajan con él al compartirlo.
