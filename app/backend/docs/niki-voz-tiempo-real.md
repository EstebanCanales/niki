# Niki · Voz local en tiempo real

Mantener Swift y AVAudioEngine para el audio. Usar una ruta local breve para conversación y conservar Hermes para herramientas y razonamiento. Probar Moshi como ruta de conversación alternativa con los mismos casos en español y el mismo Mac. El objetivo experimental es una mediana de **200–300 ms desde el final acústico del usuario hasta la primera palabra útil** de Niki en turnos simples, con P95 y P99 publicados junto con los fallos. La interrupción y la precisión del fin de turno se evalúan por separado.

## Estado del código

| Etapa | Implementación actual | Consecuencia |
| --- | --- | --- |
| Captura y ASR | `LiveSpeech.swift` usa los parciales de Speech local cuando están disponibles, con Whisper por segmentos como respaldo. | Hay texto parcial. El respaldo no ofrece la misma cadencia. |
| Fin de turno | `VoiceEndpoint.swift` combina cambios de transcripción y nivel de audio. El temporizador consulta cada 100 ms. La regla de silencio usa 1.250 ms y el ruido continuo puede activar una regla de 3 s. El reconocedor también puede emitir un resultado final. | La regla de silencio por sí sola rebasa el objetivo. |
| Inferencia | `Niki.swift` consume SSE local y muestra texto durante la generación. Puede precargar modelos de Ollama. Hermes procesa herramientas cuando está seleccionado. | Medir el primer texto en frío y en caliente, con y sin contexto largo. |
| Voz | `SpeechChunks.swift` separa frases del flujo de texto. `NeuralVoice.swift` sintetiza cada frase en un proceso local y devuelve un WAV completo. | La primera frase puede sonar mientras sigue la generación. La segunda síntesis espera a que acabe la reproducción anterior. |
| Conversación simultánea | El motor intenta activar Voice Processing. Sin protección de eco, puede pausar la captura durante la reproducción. La cola actual espera a que acabe la respuesta antes de enviar voz pendiente. | El modo degradado conserva el botón de interrupción. El barge-in automático pleno sigue pendiente. |

El registro nuevo mide la última evidencia interna de voz, cierre, espera en cola, primer texto, primera frase, WAV listo y primer PCM entregado al reproductor. La evidencia puede incorporar actualizaciones tardías del ASR. El tiempo hasta el reproductor excluye la latencia de salida. Ambos limitan su interpretación como sustitutos del tiempo acústico. El experimento `NIKI_EXPERIMENT_EARLY_ENDPOINT=1` reduce a 650 ms la regla de silencio si el parcial termina en `?` o `!`. Usa 1.250 ms para los demás parciales. El objetivo de esta comparación es medir cuánto se gana y cuántas pausas quedan mal clasificadas.

## Elección de arquitectura

