<p align="center">
  <img src="../../assets/guia/proyectos.jpg" alt="Una revisión temporal a la izquierda y un proyecto guardado a la derecha" width="100%">
</p>

# 2. Proyectos

[← Empezar](01-empezar.md) · [Índice](README.md) · [Red y mocks →](03-red-y-mocks.md)

Saguru se usa de dos maneras, y no quiere que la primera ensucie la segunda.

## Revisión temporal

Es lo que tienes al elegir una app que no has guardado. Todo funciona, pero:

- Las herramientas empiezan con sus valores por defecto.
- Lo que configures se olvida al cerrar Saguru **o al elegir otra app**.
- Los mocks que crees viven en una carpeta temporal.

Sirve para echar un vistazo a una app sin dejar rastro. La tarjeta del inicio aparece en naranja y la barra muestra
un reloj.

<p align="center">
  <img src="../../assets/guia/pantallas/inicio-revision.jpg" alt="La tarjeta naranja de una revisión temporal" width="820">
</p>

## Proyecto guardado

Si trabajas con una app a diario, guárdala: en el inicio, **Guardar como proyecto**. A partir de ahí:

- Lo que configures para esa app se conserva y vuelve cada vez que la elijas.
- Lo que ya habías preparado en esa revisión se guarda con ella.
- Las demás apps siguen empezando por defecto hasta que las guardes.

La tarjeta pasa a azul, la barra muestra una carpeta y la app lleva una carpeta en la lista.

<p align="center">
  <img src="../../assets/guia/pantallas/inicio-proyecto.jpg" alt="La tarjeta azul de un proyecto guardado, con Compartir, Mostrar en Finder y Dejar de guardar" width="820">
</p>

No hay que cambiar de proyecto a mano: Saguru abre el de la app que eliges.

## Qué se guarda en un proyecto

| Herramienta | Qué se conserva |
|---|---|
| Notificación push | El borrador: título, subtítulo, texto, badge, sonido y datos |
| Deep links | El enlace escrito y los favoritos |
| Ubicación | Las coordenadas escritas |
| Cámara | Las imágenes, la elegida, el encuadre (zoom, giro, inclinación) y el permiso |
| Barra de estado | Hora, señal, datos y batería |
| Datos de la app | Idioma y región para relanzar, y la pestaña abierta |
| Red | Los mocks, sus respuestas y los escenarios |
| Registro | Si muestra las líneas del sistema y si lanza la app intacta |
| Cuadrícula | Paso, columnas, margen, separación y qué muestra |
| Accesibilidad | Si lee los elementos en voz alta |

Lo que no es de ninguna app sigue siendo de Saguru: el idioma de la interfaz, si ya viste la introducción y qué app
tenía elegida cada simulador. Los enlaces **recientes** son solo de la sesión.

## Dónde vive

Un proyecto es una carpeta legible:

```
~/Library/Application Support/Saguru/Ambientes/<identificador de la app>/
├── ambiente.json      lo que guardan las herramientas
├── mocks/             los mocks y los cuerpos de sus respuestas
└── camara/            las imágenes de cámara
```

**Mostrar en Finder** la abre. **Dejar de guardar…** la manda a la Papelera, por si fue un error, y la app vuelve a
ser una revisión temporal.

## Compartir un proyecto

<p align="center">
  <img src="../../assets/guia/compartir.jpg" alt="Un proyecto pasa por una revisión antes de salir de tu Mac" width="100%">
</p>

En la tarjeta del proyecto, **Compartir…** lo empaqueta en un archivo `Nombre.saguru` para otra persona del equipo.

Antes de escribir el archivo, Saguru **revisa lo que lleva**. Un proyecto se llena con el uso real: un mock sale de
una respuesta real del servidor, un favorito es un enlace que de verdad abriste. Puede llevar un token o un correo
sin que nadie lo haya puesto a propósito.

El revisor busca:

- Tokens de sesión (JWT) y de autorización (`Bearer …`).
- Contraseñas y secretos por el nombre del campo (`password`, `client_secret`, `access_token`…).
- Claves privadas y claves de servicios conocidos.
- Cabeceras con credenciales: `Authorization`, `Cookie`, `Set-Cookie`, `X-Api-Key`.
- Números de tarjeta válidos.
- Correos electrónicos y claves de API de Google, que no son secretos pero conviene ver.

Si encuentra algo, te lo enseña con el lugar exacto ("Mock GET …/me · cuerpo") y solo el principio del valor, y
tú decides:

<p align="center">
  <img src="../../assets/guia/pantallas/compartir.jpg" alt="El aviso antes de compartir: cada hallazgo con su lugar y el principio del valor" width="820">
</p>

| Opción | Qué hace |
|---|---|
| **Compartir con tokens de prueba** | Cambia tokens, contraseñas y cookies por un valor fijo, el mismo en todas partes, que no viene de ningún servidor. Donde había un JWT pone uno con forma de JWT. Se hace sobre una copia: tu proyecto no cambia |
| **Compartir tal cual** | Lo empaqueta como está |
| **Cancelar** | No se escribe nada |

Con datos de prueba es normal que viajen tokens. Solo conviene que los que vinieron de un servidor ya hayan
caducado; si no estás seguro, comparte con tokens de prueba.

Los correos se muestran pero no se cambian. La tarjeta de pruebas `4111 1111 1111 1111` y los correos de
`example.com` no se señalan.

## Recibir un proyecto

**Recibir un proyecto…** (en la tarjeta del inicio o en el menú del reloj) abre un archivo `.saguru` y lo instala.
Si ya tienes un proyecto de esa app, Saguru pregunta antes de reemplazarlo y el tuyo va a la Papelera.

Lo recibido se valida: se rechaza si no es un proyecto, o si trae enlaces hacia fuera de su carpeta. **Nada de lo
que trae un proyecto se ejecuta.**

## Tu propia comprobación antes de exportar

Si quieres una regla propia (por ejemplo, impedir que se comparta nada que nombre servidores reales de tu empresa),
escribe un programa en:

```
~/Library/Application Support/Saguru/hooks/pre-export
```

Hazlo ejecutable (`chmod +x`). Saguru lo ejecuta antes de cada exportación con:

| | |
|---|---|
| `$1` | La carpeta del proyecto |
| `$2` | Un JSON con lo que encontró el revisor: `tipo`, `lugar`, `muestra`, `secreto` |
| `SAGURU_APP` | El identificador de la app |
| `SAGURU_FINDINGS` | Cuántos hallazgos hubo |

Si termina con `0`, la exportación sigue. Con cualquier otro código se detiene y lo que imprimió se muestra como
motivo. Hay un ejemplo listo en [`scripts/pre-export.example`](../../scripts/pre-export.example).

El hook vive fuera de los proyectos a propósito: un proyecto viene de otra persona, y nada de lo que traiga se
ejecuta en tu Mac.
