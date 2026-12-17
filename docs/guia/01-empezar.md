# 1. Empezar

[← Índice](README.md) · [Proyectos →](02-proyectos.md)

## Instalar

```bash
git clone https://github.com/fsaldivar-dev/saguru.git
cd saguru
scripts/build.sh --install
saguru
```

`scripts/build.sh` crea `build/Saguru.app` y, con `--install`, enlaza el comando `saguru` en `/usr/local/bin` o
`~/.local/bin`. Saguru no tiene icono en el Dock: es un acompañante del Simulador.

## Abrir el panel

1. Arranca un simulador de iOS.
2. Junto a su ventana aparece un botón `»`. Púlsalo y el panel se despliega al lado.
3. Para plegarlo, pulsa `«` arriba a la izquierda.

El panel sigue a la ventana del Simulador cuando la mueves y queda justo debajo de ella, así que la miniatura que el
Simulador muestra al capturar o grabar la pantalla sigue quedando encima.

Desde Xcode 27, los simuladores se abren en **Device Hub** en vez de en el Simulador, y Saguru se acopla a su ventana
compacta. Los dos se turnan el espacio: si amplías Device Hub, Saguru se pliega; si despliegas Saguru, Device Hub vuelve
a su ventana compacta. Para esto último Saguru necesita el permiso de Accesibilidad; sin él, compáctala tú antes de
desplegarlo.

La primera vez, Saguru te recibe con una introducción de cuatro pasos. Puedes volver a verla en el menú `…` ›
**Ver la introducción**.

## Elegir la app

El panel se abre en el inicio. Ahí eliges la app sobre la que actúa todo:

- Busca por nombre o por identificador. **Solo mis apps** oculta las del sistema.
- A la derecha ves su ficha: versión, número de compilación, iOS mínimo, cuándo se compiló, SDK, tamaño y esquemas
  de URL.
- Encima de la ficha, una tarjeta dice si la app es una **revisión temporal** o un **proyecto guardado**. Es la
  decisión más importante del panel; el [capítulo 2](02-proyectos.md) la explica.

Saguru recuerda qué app tenías elegida en cada simulador.

<p align="center">
  <img src="../../assets/guia/pantallas/inicio-revision.jpg" alt="El inicio de Saguru: la lista de apps, la tarjeta de revisión temporal y la ficha de la app" width="820">
</p>

## La barra de herramientas

De izquierda a derecha:

| Grupo | Herramientas |
|---|---|
| App | El icono de la app abre el inicio |
| Inyectar | Notificación push · Galería · Cámara · Deep links · Ubicación · Permisos |
| Dispositivo | Apariencia · Barra de estado · Accesibilidad · Datos de la app · Red · Registro |
| Diseño | Cuadrícula · Reglas · Colores |

A la derecha de la barra:

- **Reloj o carpeta**: recuerda si lo que configuras se olvida (reloj) o se guarda (carpeta azul). Al pulsarlo
  puedes guardar la app como proyecto, compartirla o recibir un proyecto.
- **Ampliar**: pone a Saguru a pantalla completa con el simulador a un lado. Útil para Red, Registro y Datos.
- **`…`**: elegir simulador cuando hay varios, idioma de la interfaz, ver la introducción y salir.

## El permiso de Accesibilidad

Las herramientas de diseño y el inspector necesitan saber dónde está la pantalla del dispositivo dentro de la
ventana del Simulador, y macOS solo lo dice a las apps con permiso de Accesibilidad. Saguru lo pide en el inicio y
explica para qué; macOS lo aplica tras relanzar Saguru. El resto de herramientas no pide ningún permiso, salvo el
de cámara si eliges la de tu Mac como fuente.

## Con varios simuladores

El panel actúa sobre el simulador a cuya ventana está pegado. Si hay varios abiertos, se acopla al que esté al
frente; también puedes elegirlo en el menú `…`.

## Salir

Menú `…` › **Salir de Saguru**, o `saguru quit` en la terminal.
