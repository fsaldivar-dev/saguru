# 6. Dispositivo, datos y registro

[← Inyectar](05-inyectar.md) · [Índice](README.md) · [Diseño →](07-diseno.md)

## Apariencia

Claro u oscuro. **Comparar** muestra las dos apariencias a la vez, con un tirador para deslizar entre ellas; se
actualiza sola cuando la pantalla deja de moverse.

## Barra de estado

Hora, Wi‑Fi, red celular, tipo de datos y batería, con vista previa. **Valores de catálogo** pone 9:41 y todo
lleno, como en las capturas de Apple. El interruptor dice si la barra del simulador está modificada de verdad,
aunque la hayas cambiado antes de relanzar Saguru.

<p align="center">
  <img src="../../assets/guia/pantallas/barra.jpg" alt="La barra de estado con hora, Wi‑Fi, red celular y batería, y su vista previa" width="820">
</p>

La hora debe ir como `9:41`; el simulador rechaza otros formatos y, curiosamente, las horas en punto (`12:00`).

## Accesibilidad

Cuatro partes:

- **Navegador:** recorre la pantalla en el orden de VoiceOver, con los elementos numerados sobre el simulador y,
  si quieres, leídos en voz alta.
- **Árbol:** todos los elementos con su etiqueta, valor, identificador y marco.
- **Auditoría:** señala elementos sin etiqueta, objetivos táctiles menores de 44 pt, contraste bajo (estimado),
  etiquetas e identificadores repetidos, y da una puntuación. El resultado se mantiene mientras la pantalla es la
  misma, aunque algo en ella se mueva.
- **Ajustes:** tamaño del texto, más contraste, animaciones lentas, negrita, reducir movimiento y transparencia,
  invertir, formas de botones y diferenciar sin color.

<p align="center">
  <img src="../../assets/guia/pantallas/a11y.jpg" alt="La auditoría de accesibilidad: una puntuación y los hallazgos, marcados sobre el simulador" width="820">
</p>

Necesita el permiso de Accesibilidad y que la ventana del Simulador esté en el escritorio actual.

## Datos de la app

- **Preferencias:** los User Defaults, con buscador. Se editan textos, números y booleanos, y se pueden añadir y
  borrar claves. La app los lee la próxima vez que arranca.
- **Bases de datos:** las SQLite del contenedor (Core Data, SwiftData), con sus tablas y consultas SQL de solo
  lectura.
- **Archivos:** lo que hay en el contenedor, con su tamaño.
- **Acciones:** abrir el contenedor en Finder, borrar los datos y relanzar la app en otro idioma y región.

<p align="center">
  <img src="../../assets/guia/pantallas/datos.jpg" alt="Las bases de datos de la app: tablas a la izquierda y una consulta SQL con su resultado" width="820">
</p>

## Registro

La consola que pierdes fuera de Xcode. Pulsa **Lanzar con registro** y verás lo que la app imprime (`print`,
`NSLog`) y los errores que el sistema registra para ella.

<p align="center">
  <img src="../../assets/guia/pantallas/registro.jpg" alt="El registro de la app, con los errores del sistema en rojo" width="820">
</p>

- **Filtrar**, **Copiar** y **Limpiar**.
- **Sistema:** incluye todo lo que el sistema registra para la app, no solo lo que imprime y sus errores. Cuando el
  registro se llena, se descartan primero esas líneas, nunca antes las de tu app.
- **App intacta:** lanza la app sin nada de Saguru dentro, para descartar que un cierre venga de Saguru.

Si la app se cierra, Saguru busca el informe que escribe macOS y te enseña el tipo de fallo, el mensaje
(`Fatal error: …`, la excepción sin atrapar) y la pila, con tu código destacado.

El registro es de su app: con otra app elegida no se muestra, y sigue ahí al volver.
