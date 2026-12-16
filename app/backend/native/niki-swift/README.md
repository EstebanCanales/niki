# Niki para macOS

Compilá el bundle con `./build.sh`. En llamada, Niki muestra subtítulos provisionales en español y acepta **Enviar**, **Mutear** y **Terminar llamada**. El icono de altavoz tachado corta la respuesta audible. La voz usa el reconocimiento en el dispositivo de macOS y, si no entrega texto, prueba Whisper local. Una pausa suficiente envía el borrador. Si el ruido dificulta la detección, usá **Enviar**.

La conversación usa Llama 3.2 de 3B en Ollama y va mostrando el texto conforme llega. Para probar llama.cpp en una instancia que ya esté disponible, indicá `NIKI_AI_URL` y `NIKI_AI_MODEL` en el entorno de lanzamiento. El modelo y la plantilla de chat deben ser compatibles.

Para mostrar el interruptor de Hermes, lanzá el ejecutable con `NIKI_BRIDGE_URL` (el puente NestJS en 127.0.0.1) y `NIKI_BRIDGE_API_KEY` en su entorno. El backend debe tener la misma clave y apuntar al Hermes dedicado de Niki, por defecto en el puerto 8643. Las herramientas disponibles las controla Hermes. Las solicitudes de aprobación se muestran en el turno que las originó. Ollama sigue disponible mediante el interruptor.

Con Hermes, mientras el agente trabaja se ven sus pasos en vivo (por ejemplo, "Corriendo un comando · git status"). Al terminar quedan plegados debajo de la respuesta, en "Hizo 2 pasos". Si el turno terminó sin errores, la respuesta lleva la marca **Hecho y verificado**. El icono del cerebro de cada respuesta es **Pensar más**: rehace la respuesta con el agente completo y razonamiento alto, y la nueva queda debajo con la marca **Pensado a fondo**. **Detener** corta la respuesta y también frena a Hermes.

Para probar solo la lista de pasos, sin abrir la app:

```sh
swiftc -parse-as-library tests/AgentStepsTests.swift AgentSteps.swift -o /tmp/agent-steps-tests && /tmp/agent-steps-tests
```

Para medir la calidad tal como la ve Swift, con el backend y el Hermes dedicado corriendo, `npm run calidad -- --swift` desde `app/backend`.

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
