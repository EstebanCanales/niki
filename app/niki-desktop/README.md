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
- Estado del backend y del modelo arriba; si falta la clave, la pide.
- Atajos: Enter envía, Shift+Enter salto de línea, Esc detiene, Cmd+N conversación nueva.

Todavía no: la captura de micrófono y Whisper local siguen en `../niki-rust`.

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
node --test ui/speech.test.mjs
cd src-tauri && cargo test
```
