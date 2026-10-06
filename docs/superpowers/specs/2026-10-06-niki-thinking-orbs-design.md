# Niki Thinking Orbs Design

## Objetivo

Convertir Thinking Orbs en el lenguaje visual único del estado del agente en Niki. Los nueve orbes deben representar trabajo real, no variaciones decorativas, y deben verse de forma coherente en el shell macOS, el notch y la web.

La referencia visual y semántica es `thinking-orbs` de Jakub Antalik, versión `0.3.1`, bajo licencia MIT.

## Alcance

- Sustituir el canvas propio de la web por el paquete oficial `thinking-orbs`.
- Usar las nueve geometrías del port Swift existente, sin colapsarlas en dos figuras.
- Eliminar el orbe alternativo `NikiOrbHero` del prototipo del notch.
- Añadir una fase de orbe explícita al flujo backend → SSE → app, sin romper el estado operativo heredado.
- Dar una función verificable a cada uno de los nueve estados.
- Mantener errores y advertencias como severidad separada; no usar una animación con significado falso para representar un fallo.
- Mantener accesibilidad, reduced motion y pausa eficiente.

## Fuera de alcance

- No cambiar el protocolo de ejecución de Hermes.
- No sustituir la UI completa del shell, notch o landing.
- No levantar frontend ni backend durante la implementación.
- No copiar marca, assets o sonidos de Coucou.

## Contrato semántico

| Estado Thinking Orbs | Función en Niki | Señal principal |
|---|---|---|
| `breathing` | Disponible y en reposo | Runtime listo, sin trabajo activo |
| `listening` | Escuchando al usuario | Captura de micrófono activa |
| `solving` | Razonando y creando un plan | Run en cola o iniciado |
| `searching` | Buscando en web, archivos o fuentes | Evento de búsqueda, lookup o retrieval |
| `connecting` | Conectando o sincronizando servicios | Runtime no listo, pairing o sync |
| `weaving` | Integrando memoria, contexto y resultados | Evento de memoria/contexto o refresco de contexto |
| `working` | Ejecutando una herramienta o acción | Evento de tool/action |
| `composing` | Redactando o pronunciando respuesta | Delta/response o TTS activo |
| `shaping` | Cerrando y presentando el resultado | Run completado con éxito |

### Compatibilidad

El campo existente `agent.state` conserva sus valores actuales (`idle`, `thinking`, `acting`, etc.) para no romper consumidores. Se añade `agent.orbState` con el contrato de nueve fases.

La app mantiene una traducción de compatibilidad cuando un backend anterior no envía `orbState`:

- `idle` → `breathing`
- `listening` → `listening`
- `thinking` → `solving`
- `acting` → `working`
- `speaking` → `composing`
- `success` → `shaping`
- `warning` y `error` no cambian la fase; se muestran como severidad aparte.

## Arquitectura

### Backend

`RuntimePatch.agent` gana `orbState?: RuntimeOrbState`. Dos funciones puras deciden la fase:

- `orbStateForConnection(state)` traduce conexión a `breathing` o `connecting`.
- `orbStateForRuntimeEvent(eventType)` clasifica eventos Hermes por intención, priorizando búsqueda y contexto antes del caso genérico de herramienta.

Los parches de voz, chat y estado incluyen `orbState` cuando existe evidencia de una transición. Un error no inventa una fase: actualiza `agent.state` y la fase anterior permanece visible.

### App macOS y notch

`NikiThinkingOrbState` vive en Core para que no dependa de una View. `NikiAppModel` publica `orbState`; los parches SSE explícitos ganan sobre la traducción heredada.

`NikiOrbConfig.kind(for:)` hace un mapeo uno a uno:

- `working` → `orbits`
- `searching` → `globe`
- `solving` → `rubik`
- `listening` → `wave`
- `connecting` → `web`
- `weaving` → `braid`
- `composing` → `ribbon`
- `breathing` → `ring`
- `shaping` → `morph`

El núcleo permanece monocromático como el original. El color de Niki se limita a un halo exterior muy tenue, de modo que no destruya la legibilidad de puntos y profundidad.

El shell, notch, panel de voz, estado vacío y mensaje pendiente usan el mismo renderer. El prototipo `NikiOrbHero` deja de tener renderer propio.

### Web

`NikiOrb` se convierte en un wrapper fino sobre `ThinkingOrb` del paquete oficial. Exporta el tipo oficial y un catálogo de metadatos en español para que UI y pruebas compartan los mismos nombres y descripciones.

El demo permite recorrer los nueve estados con controles compactos y responsive. La landing activa usa un único orbe de 64 px dentro de la escena oscura; no se agregan múltiples animaciones compitiendo en la misma superficie.

## UI y movimiento

- Un solo orbe protagonista por superficie.
- Texto pequeño y estable identifica la función actual donde el contexto no sea obvio.
- Error/advertencia se comunica con texto, icono y tono; nunca solo con color.
- Las transiciones entre geometrías conservan el blend escalonado nativo actual.
- `prefers-reduced-motion` en web y `accessibilityReduceMotion` en macOS muestran un frame estático representativo.
- El tamaño oficial web es 64 px para presencia y 20 px para indicadores inline.
- El renderer nativo puede escalar, pero conserva los presets de densidad de 64/20 como base.

## Accesibilidad

- Cada estado tiene etiqueta humana en español.
- El canvas oficial conserva `role="img"`; el wrapper no crea roles duplicados.
- Los controles del demo usan `aria-pressed` y región `aria-live`.
- El estado visual nunca es la única fuente de información: notch y demo muestran texto equivalente.

## Pruebas y aceptación

La implementación queda aceptada cuando:

1. Las nueve fases tienen etiqueta, función y geometría única en Swift.
2. Frames de 20 y 64 px son no vacíos para las nueve geometrías.
3. El backend clasifica conexión, búsqueda, memoria, herramientas, respuesta y finalización con pruebas unitarias.
4. La app consume `orbState` por SSE y conserva fallback para backends anteriores.
5. No quedan renderers de orbe propios fuera del port Swift y el wrapper oficial web.
6. La web depende de `thinking-orbs@0.3.1` y sus pruebas verifican los nueve estados.
7. Reduced motion y etiquetas accesibles permanecen activos.
8. Pasan pruebas focalizadas, typecheck y builds estáticos de backend/web, además del build de macOS sin firma.
