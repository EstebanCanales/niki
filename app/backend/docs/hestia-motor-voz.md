# Hestia · Motor de conversación en macOS

Esta iteración conserva el shell Swift y el puente de Hermes. Cambia la ruta de audio, expone parciales dentro de la llamada y añade una identidad compartida. El diseño y el banco acústico de la iteración anterior siguen en [Niki · Voz local en tiempo real](niki-voz-tiempo-real.md).

## Auditoría y cambios

| Tramo | Hallazgo | Implementación |
| --- | --- | --- |
| Captura | El tap solicitaba 1.024 muestras sin adaptar la duración a la frecuencia. Cada callback creaba un arreglo y una tarea que llegaba al hilo principal. | Dispositivo en su frecuencia nativa y solicitud de bloques de 20 ms. La entrega real del tap puede diferir. Un anillo SPSC de 16 posiciones, 15 utilizables, copia el primer canal a memoria reservada y señala al consumidor. Se descartan bloques si se llena y se cuenta la pérdida. La entrega a Speech de Apple sigue usando el buffer de origen dentro del tap. |
| ASR | Speech local emitía parciales, pero la llamada no los mostraba. El respaldo crea un proceso Whisper CPU por ventana, con primer intento después de 1,45 s, WAV temporal mono a 16 kHz/PCM16 y remuestreo lineal. | La llamada muestra parciales del reconocedor sin esperar al final. Dos hipótesis consecutivas que coinciden consolidan el prefijo visual y se conserva un sufijo revisable. El texto definitivo puede corregir ambos. Hay selección explícita de español o inglés para Apple y Whisper y una marca del primer parcial. |
| Turno | El temporizador muestrea cada 100 ms y espera 1.250 ms en silencio o hasta la regla especial de ruido estable. El cierre del reconocedor es otra vía de envío. | Con `HESTIA_ADAPTIVE_TURNS=1` se prueban 450 ms ante pregunta o exclamación, 800 ms ante punto, 1.250 ms sin señal clara y 1.700 ms tras conectores y vacilaciones. Sigue usando evidencia de energía y cambios de texto. La variante requiere datos acústicos antes de promoverla. |
| Inferencia | SSE local y Hermes ya emitían texto. El calentamiento de Ollama podía darse fuera de una llamada. Había una selección manual de Hermes. | La llamada ya presenta el texto incremental. La identidad compacta se comparte entre proveedores autorizados. Con Hermes activado y el ajuste «Hermes solo para solicitudes explícitas», se enrutan peticiones de acción detectadas en español o inglés a Hermes y la charla al modelo local. Los turnos no confirmados no pasan al despacho. |
| Síntesis | Piper 1.4.2 y Qwen son procesos persistentes, pero cada petición entrega una frase como WAV en Base64. La síntesis de la siguiente frase esperaba a que terminara la anterior. | Piper precarga los pesos al iniciar la captura, sin sintetizar una frase de prueba. Puede preparar una frase por adelantado mientras se reproduce la anterior. Se valida la coincidencia de idioma y texto antes de usarla. Daniela y Amy son las voces de Piper ya instaladas. Qwen conserva su proceso y recibe el idioma elegido. |
| Salida | El WAV neural iba a disco para abrirlo con AVAudioFile. El reproductor recibe PCM a 48 kHz mono. | Se decodifica PCM16 en memoria, se valida tamaño, formato y alineación, y se usa AVAudioConverter hacia el formato del motor. El microbenchmark incluye el remuestreo de ambas rutas. |
| Interrupción | El usuario podía detener manualmente. La cancelación del puente Swift ya se propaga al cierre SSE y al intento de parar el run de Hermes. | Si llega actividad de voz sostenida y texto nuevo en el modo dúplex, se corta el audio y se cancela la respuesta y la siguiente frase preparada. Los callbacks del reproductor verifican su identificador de reproducción. Solo las frases con reproducción completada se agregan al historial de voz. Una frase cortada a mitad queda fuera del historial. |
| Diagnóstico | Había JSONL de tiempos sin contenido. | Ajustes → Diagnóstico muestra nivel de micrófono, evidencia sobre el umbral, captura, inferencia, reproducción, colas, descartes, RAM residente de Swift y las marcas disponibles. Se actualiza cada 200 ms al habilitarlo. El archivo JSONL sigue siendo optativo. |

