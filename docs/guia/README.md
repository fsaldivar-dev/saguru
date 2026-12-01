<p align="center">
  <img src="../../assets/guia/portada.jpg" alt="Guía de usuario de Saguru" width="100%">
</p>

# Guía de usuario de Saguru

Saguru es un panel que se acopla al Simulador de iOS. Esta guía recorre lo que puedes hacer con él, de principio a
fin. Si solo quieres instalarlo y verlo funcionar, el primer capítulo basta.

| | Capítulo | De qué trata |
|---|---|---|
| 1 | [Empezar](01-empezar.md) | Instalar, abrir el panel, elegir la app y moverte por las herramientas |
| 2 | [Proyectos](02-proyectos.md) | Revisión temporal o proyecto guardado, qué se guarda, compartir y recibir |
| 3 | [Red y mocks](03-red-y-mocks.md) | Ver las peticiones de la app, sustituir respuestas, escenarios |
| 4 | [Cámara](04-camara.md) | Darle una cámara a la app, mover la imagen, permiso de cámara |
| 5 | [Inyectar](05-inyectar.md) | Notificaciones push, galería, deep links, ubicación y permisos |
| 6 | [Dispositivo, datos y registro](06-dispositivo-datos-registro.md) | Apariencia, barra de estado, accesibilidad, datos de la app y la consola |
| 7 | [Diseño](07-diseno.md) | Cuadrícula, reglas y colores sobre la pantalla del simulador |
| 8 | [El CLI](08-cli.md) | Las mismas acciones desde la terminal y en scripts |
| 9 | [Preguntas frecuentes](09-preguntas-frecuentes.md) | Lo que suele fallar y cómo resolverlo |

## Tres ideas que conviene tener claras

**Todo se aplica a una app.** Arriba a la izquierda del panel está la app elegida. Las notificaciones, los permisos,
los datos, la red y la cámara actúan sobre ella, y lo que configuras es suyo: otra app tiene lo suyo.

**Nada se guarda si no lo pides.** Mirar una app es una revisión temporal: empieza con los valores por defecto y se
olvida al cerrar. Si trabajas con esa app a diario, la guardas como proyecto y lo que configures se conserva.

**Saguru no toca tu app.** No hay SDK que integrar. Lo que necesita estar dentro de la app (red y cámara) se carga
solo cuando Saguru la lanza, y solo en el simulador.

## Requisitos

- macOS 14 o posterior y Xcode con un simulador de iOS.
- Para las herramientas de diseño y el inspector, el permiso de Accesibilidad de macOS (Saguru lo pide y explica
  para qué).
- Para usar un Android como cámara, `adb` y Android 12 o posterior.
