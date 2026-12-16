# Niki Tauri: panel de diagnóstico de voz

## Objetivo

Migrar la ventana de Niki desde Iced a Tauri, manteniendo en Rust la captura de micrófono, Whisper local y la comunicación con Hermes. La primera pantalla es un centro de pruebas que permita identificar por qué falla la voz antes de diseñar la interfaz definitiva de compañera.

## Alcance

- Una ventana Tauri para macOS con interfaz web, sin login.
- Permiso de micrófono declarado en el bundle de macOS y solicitado explícitamente al usuario antes de capturar.
- Selección y nombre del dispositivo de entrada, estado de permiso, medidor de señal actualizado durante la captura y diagnóstico de muestras ausentes o silenciosas.
- Pruebas separadas de captura, transcripción local, conexión a Hermes y síntesis; mostrar errores y tiempos medidos sin simular resultados.
- Mantener el audio en memoria y capturar únicamente cuando el usuario lo active.
- Reutilizar la lógica Rust existente de `app/niki-rust` sin borrar la aplicación anterior hasta verificar la sustituta.
- No iniciar ni detener el backend o frontend durante el desarrollo.

## Criterios de aceptación

1. El bundle solicita permiso de micrófono y comunica claramente si fue denegado o restringido.
2. El dispositivo seleccionado se usa realmente para la captura y el medidor representa muestras recientes; el ruido no se presenta como detección garantizada de voz.
3. Una grabación real puede transcribirse localmente y enviar el texto a Hermes. Qwen3 puede reproducir la respuesta cuando el backend esté disponible.
4. La interfaz informa de las dependencias no disponibles, sin sustituir errores por respuestas ficticias.
5. Pruebas automatizadas cubren los límites de audio y errores, y se realiza una comprobación manual de permisos y captura en macOS antes de darla por funcional.