Con Voice Processing activo se escucha durante el audio. Si macOS falla al habilitarlo, se conserva el modo que pausa el micrófono al hablar Hestia. `NIKI_ASSUME_HEADPHONES=1` permite probar el dúplex con auriculares en ese modo. La heurística de interrupción combina 55 ms de energía sobre su umbral dinámico y texto nuevo reciente. Aún puede confundir eco con voz. Con Whisper por ventanas, su confirmación tarda más. El worker puede acabar un cálculo ya iniciado tras el corte, que queda descartado. Las duraciones internas se usan para diagnosticar, y las pruebas acústicas miden por separado cuándo se oye o se deja de oír la respuesta.

El ejecutable Swift, los entornos de Python utilizados y whisper-cli son ARM64. El equipo detectado es un Mac15,6 con M3 Pro y 18 GB de memoria y ejecuta macOS 26.5.1. Inferencia en Metal se debe verificar para cada runtime. El ejecutable de Whisper 1.9.4 cargó bibliotecas BLAS, CPU y Metal, pero la selección automática abortó en este entorno con `GGML_ASSERT(buffer) failed`. El respaldo conserva CPU. Eso no permite concluir qué haría una distribución distinta de whisper.cpp o un runtime MLX.

## Concurrencia

```mermaid
flowchart LR
    Mic[Core Audio · tap nativo] --> ASR[Apple Speech · buffers de origen]
    Mic --> Ring[Anillo SPSC de captura · 15 bloques]
    Ring --> Main[Swift · parciales, nivel y turnos]
    ASR --> Main
    Ring --> W[Whisper CPU aislado · si falta texto]
    W --> Main
    Main --> F[Ruta local · SSE]
    Main --> H[Hermes · SSE y aprobaciones]
    F --> P[Frases aptas para voz]
    H --> P
    P --> T[Piper · hasta una frase por adelantado]
    T --> PCM[PCM y remuestreo]
    PCM --> Out[AVAudioPlayerNode]
    Out --> History[Frases completadas]
    Main -. corte .-> Out
    Main -. cancela .-> F
    Main -. cancela .-> H
```

```mermaid
sequenceDiagram
    participant U as Usuario
    participant A as Captura y ASR
    participant C as Coordinador Swift
    participant L as Ruta de respuesta
    participant V as TTS y reproductor
    U->>A: Habla
    A-->>C: Parcial revisable
    Note over C: Actualiza subtítulo
    A->>C: Evidencia de cierre
    C->>L: Turno confirmado
    L-->>C: Texto SSE
    C->>V: Sintetiza primera frase
    V-->>U: Reproduce PCM
    C->>V: Prepara la segunda frase mientras suena la primera
    U->>A: Retoma la palabra
    A->>C: Actividad sostenida y parcial nuevo
    C->>V: Detiene audio e invalida buffers
    C->>L: Cancela la generación vigente
    C-->>U: Sigue mostrando el nuevo parcial
```

## Resultados medidos

### Salida PCM

Tono sintético de un segundo, 16 kHz/PCM16 de entrada, conversión a float32 mono de 48 kHz de salida. Se verificó equivalencia de muestras con tolerancia de 0,001. Fueron 100 repeticiones por ruta tras cinco de calentamiento, alternando orden. Los números excluyen TTS, driver y salida acústica.

| Ruta | P50 | P95 | P99 |
| --- | ---: | ---: | ---: |
| WAV temporal y remuestreo | 0,325 ms | 0,516 ms | 0,648 ms |
| PCM en memoria y remuestreo | 0,111 ms | 0,160 ms | 0,239 ms |

Piper Daniela tardó **1.612 ms** para el primer WAV corto de un proceso frío. Con el proceso caliente (18 peticiones, tres frases), los percentiles fueron **317, 508 y 508 ms**. Este tamaño de muestra hace que P95 y P99 coincidan. El resultado mide hasta el WAV completo por stdout e incluye Base64. En la prueba de integración Swift con precarga, la frase española tardó 246 ms tras 930 ms de carga; la inglesa, 59 ms tras 592 ms de cambio de voz. Cada cifra de esta prueba corresponde a una sola frase y la precarga solo ahorra latencia percibida si se solapa con el turno del usuario. Explica por qué ahorrar décimas de milisegundo del archivo temporal es insuficiente para conseguir por sí solo la meta de audio audible.

### Whisper CPU

