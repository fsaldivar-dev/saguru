<p align="center">
  <img src="../../assets/guia/camara.jpg" alt="Una credencial inclinada con el giroscopio frente al simulador" width="100%">
</p>

# 4. Cámara

[← Red y mocks](03-red-y-mocks.md) · [Índice](README.md) · [Inyectar →](05-inyectar.md)

El simulador no tiene cámara. Saguru le da una a tu app, con la imagen que tú elijas.

## Darle la cámara a la app

Abre **Cámara** y pulsa **Dar la cámara a (tu app)**. Saguru relanza la app; a partir de ahí la app encuentra una
cámara trasera y una frontal, y lo que reciben es lo que ves en la vista previa del panel. Cambiar de imagen o de
fuente después no requiere relanzar.

## Un caso por imagen

Arrastra imágenes al panel o pulsa **Añadir**. Cada una es un caso de prueba: la credencial buena, la que no es una
credencial, la recortada. Cambias de una a otra con un clic, o con ⌘1…⌘9, mientras la app sigue abierta.

## Mover la imagen como moverías el teléfono

Sobre la vista previa hay un giroscopio, como el de un editor 3D:

- El **anillo azul** gira la imagen.
- **Arrastrar por dentro** la inclina en perspectiva.
- El **centro** la mueve. No se puede sacar del todo del encuadre: el centro de la imagen siempre queda a la vista.
- Abajo, el **zoom**, con botones o pellizcando, y el botón de restablecer.

**Rellenar** recorta la imagen para llenar el cuadro; **Completa** la muestra entera.

El encuadre es de la app: en un proyecto guardado, vuelve como lo dejaste.

## Otras fuentes

| Fuente | Qué necesita |
|---|---|
| **La cámara de tu Mac** | El permiso de cámara de macOS para Saguru |
| **Un iPhone como cámara** | La Cámara de Continuidad de Apple (misma cuenta de iCloud) |
| **La pantalla de un iPhone, por cable** | Conectar el cable, pulsar «Confiar» y abrir la app Cámara en el teléfono. Sin wifi ni iCloud; Saguru recorta el visor |
| **Un Android por USB** | `adb`, depuración USB aceptada y Android 12 o posterior. Usa la cámara trasera |

Si conectas un dispositivo con la herramienta abierta, aparece solo en la lista, marcado como nuevo.

## El permiso de cámara

Como la cámara es de Saguru, su permiso también. En **Permisos** hay una fila **Cámara**:

| Opción | Lo que ve la app |
|---|---|
| **Permitir** (por defecto) | Autorizada |
| **Nunca** | Denegada: pedir el permiso responde que no, abrir la cámara falla con el error de iOS, y una sesión abierta deja de recibir imagen |
| **Preguntar** | Sin decidir. Cuando la app pide el permiso, sale un aviso como el del sistema, con el texto de uso que declara la app; lo que elijas ahí se refleja en el panel |

El cambio se aplica al momento, sin relanzar. Sirve para probar los flujos de «primera vez» y «permiso denegado»,
que en el simulador normalmente no se pueden provocar.

## Como la de un teléfono

La cámara se comporta como la real en lo que suele importar:

- Los fotogramas llegan en el tamaño del preset de la sesión y en el formato de píxel que pida la app.
- Una sesión solo recibe imagen si está arrancada, tiene la cámara añadida y el permiso concedido. Una app que
  olvida uno de esos pasos se ve en negro aquí, igual que en un dispositivo.
- La frontal sale espejada en el visor, y se respetan el giro y el espejo de cada conexión.
- Lee códigos QR, toma fotos, y `UIImagePickerController` con la cámara como origen muestra una pantalla sencilla.

## Límites

- No están cubiertos el escáner de documentos de VisionKit ni `DataScanner`.
- El aviso de códigos de iOS (`AVCaptureMetadataOutput`) solo entrega QR.
- No hay video grabado ni profundidad. Zoom, linterna, enfoque y exposición se aceptan pero no cambian la imagen.
- La app solo recibe la cámara si Saguru la lanzó.

La lista completa está en el [README](../../README.md#límites-conocidos).
