# Niki Desktop

La ventana de Niki, en Tauri 2. La interfaz es HTML, CSS y JavaScript sin paso de build
(`ui/`); el lado Rust (`src-tauri/`) solo le dice a la ventana dónde está el backend y
cuál es la clave local.

Lo que hace hoy:

- Chat con respuesta en vivo, markdown, copiar y "leer en voz alta" por mensaje.
- El orbe muestra el estado: pensando, actuando, hablando, esperando tu OK, error.
- Las aprobaciones (de Hermes y del control de la Mac) aparecen arriba como tarjetas con
  Permitir una vez, Permitir en esta sesión y No. Si la ventana no está al frente, avisa
  con una notificación.
- Voz opcional (botón del parlante): cada frase se sintetiza apenas se cierra y suena
  mientras llega el resto, en vez de esperar la respuesta entera.
- Hablarle: mantené presionado el micrófono, o ⌥ Espacio, y soltá para mandar. El audio
  va al backend local (`/voice/transcribe`), que lo transcribe; la ventana no lo guarda.
  En Ajustes podés elegir que el texto quede en la caja en vez de mandarse solo.
- Historial (⌘K): las conversaciones quedan guardadas en la ventana, con buscador. Al
  retomar una, Niki recibe la misma sesión y los mismos mensajes.
- Ajustes (⌘,): modelo principal y proveedor, modo de control de la Mac (preguntar antes
  de lo delicado o solo mirar; queda guardado aunque reinicies), voz, clave local y
  borrar el historial.
- Velocidad: las preguntas simples (charla o conocimiento general, sin tu Mac, tu
  memoria ni internet) las contesta un modelo rápido y se marcan "Respuesta rápida". Si
  el modelo rápido ve que no puede, pasa solo al agente. Se apaga en Ajustes > Velocidad.
  Al pasar el mouse por el tiempo de una respuesta se ve cuánto tardó cada etapa.
  En Ajustes > Velocidad también se elige el modelo rápido de Groq (más calidad o más velocidad). Los pedidos
  de planear, comparar o analizar no van por la ruta rápida: van al agente pensando a fondo.
- Pensar más: cada respuesta tiene un botón que la rehace con el agente completo y
  razonamiento alto. La respuesta nueva queda abajo, marcada "Pensado a fondo".
- Pasos en vivo: mientras el agente trabaja se ve cada paso ("Corriendo un comando ·
  git status"). Al terminar se pliegan en una línea ("Hizo 2 pasos") que se puede abrir.
- Interrumpir: apretar el micrófono (o ⌥ Espacio) mientras Niki habla o responde la
  calla, corta la respuesta y frena al agente. Esc y Detener hacen lo mismo.
- Estado del backend y del modelo arriba; si falta la clave, la pide.
- Atajos: Enter envía, Shift+Enter salto de línea, Esc detiene o cancela, ⌘N conversación
  nueva, ⌘K historial, ⌘, ajustes, ⌥ Espacio (mantener) para hablar.

La primera vez que hables, macOS pide permiso para el micrófono. Si lo negaste, se vuelve
a dar en Ajustes del Sistema > Privacidad y seguridad > Micrófono.

## Correrla

El backend tiene que estar arriba (`cd app/backend && npm run dev`). La primera vez que
arranca crea `app/backend/.niki/api-key`; la ventana la lee de ahí.

```sh
cd app/niki-desktop/src-tauri
cargo run                     # ventana en modo desarrollo
cargo install tauri-cli --version "^2" && cargo tauri build   # .app y .dmg
```

Variables opcionales: `NIKI_BACKEND_URL` (solo se aceptan direcciones locales),
`NIKI_API_KEY`, `NIKI_API_KEY_FILE`.

## Pruebas

```sh
node --test ui/*.test.mjs
cd src-tauri && cargo test
```
