# 8. El CLI

[← Diseño](07-diseno.md) · [Índice](README.md) · [Preguntas frecuentes →](09-preguntas-frecuentes.md)

Las mismas acciones del panel, para la terminal y para scripts. `scripts/build.sh --install` enlaza el comando
`saguru`.

```bash
saguru devices
saguru apps
saguru push com.miempresa.miapp -t "Pedido en camino" -b "Llega en 10 minutos"
saguru push com.miempresa.miapp --payload payload.json
saguru media foto.jpg video.mp4
saguru url miapp://perfil/42
saguru location 19.4326 -99.1332        # o: saguru location clear
saguru privacy grant photos com.miempresa.miapp
saguru appearance toggle
saguru statusbar clean                  # o: reset
saguru textsize accessibility-large     # o: increment / decrement
saguru contrast on
saguru data open com.miempresa.miapp
saguru data erase com.miempresa.miapp --yes
saguru defaults com.miempresa.miapp
saguru defaults com.miempresa.miapp onboardingVisto true --type bool
saguru defaults com.miempresa.miapp onboardingVisto --delete
saguru relaunch com.miempresa.miapp --lang en --region US
saguru query com.miempresa.miapp "SELECT * FROM ZUSUARIO LIMIT 10" --db default.store
saguru quit
```

- Con varios simuladores arrancados hay que elegir uno con `-d "iPhone 17"` (nombre o UDID); Saguru no adivina.
- `push` comprueba que la app esté instalada y avisa si iOS no va a mostrar la notificación por falta de permiso.
  `--payload` acepta cualquier JSON de APNs.
- `saguru help` lista todos los comandos.

La red, la cámara, los mocks y los proyectos son del panel: el CLI no los maneja.

## Las pruebas del proyecto

Si modificas Saguru, estos scripts comprueban lo que más fácil se rompe. Los de simulador necesitan uno arrancado.

| Script | Qué comprueba |
|---|---|
| `scripts/test-camera.sh` | El agente de cámara en dieciséis formas de usar una cámara, incluido el permiso |
| `scripts/test-network.sh` | Que la app decide lo mismo con el agente que sin él, y los mocks: comodines, reglas, fallos, una tras otra |
| `scripts/test-workspace.sh` | Qué guarda un proyecto y qué olvida una revisión |
| `scripts/test-lint.sh` | Qué señala el revisor antes de compartir y la sustitución por tokens de prueba |
| `scripts/test-share.sh` | Empaquetar, recibir, el hook `pre-export` y las imágenes de cámara dentro del proyecto |
