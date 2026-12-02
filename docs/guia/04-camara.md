<p align="center">
  <img src="../../assets/guia/camara.jpg" alt="Una credencial inclinada con el giroscopio frente al simulador" width="100%">
</p>

# 4. Cámara

[← Red y mocks](03-red-y-mocks.md) · [Índice](README.md) · [Inyectar →](05-inyectar.md)

El simulador no tiene cámara. Saguru le da una a tu app, con la imagen que tú elijas.

## En un minuto

Lo que necesitas: tu app instalada en el simulador y una imagen de lo que la cámara debería ver (una credencial,
un código QR, un ticket). En las capturas la app se llama *Captura* y lee una credencial de ejemplo.

### 1. Prepara la cámara

Elige tu app en el inicio de Saguru y abre **Cámara** (el icono de la cámara en la barra).

<p align="center">
  <img src="../../assets/guia/pantallas/camara-1-preparar.jpg" alt="La herramienta Cámara antes de darle la cámara a la app, con los tres pasos numerados" width="820">
</p>

1. **Añade tus imágenes.** Arrástralas al panel o pulsa **Añadir**. Cada una es un caso de prueba: aquí, la
   credencial buena, algo que no es una credencial y una recortada.
2. **Elige la fuente.** *Imagen* es la que acabas de añadir. Debajo aparecen las cámaras que Saguru encuentra:
   la del Mac, un iPhone, un Android. Están en [Otras fuentes](#otras-fuentes).
3. **Pulsa «Dar la cámara a (tu app)».** Saguru relanza la app con la cámara dentro. Es la única vez que hace
   falta relanzar.

### 2. Comprueba que la app la ve

Abre en tu app la pantalla que usa la cámara. Verá lo mismo que la vista previa del panel, y el panel lo confirma
en verde: **(tu app) ve esta cámara**.

<p align="center">
  <img src="../../assets/guia/pantallas/camara-2-dada.jpg" alt="La app muestra la credencial que está en la vista previa del panel, y el panel dice que la app ve esta cámara" width="820">
</p>

Para tu app es una cámara de verdad: encuentra una trasera y una frontal, recibe fotogramas, toma fotos y lee
texto y códigos.

- **Cambiar de caso:** un clic en otra imagen, o ⌘1…⌘9. La app sigue abierta y recibe la nueva al instante.
- **Relanzar** vuelve a lanzar la app con la cámara, para probar desde el arranque.
- **Quitar** se la retira: Saguru relanza la app sin cámara, como en el simulador de siempre.

### 3. Mueve la imagen como moverías el teléfono

Una credencial perfectamente centrada no prueba mucho. Sobre la vista previa hay un giroscopio, como el de un
editor 3D, para ponerla torcida, lejos o a medio encuadre:

<p align="center">
  <img src="../../assets/guia/pantallas/camara-3-giroscopio.jpg" alt="La credencial girada e inclinada con el giroscopio; la app la recibe igual" width="820">
</p>

1. El **anillo azul** gira la imagen. Arrastra su tirador.
2. **Arrastrar por dentro** de la esfera la inclina en perspectiva, como al ladear el teléfono.
3. El **centro** la mueve. No se puede sacar del todo del encuadre: el centro de la imagen siempre queda a la
   vista.

Debajo de la vista previa está el **zoom**, con botones o pellizcando en el trackpad, y el botón de restablecer.

**Encuadre:** *Rellenar* recorta la imagen para llenar el cuadro; *Completa* la muestra entera, con bandas negras
si hace falta.

El encuadre es de la app: en un [proyecto guardado](02-proyectos.md) vuelve como lo dejaste, con sus imágenes.

### 4. Prueba el permiso denegado

Como la cámara es de Saguru, su permiso también, y se cambia sin relanzar. Abre **Permisos** (el icono de la mano)
y mira la fila **Cámara**.

Con **Nunca**, la app se queda en negro al momento y recibe lo mismo que en un teléfono donde el usuario dijo que
no:

<p align="center">
  <img src="../../assets/guia/pantallas/permisos-nunca.jpg" alt="Permisos con Cámara en Nunca: la app deja de recibir imagen" width="820">
</p>

Con **Preguntar**, la app vuelve a estar como recién instalada:

<p align="center">
  <img src="../../assets/guia/pantallas/permisos-preguntar.jpg" alt="Permisos con Cámara en Preguntar y el aviso de permiso sobre la app" width="820">
</p>

1. Marca **Preguntar** en la fila Cámara.
2. Cuando la app pide el permiso, sale un aviso como el del sistema, con el texto de uso que declara tu app
   (`NSCameraUsageDescription`). Lo que respondas ahí se refleja en el panel.

| Opción | Lo que ve la app |
|---|---|
| **Permitir** (por defecto) | Autorizada |
| **Nunca** | Denegada: pedir el permiso responde que no, abrir la cámara falla con el error de iOS, y una sesión abierta deja de recibir imagen |
| **Preguntar** | Sin decidir, hasta que respondas el aviso |

Sirve para probar los flujos de «primera vez» y «permiso denegado», que en el simulador normalmente no se pueden
provocar.

## Otras fuentes

| Fuente | Qué necesita |
|---|---|
| **La cámara de tu Mac** | El permiso de cámara de macOS para Saguru |
| **Un iPhone como cámara** | La Cámara de Continuidad de Apple (misma cuenta de iCloud) |
| **La pantalla de un iPhone, por cable** | Conectar el cable, pulsar «Confiar» y abrir la app Cámara en el teléfono. Sin wifi ni iCloud; Saguru recorta el visor |
| **Un Android por USB** | `adb`, depuración USB aceptada y Android 12 o posterior. Usa la cámara trasera |

Se eligen en la lista **Fuente**, igual que una imagen, y se puede cambiar de una a otra con la app abierta.
Si conectas un dispositivo con la herramienta abierta, aparece solo en la lista, marcado como nuevo.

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