| Opción | Ventajas para Niki | Decisión |
| --- | --- | --- |
| ASR → LLM → TTS con etapas solapadas | Subtítulos, español y personalidad se pueden ajustar por separado. Los resultados de Hermes pueden verificarse antes de hablar. | Primera ruta de producción. Comparar Speech local con un reconocedor español de streaming de sherpa-onnx y el STT de Kyutai si hay un checkpoint apto. [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx), [Delayed Streams Modeling](https://github.com/kyutai-labs/delayed-streams-modeling) |
| Speech-to-speech nativo | Audio de entrada y salida continuo, con señales prosódicas y solapamiento. La precisión en español, la voz, el uso de memoria y los contratos con herramientas requieren medición propia. | Probar Moshi en Apple Silicon como conversación aislada y conservar un canal independiente de subtítulos durante la prueba. Los autores informan 160 ms teóricos y cerca de 200 ms en su sistema. Medir el recorrido completo de Niki antes de compararlo. [Moshi](https://arxiv.org/abs/2410.00037), [implementación](https://github.com/kyutai-labs/moshi) |
| Híbrida | Mantiene conversación y herramientas separadas. La ruta rápida sigue disponible mientras Hermes resuelve una consulta. | Objetivo de integración. Usar inicialmente la ruta modular rápida. Moshi o PersonaPlex pueden competir por esa ruta si igualan español, precisión y consumo en el Mac. [PersonaPlex](https://github.com/NVIDIA/personaplex) |

Freeze-Omni explora añadir entrada y salida de voz en streaming a un LLM congelado. Mini-Omni genera texto y audio en paralelo. Ambos sirven como referencias de diseño para comparar prosodia, capacidad de interrumpir, español e integración. [Freeze-Omni](https://arxiv.org/abs/2411.00774), [Mini-Omni](https://arxiv.org/abs/2408.16725)

### Captura, predicción y despacho

1. **Audio**. Mantener un solo motor por llamada, con micrófono y referencia de reproducción independientes. Usar bloques temporizados de 10–20 ms. Encolar PCM en un buffer acotado fuera del hilo de UI y conservar el reloj de muestras. Mantener el monitor de actividad aunque cambie el estado del LLM. Si falla la cancelación de eco, conservar interrupción manual y probar con auriculares, registrando ese modo por separado. El transporte permanece dentro del Mac. WebRTC y Opus se evalúan si se incorpora un cliente remoto.
2. **Turnos**. Comparar VAD acústico solo con VAD más estabilidad de parciales más prosodia. TurnGPT guía el componente semántico. VAP predice actividad de ambos interlocutores y eventos de cesión de turno. LiveKit ofrece una implementación multimodal y una variante pequeña local para comparar con frases, dudas y pausas del español del usuario. Los tiempos humanos varían con lengua y contexto, así que el umbral de producción debe salir de evaluación de turnos. [TurnGPT](https://aclanthology.org/2020.findings-emnlp.268/), [Voice Activity Projection](https://arxiv.org/abs/2205.09812), [LiveKit](https://docs.livekit.io/agents/logic/turns/turn-detector/), [Stivers et al.](https://doi.org/10.1073/pnas.0903616106)
3. **Especulación**. Cuando hay un prefijo estable y alta probabilidad de fin, permitir un único borrador local de texto con presupuesto de tokens y caducidad. El borrador queda ligado a una revisión, al contexto y a una época de reproducción. Si un parcial cambia incluso una entidad o un número, cancelar el texto y cualquier audio preparado. Solo reutilizarlo si la entrada confirmada coincide con la entrada preparada. Arrancar con comparación exacta y cuantificar la tasa de acierto antes de flexibilizarla.
4. **Salida**. Entregar segmentos de texto estables a un sintetizador con salida PCM incremental y cola acotada. Como paso intermedio, sintetizar una frase por adelantado mientras suena la anterior. Iniciar el buffer pequeño y ajustar con medición de cortes y jitter. Usar frases suficientemente largas para una prosodia natural.
5. **Ruta profunda**. Enviar el turno confirmado a Hermes tras decidir la ruta. Pasar la identidad de sesión y un identificador de operación y respetar aprobaciones. Niki puede decir «Dame un momento, lo reviso» si inició la consulta. Solo verbalizar resultados validados. Mantener los estados de las herramientas como datos estructurados para el chat y el calendario. Una interrupción silencia de inmediato. Si ya hubo un efecto externo, el puente debe distinguirlo de una operación pendiente para evitar repetirlo.
6. **Contención**. Dar prioridad a captura, detección de voz y salida. Mantener máximo un borrador y un trabajo de voz activo. Medir RAM unificada, presión de memoria y TTFT mientras corre cada voz. Probar un LLM cuantizado de 1,5–3B para conversación y mantener el modelo fuerte para ruta profunda. Comparar contexto corto y caché de prefijo caliente antes de activar decodificación especulativa de tokens. PagedAttention optimiza principalmente el servicio concurrente y no justifica por sí sola migrar el Mac a vLLM. [Decodificación especulativa](https://proceedings.mlr.press/v202/leviathan23a.html), [llama.cpp](https://github.com/ggml-org/llama.cpp/blob/master/docs/speculative.md), [PagedAttention](https://arxiv.org/abs/2309.06180), [Evaluación preliminar en Apple Silicon](https://arxiv.org/abs/2610.31479)

```mermaid
sequenceDiagram
    participant M as Micrófono y referencia de audio
    participant A as ASR y detector de turno
    participant S as Coordinador Swift
    participant L as Modelo local
    participant T as TTS y reproductor
    participant H as Hermes
    loop Mientras habla el usuario
        M->>A: PCM con reloj de muestra
        A->>S: Parcial revisable y probabilidad de cierre
    end
    opt Prefijo estable y riesgo bajo
        S->>L: Preparar borrador para esta revisión
        L-->>S: Texto privado y cancelable
    end
    A->>S: Turno confirmado
    alt Conversación
        S->>L: Reutilizar si coincide o generar de nuevo
        L-->>S: Texto incremental
    else Consulta o acción
        S->>H: Turno confirmado e identidad de operación
        H-->>S: Aprobación o resultado verificado
    end
    S->>T: Primer segmento válido
    T-->>M: Sonido y referencia de eco
```

```mermaid
sequenceDiagram
    participant A as VAD con referencia de eco
    participant S as Coordinador Swift
    participant T as Cola PCM
    participant W as Generación y herramientas
    A->>S: Usuario retoma la palabra
    S->>T: Invalidar época y detener reproducción
    S->>W: Cancelar generación, gestionar operación vigente
    W-->>S: Fragmento tardío con época anterior
    Note over S: Descartar fragmento y conservar captura del nuevo turno
    A->>S: Parcial del nuevo turno
```

Ejemplo del contrato propuesto. La validación y el encolado ocurren dentro del coordinador, sin una suspensión entre ambos. El callback de salida también comprueba la época al consumir el buffer.

```swift
actor VoiceCoordinator {
    private var epoch = 0
    private var confirmedRevision: Int?
    private var audioQueue: [PCMChunk] = []

    func interrupt() {
        epoch += 1
        confirmedRevision = nil
        audioQueue.removeAll()
        // Detener el reproductor ya programado y cancelar tareas de esta época.
    }

    func enqueue(_ chunk: PCMChunk, epoch candidate: Int, revision: Int) {
        guard candidate == epoch, revision == confirmedRevision,
              audioQueue.count < 3 else { return }
        audioQueue.append(chunk)
    }
}
```

Un «ajá» breve de Niki cuenta como señal de escucha y no como primera palabra útil. Activarlo después de medir falsos barge-ins y distinguirlo de una interrupción intencional. En un entorno con eco, combinar energía de micrófono, referencia de salida y evidencia vocal sostenida. Al confirmar que el usuario tomó la palabra, invalidar la salida; la captura sigue activa.

## Benchmark reproducible

Desde `app/backend`, compilar con `sh native/niki-swift/build.sh`. Preparar un directorio privado y archivos nuevos para cada variante. Estos comandos ilustran cómo ejecutar el benchmark en el Mac con el modelo ya disponible. El recopilador requiere un archivo preexistente.

```sh
run_dir=$(mktemp -d)
touch "$run_dir/base.jsonl" "$run_dir/early.jsonl"
NIKI_VOICE_METRICS_PATH="$run_dir/base.jsonl" ./native/niki-swift/Niki.app/Contents/MacOS/Niki
NIKI_VOICE_METRICS_PATH="$run_dir/early.jsonl" NIKI_EXPERIMENT_EARLY_ENDPOINT=1 ./native/niki-swift/Niki.app/Contents/MacOS/Niki
python3 native/niki-swift/voice-benchmark.py "$run_dir/base.jsonl"
python3 native/niki-swift/voice-benchmark.py "$run_dir/early.jsonl" --acoustic "$run_dir/early-acoustic.jsonl"
```

- Usar una lista fija de grabaciones consentidas y anotadas en español. Incluir saludos, preguntas, «eh…», pausas largas a mitad de frase, reformulaciones, nombres, números, ruido, solapamiento y consultas con herramientas. Fijar grabaciones, modelo y cuantización, voz, volumen, dispositivo, RAM, versiones, contexto y estado de alimentación. Alternar A y B para reducir el efecto de temperatura y caché. Registrar frío y caliente en archivos distintos; separar auriculares y altavoces y ejecutar cada variante con conversación simple y con herramientas. Usar al menos 100 casos por configuración exploratoria; para interpretar P99 con estabilidad, ampliar repeticiones y publicar el tamaño de muestra.
- Grabar entrada de referencia y salida acústica en un reloj común, por ejemplo con una interfaz de dos canales y un micrófono junto al altavoz. Anotar muestras del final real del usuario, inicio de primera palabra útil, inicio de su interrupción y último audio audible de Niki. Marcar los casos donde responde antes de tiempo como valores negativos y revisar el audio. Evitar usar una marca de programación de PCM como inicio audible.
- Guardar un objeto por caso en el archivo acústico. Ejemplo sintético de formato, no de rendimiento observado.

```json
{"fixture":"pregunta-01","speech_end_to_audio_ms":240,"expected_yield":true,"observed_yield":true}
{"fixture":"pausa-01","expected_yield":false,"observed_yield":false}
{"fixture":"interrupcion-01","interrupt_to_stop_ms":90}
```

- La herramienta devuelve P50, P95 y P99 por rango más resultados cancelados, fallidos o sin datos. Revisar precisión y recall del cierre, tasa de recortes de inicio/final y falsos barge-ins. Contabilizar cada timeout, silencio y fallo de síntesis en el denominador de la variante. No comparar solo sus respuestas exitosas.
- Evaluar la semántica con una rúbrica ciega sobre los mismos casos. Registrar fidelidad a entidades y números, naturalidad de la voz en español, acierto de intención, respeto de aprobaciones y si el primer audio hizo trabajo útil. Publicar RAM máxima y tasas de audio cortado, borrador aceptado y generación cancelada. Para llevar una variante a producción debe mejorar latencia sin empeorar recortes ni afirmaciones incorrectas sobre resultados de herramientas.

### Presupuesto experimental para turnos simples

| Etapa que queda tras el fin de voz | Presupuesto |
| --- | ---: |
| Bloque de captura y entrega | 20 ms |
| Confirmación de turno | 60 ms |
| Confirmación del parcial final | 30 ms |
| Modelo hasta primer texto útil | 70 ms |
| TTS hasta primer PCM | 50 ms |
| Buffer, dispositivo y margen | 20 ms |
| Recorrido objetivo | 250 ms |

Estos valores son hipótesis para un recorrido preparado. Las etapas anticipadas pueden solaparse y el total real se mide en el audio grabado. Medir un presupuesto separado de interrupción desde la primera muestra de voz del usuario hasta el último sonido de Niki. Probar 150 ms como referencia inicial de P95 con cancelación de eco disponible y evaluar a la vez los falsos positivos por respiración, ruido y eco.

## Orden de implementación

1. Medir la ruta actual y ejecutar A/B de fin temprano. Analizar primero qué parte domina P95 y revisar los falsos cierres manualmente.
2. Mover decisiones a eventos de audio, comparar ASR local de flujo continuo y evaluar un detector multimodal sobre las mismas pausas. Añadir marcas ASR de primer parcial y última muestra de voz.
3. Iniciar el primer PCM antes de completar la frase y preparar la siguiente frase mientras suena la actual. Validar tono, artefactos, jitter y memoria con TTS caliente. Implementar cancelación por época y probar el cambio de dispositivo durante la reproducción.
4. Permitir un borrador local versionado. Mantener herramientas asíncronas y despacharlas solo con turnos confirmados. Probar que cambios de nombres, números y negaciones invalidan por completo el borrador.
5. Medir Moshi y un segundo candidato nativo en el mismo Mac. Promover la ruta que reúna tiempo acústico, español, naturalidad, memoria y calidad. Mantener Hermes como la autoridad de las acciones y el modelo conversacional como responsable de la voz.