Un clip sintético por idioma, con tres invocaciones nuevas de whisper-cli por combinación. Español con Daniela, inglés con Amy. PCM16 mono a 16 kHz. WER y CER son diagnósticos de esos dos clips. No son resultados generalizables ni permiten elegir una voz o motor ASR para producción.

| Modelo | Idioma | P50 / P95 / P99 | RTF P50 | WER / CER |
| --- | --- | --- | ---: | --- |
| Base | Español | 948 / 970 / 970 ms | 0,552 | 16,7 % / 12 % |
| Tiny | Español | 545 / 554 / 554 ms | 0,317 | 50 % / 16 % |
| Base | Inglés | 952 / 1.106 / 1.106 ms | 0,353 | 0 % / 0 % |
| Tiny | Inglés | 534 / 538 / 538 ms | 0,198 | 0 % / 0 % |

La selección automática tuvo tres fallos por combinación con el runtime instalado. Se mantiene `base` por defecto. `NIKI_WHISPER_MODEL` permite evaluar otro archivo. El costo medido incluye cargar el modelo en cada proceso. No aporta una medida de primer parcial ni evalúa Apple Speech. Para comparar más casos con autorización, el manifiesto de `asr-benchmark.py` acepta objetos `{"wav":"clip.wav","language":"es","reference":"texto exacto"}`, con archivos relativos al manifiesto. El análisis agrega errores sin imprimir las transcripciones.

```sh
python3 native/niki-swift/asr-benchmark.py /ruta/privada/casos.jsonl --model whisper/models/ggml-base.bin
```

El benchmark PCM es el ejecutable de `tests/VoiceDSPTests.swift` compilado con `-O` y llamado con `--benchmark`. El benchmark de eventos y las instrucciones de grabación acústica están en la [guía anterior](niki-voz-tiempo-real.md).

## Tecnología y criterios de evaluación

