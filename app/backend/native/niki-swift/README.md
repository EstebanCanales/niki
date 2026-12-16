# Hestia para macOS

Compilá el bundle con `./build.sh`. En llamada, Niki muestra subtítulos provisionales en español y acepta **Enviar**, **Mutear** y **Terminar llamada**. El icono de altavoz tachado corta la respuesta audible. La voz usa el reconocimiento en el dispositivo de macOS y, si no entrega texto, prueba Whisper local. Una pausa suficiente envía el borrador. Si el ruido dificulta la detección, usá **Enviar**.

La conversación local usa Dolphin Phi mientras Dolphin 3 no esté instalado. En modo automático elige Dolphin 3 cuando Ollama lo detecta. El icono de chip permite fijar un modelo y el texto aparece conforme llega. Para probar llama.cpp en una instancia que ya esté disponible, indicá `NIKI_AI_URL` y `NIKI_AI_MODEL` en el entorno de lanzamiento. El modelo y la plantilla de chat deben ser compatibles.

Para mostrar el interruptor de Hermes, lanzá el ejecutable con `NIKI_BRIDGE_URL` (el puente NestJS en 127.0.0.1) y `NIKI_BRIDGE_API_KEY` en su entorno. El backend debe tener la misma clave y apuntar al Hermes dedicado de Niki, por defecto en el puerto 8643. Las herramientas disponibles las controla Hermes. Las solicitudes de aprobación se muestran en el turno que las originó. Ollama sigue disponible mediante el interruptor.

## Memoria y contexto

Con Ollama en la Mac, la charla local usa su API nativa (`/api/chat`) y pide la ventana de contexto explícita: 8K para Dolphin 3 y Llama, 2K para Phi. Antes iba por `/v1/chat/completions`, donde Ollama usaba su ventana por defecto y tiraba en silencio los mensajes más viejos. El historial se recorta antes de mandarlo, empezando por lo más reciente y siempre con la pregunta actual. Con otro servidor (`NIKI_AI_URL`, por ejemplo llama.cpp) se sigue usando `/v1`.

La conversación se guarda en `~/Library/Application Support/Niki/conversacion.json` (los últimos 200 mensajes) y sigue ahí al volver a abrir Hestia. Si empezás un mensaje con «recordá que…», «acordate de que…» o «remember that…», lo que sigue queda en `recuerdos.json` y se suma a las instrucciones del modelo local. El menú de voz tiene **Nueva conversación** y **Olvidar lo que te pedí recordar**. Nada de esto sale de la Mac.

Para comparar los modelos locales en charlas de varios turnos, con Ollama abierto, `npm run memoria-local` desde `app/backend`. Con `-- --comparar-ventana` corre también con la ventana vieja de 2K, para ver la diferencia. Las pruebas de esta parte se compilan con `swiftc -parse-as-library tests/LocalMemoryTests.swift LocalChat.swift ChatMemory.swift ChatStream.swift -o /tmp/memoria && /tmp/memoria`.

Para medir la calidad tal como la ve Hestia, con el backend y el Hermes dedicado corriendo, `npm run calidad -- --swift` desde `app/backend`.

## Ajuste local

Prepara tres archivos JSONL nuevos y revisados, `train.jsonl`, `valid.jsonl` y `test.jsonl`, con objetos `{"messages":[{"role":"user","content":"…"},{"role":"assistant","content":"…"}]}`. Usa una carpeta dedicada fuera del repositorio. El script comprueba turnos duplicados entre particiones y solo lee esos tres archivos.

```sh
python3 train.py --data /ruta/a/ejemplos-revisados --validate-only
python3 train.py --data /ruta/a/ejemplos-revisados --model /ruta/a/checkpoint-mlx --output /ruta/a/nuevo-ajuste
```

El segundo comando necesita un entorno MLX-LM con dependencias de entrenamiento y un checkpoint MLX local. Guarda el adaptador, los resultados base y ajustados y las huellas de los conjuntos. El archivo `comparison.json` contiene las respuestas de ambos modelos a los ejemplos reservados y los tiempos hasta el primer texto. Revisá cercanía, precisión, español y afirmaciones sobre herramientas antes de activar un adaptador. `training-draft/` contiene los ejemplos propuestos, pendientes de revisión.

El botón **Entrenar con ejemplos revisados** de Ajustes utiliza `NIKI_TRAIN_PYTHON` (ejecutable Python del entorno MLX), `NIKI_TRAIN_MODEL` y `NIKI_TRAIN_DATA` del entorno de lanzamiento. El adaptador se registra en Application Support y queda disponible para evaluación sin cambiar el modelo en uso.

En este checkout el backend local usa el puerto **8001** para evitar el conflicto con el servicio del puerto 8000. Una vez que lo hayas iniciado por separado, `./open-local.sh` abre la app compilada con la URL y la clave del `.env` del backend. La app lee la configuración local del checkout al abrirse desde macOS. El interruptor de Hermes sigue siendo optativo.

## Voces de salida

El icono de onda en la cabecera del chat permite elegir Daniela (Piper), Serena (Qwen3-TTS) o la voz de macOS. El sintetizador se ejecuta como proceso local sin servidor. Si la voz elegida falla, Niki indica que usó la de macOS. El selector conserva la elección entre sesiones.

En una prueba de la misma frase, Daniela produjo 3,17 s de audio en unos 2,3 s. Serena produjo 4,48 s de audio en 28,2 s contando la carga inicial. Una segunda voz de Qwen, Vivian, produjo 4,56 s de audio en 12,9 s con el modelo ya cargado. Son muestras de esta Mac, no una medición universal ni una evaluación de preferencia. Se guardaron en `.local/voice-samples/`.

## Latencia de voz

La [arquitectura de voz y el benchmark](../../docs/niki-voz-tiempo-real.md) describen cómo comparar el detector original con el cierre temprano experimental. El registro se habilita con `NIKI_VOICE_METRICS_PATH` y conserva tiempos, ruta y resultado de cada turno sin guardar su transcripción ni audio.

El [diagnóstico de Hestia](../../docs/hestia-motor-voz.md) incluye cifras de la ruta PCM, el respaldo ASR y el protocolo de pruebas bilingüe. El bundle conserva el identificador anterior para el flujo de permisos de macOS.

## Búsqueda web

Las consultas públicas se envían por el puente dedicado de Hermes. Probá «Buscá en internet la documentación actual de SpeechAnalyzer». El menú de voz permite apagar la búsqueda. La respuesta muestra enlaces si el modelo devuelve fuentes HTTPS. La conversación cotidiana sigue usando la configuración local por defecto.

El perfil `agent-home/config.yaml` habilita el toolset `web` en el API server dedicado y selecciona DDGS para búsqueda. El paquete `ddgs` debe estar instalado en el mismo entorno Python que ejecuta Hermes. DDGS consulta índices públicos y devuelve enlaces y extractos breves de búsqueda. La lectura del contenido completo de una página depende de un proveedor de extracción adicional.
