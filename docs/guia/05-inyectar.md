# 5. Inyectar

[← Cámara](04-camara.md) · [Índice](README.md) · [Dispositivo, datos y registro →](06-dispositivo-datos-registro.md)

Las herramientas del primer grupo le dan a la app lo que normalmente llega de fuera.

## Notificación push

Escribe título, subtítulo, texto, badge, sonido y los datos propios que quieras. A la derecha ves el aviso tal como
saldrá y el payload que se envía.

<p align="center">
  <img src="../../assets/guia/pantallas/push.jpg" alt="El formulario de una notificación push, con la vista previa del aviso y el payload" width="820">
</p>

- **Vista JSON:** para editar el payload a mano o abrir un archivo `.apns`. Ahí caben los push silenciosos,
  `category`, `thread-id` y lo que el formulario no cubre.
- Saguru avisa antes de enviar si la app no tiene permiso de notificaciones (denegado, o nunca lo pidió): iOS no
  la mostraría.

El permiso de notificaciones solo lo puede pedir la app; Saguru lo muestra pero no lo concede.

## Galería

Las fotos y videos de la fototeca del simulador.

- **Añadir** con el botón o arrastrando archivos al panel (también sobre el botón `»` cuando está plegado).
- **Exportar** la selección a una carpeta, o arrastrar una foto a Finder.
- **Eliminar:** el simulador no deja borrar una foto suelta, así que Saguru vacía la fototeca y vuelve a añadir
  todo lo que no seleccionaste, incluidas las fotos ocultas. Se pierden álbumes, favoritos y ediciones hechos
  dentro del simulador. Si no puede leer la fototeca completa, no borra nada.

## Deep links

Escribe una URL y ábrela en el simulador. Saguru muestra los esquemas y dominios que declara la app, para empezar
por ellos, y guarda **favoritos**. Los últimos enlaces abiertos quedan a mano durante la sesión.

## Ubicación

Elige el punto con un clic en el mapa, busca un lugar o escribe las coordenadas. **Restablecer** quita la ubicación
simulada.

## Permisos

Una cuadrícula con los permisos que la app declara y su estado real: **Preguntar**, **Limitado**, **Permitir** o
**Nunca**. Se aplican al momento; iOS puede cerrar la app al cambiar uno.

<p align="center">
  <img src="../../assets/guia/pantallas/permisos-preguntar.jpg" alt="La cuadrícula de permisos, con Cámara en Preguntar y el aviso sobre la app" width="820">
</p>

- Solo aparecen los permisos que la app declara en su `Info.plist`: iOS no le deja pedir otros.
- **Cámara** lo responde la cámara de Saguru; está explicado en el [capítulo 4](04-camara.md#4-prueba-el-permiso-denegado).
- **Notificaciones** se muestra, pero solo la app puede pedirlo.
- Face ID, seguimiento, Bluetooth, red local, voz, Salud y Casa se listan como declarados: el simulador no ofrece
  forma de cambiarlos.
- **Restablecer todos** los deja en Preguntar.