| Área | Evidencia y decisión |
| --- | --- |
| ASR incremental | Whisper-Streaming propone LocalAgreement. SimulStreaming añade AlignAtt y variantes de Whisper originalmente offline. Son referencias para revisar hipótesis sin redecodificar ciegamente toda la conversación. Comparar contra SpeechAnalyzer/SpeechTranscriber local en macOS 26 y un checkpoint de flujo continuo con soporte **verificado** para español. Sherpa ONNX ofrece transducers/Zipformer en varios idiomas. La selección de pesos determina si sirve para ES/EN. Priorizar calidad con acentos latinoamericanos y términos técnicos. [Whisper-Streaming](https://aclanthology.org/2023.ijcnlp-demo.3/), [SimulStreaming](https://aclanthology.org/2025.iwslt-1.41/), [SpeechAnalyzer](https://developer.apple.com/documentation/speech/speechanalyzer), [Sherpa ONNX](https://k2-fsa.github.io/sherpa/onnx/pretrained_models/online-transducer/index.html) |
| Detección de turnos | Silero puede sustituir el umbral energético. VAP guía el uso de prosodia y referencia de ambos interlocutores; TurnGPT la finalización semántica; LiveKit aporta un comparador multimodal con variante local. A/B por idioma y tipo de pausa. [Silero VAD](https://github.com/snakers4/silero-vad), [Voice Activity Projection](https://arxiv.org/abs/2205.09812), [TurnGPT](https://aclanthology.org/2020.findings-emnlp.268/), [LiveKit](https://docs.livekit.io/agents/logic/turns/turn-detector/) |
| Audio nativo | Moshi usa Mimi para escuchar y emitir audio continuo. SoundStream y EnCodec fundamentan el uso de códigos de audio causales; NaturalSpeech 3 explica la separación entre prosodia, timbre y contenido. Sirven de guía para evaluar naturalidad y respuesta bajo interrupción. [Moshi](https://arxiv.org/abs/2410.00037), [SoundStream](https://arxiv.org/abs/2107.03312), [EnCodec](https://arxiv.org/abs/2210.13438), [NaturalSpeech 3](https://arxiv.org/abs/2403.03100) |
| Alternativas S2S | Freeze-Omni añade adaptadores audio alrededor de un LLM congelado. Mini-Omni genera voz y texto en paralelo. PersonaPlex extiende Moshi con control de voz y rol. Usarlos como comparadores y comprobar latencia, español, memoria y requisitos de despliegue en el M3 Pro. [Freeze-Omni](https://arxiv.org/abs/2411.00774), [Mini-Omni](https://arxiv.org/abs/2408.16725), [PersonaPlex](https://github.com/NVIDIA/personaplex) |
| Voz local | Candidatos iniciales para audición A/B: Kokoro 82M (pesos Apache-2.0; revisar también frontend fonético y voces), FluidAudio v0.18.5 con Kokoro Core ML, Qwen3-TTS vía MLX Audio y Kyutai Delayed Streams Modeling. Para cada peso, verificar idioma, licencia y modo de salida PCM real. No se instalaron modelos en esta iteración. [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M), [FluidAudio](https://github.com/FluidInference/FluidAudio/releases/tag/v0.18.5), [MLX Audio](https://github.com/Blaizzy/mlx-audio), [Delayed Streams Modeling](https://github.com/kyutai-labs/delayed-streams-modeling) |
| Apple Silicon | Core ML puede asignar operaciones a CPU, GPU o Neural Engine según el modelo; MLX aprovecha memoria unificada. Registrar pico RSS de los workers además de Swift, presión de memoria, swap, temperatura y GPU durante pruebas sostenidas. Comparar variantes 4/8 bits del mismo LLM y mismo texto. [Core ML](https://developer.apple.com/documentation/coreml), [MLX](https://github.com/ml-explore/mlx), [Metal Performance Shaders](https://developer.apple.com/metal/Metal-Performance-Shaders/), [Accelerate](https://developer.apple.com/accelerate/) |
| Inferencia | Primero mantener residente un modelo local pequeño y usar un prefijo estable que pueda reutilizar el runtime. Especular sobre un turno anticipa una respuesta entera y requiere revisión, cancelación y confirmación. Decodificación especulativa acelera los tokens de un turno ya conocido. PagedAttention está orientado al uso eficiente de KV con concurrencia. Evaluar antes de pagar coste de un segundo modelo en el Mac. [Speculative Decoding](https://proceedings.mlr.press/v202/leviathan23a.html), [PagedAttention](https://arxiv.org/abs/2309.06180), [llama.cpp](https://github.com/ggml-org/llama.cpp/blob/master/docs/speculative.md) |
| Remoto y transporte | Si se habilita un comparador remoto, OpenAI Realtime, LiveKit y Pipecat documentan audio continuo. Preferir una conexión persistente, WebRTC/Opus para audio remoto interactivo y credenciales efímeras emitidas por el backend. Medir RTT y jitter por separado; audio local permanece dentro del motor nativo. [OpenAI Realtime](https://developers.openai.com/api/docs/guides/realtime), [LiveKit](https://docs.livekit.io/agents/), [Pipecat](https://github.com/pipecat-ai/pipecat), [WebRTC NetEq](https://webrtc.googlesource.com/src/+/refs/heads/main/modules/audio_coding/neteq/g3doc/index.md) |

## Qué probar a continuación

1. Medir llamadas grabadas con consentimiento, tanto en altavoces como audífonos. Publicar P50/P95/P99 de primer parcial, cierre, primer audio e interrupción, junto con falsos cortes, WER y CER. Probar turnos en ambos idiomas y cambios de idioma. Los objetivos son 200–300 ms a la primera palabra útil, 100–300 ms al parcial y menos de 100 ms desde la detección al corte acústico. La marca de programación PCM queda excluida de la prueba de sonido.
2. Sustituir el Whisper por ventanas si SpeechAnalyzer o el transducer seleccionado dan primer parcial y calidad adecuados sin descargar modelos por llamada. Pasar al consumidor PCM sin invocar Speech en el callback si la integración alternativa lo permite. Medir tamaño real de bloques y discontinuidades.
3. Probar TTS con salida PCM incremental, continuidad prosódica y reproducción programada de varios buffers sin gaps. Someter Daniela, Amy y una voz neural alternativa a audición A/B, lectura de fechas, números, siglas y cambios de idioma.
4. Una vez medidos los cortes, permitir un solo borrador local sobre un prefijo estable. Identificarlo por revisión y época, descartar toda especulación ante cambios y confirmar la entrada exacta antes de mostrarla, verbalizarla o decidir herramientas. Esta iteración prepara TTS de frases confirmadas; aún no genera respuestas especulativas.
5. Comparar ASR→LLM→TTS, Moshi/PersonaPlex y la variante híbrida con los mismos clips, presupuesto de potencia y casos de Hermes. Agregar waveform de salida, métricas de workers y tokens por segundo al diagnóstico al instrumentar cada proveedor.
