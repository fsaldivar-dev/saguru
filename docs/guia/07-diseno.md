# 7. Diseño

[← Dispositivo, datos y registro](06-dispositivo-datos-registro.md) · [Índice](README.md) · [El CLI →](08-cli.md)

Tres herramientas que se dibujan sobre la pantalla del simulador sin estorbar a la app. Necesitan el permiso de
Accesibilidad.

## Cuadrícula

Una rejilla de puntos (2, 4, 8 o 16) y, si quieres, columnas de maquetación con su margen y separación. Con
**elementos** activado, Saguru marca los elementos de la pantalla y sus medidas por jerarquía, como en una
herramienta de diseño, y señala los espacios que no caen en el paso de la rejilla.

<p align="center">
  <img src="../../assets/guia/pantallas/cuadricula.jpg" alt="La cuadrícula sobre la app, con las cajas y medidas de cada elemento, y la lista de elementos en el panel" width="820">
</p>

La cuadrícula es parte del diseño de cada app, así que se guarda con su proyecto.

## Reglas

Muestra las coordenadas del cursor sobre la pantalla del dispositivo. Mantén **Opción** para fijar una guía y medir
la distancia hasta la siguiente.

## Colores

- La **paleta** de la pantalla actual, sacada de una captura real.
- Los **colores con nombre** del catálogo de recursos de la app.
- Un **cuentagotas**.

Un clic copia el `Color` de SwiftUI.

## Límites

- La cuadrícula combina los elementos que la app expone a accesibilidad con los contenedores que detecta por su
  fondo. Un contenedor sin fondo propio no se ve, y los bordes detectados tienen medio punto de margen.
- Los colores definidos en código no conservan nombre.
- El radio de las esquinas es aproximado.
