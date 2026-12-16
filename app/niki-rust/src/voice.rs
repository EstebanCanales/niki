use base64::Engine;
use serde_json::Value;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CompanionState {
    Ready,
    Listening,
    Thinking,
    Speaking,
    NeedsAttention,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct VoiceAudio {
    pub bytes: Vec<u8>,
    pub format: Option<String>,
    pub mime: Option<String>,
}

pub fn parse_tts_response(payload: &str) -> Result<VoiceAudio, String> {
    let response: Value = serde_json::from_str(payload)
        .map_err(|_| "La respuesta de voz no es JSON válido.".to_owned())?;

    if response.get("ok").and_then(Value::as_bool) != Some(true) {
        return Err(response
            .get("error")
            .and_then(Value::as_str)
            .filter(|error| !error.trim().is_empty())
            .unwrap_or("Qwen3-TTS no pudo generar audio.")
            .to_owned());
    }

    let encoded = response
        .get("audio")
        .and_then(Value::as_str)
        .filter(|audio| !audio.trim().is_empty())
        .ok_or_else(|| "Qwen3-TTS no devolvió audio.".to_owned())?;
    let bytes = base64::engine::general_purpose::STANDARD
        .decode(encoded)
        .map_err(|_| "Qwen3-TTS devolvió audio inválido.".to_owned())?;
    if bytes.is_empty() {
        return Err("Qwen3-TTS no devolvió audio.".to_owned());
    }

    Ok(VoiceAudio {
        bytes,
        format: response
            .get("format")
            .and_then(Value::as_str)
            .map(str::to_owned),
        mime: response
            .get("mime")
            .and_then(Value::as_str)
            .map(str::to_owned),
    })
}

pub fn voice_lab_hint(state: CompanionState) -> &'static str {
    match state {
        CompanionState::Ready => "Lista para acompañarte.",
        CompanionState::Listening => "Escuchando una prueba de voz.",
        CompanionState::Thinking => "Pensando contigo.",
        CompanionState::Speaking => "La respuesta de voz está lista.",
        CompanionState::NeedsAttention => "Necesito tu atención para continuar.",
    }
}

/// Corta una respuesta en trozos para decirla frase por frase.
///
/// Sintetizar la respuesta entera antes de hablar hace esperar a la persona lo que tarda
/// todo el audio; por frases, la primera suena apenas está lista y las demás se preparan
/// mientras tanto. Un punto solo corta si lo sigue un espacio o el final, para no partir
/// "3.5" ni "app.rs". Las frases muy cortas se juntan con la siguiente, porque cada pedido
/// de voz tiene un costo fijo y "Sí." solo suena entrecortado.
pub fn speech_chunks(text: &str) -> Vec<String> {
    const MIN_CHARS: usize = 24;
    let mut sentences = Vec::new();
    let mut current = String::new();
    let mut chars = text.chars().peekable();

    while let Some(ch) = chars.next() {
        if ch == '\n' {
            push_sentence(&mut sentences, &mut current);
            continue;
        }
        current.push(ch);
        if matches!(ch, '.' | '!' | '?' | '…' | ';') {
            while let Some(&next) = chars.peek() {
                if matches!(next, '.' | '!' | '?' | '…' | '"' | '»' | ')') {
                    current.push(next);
                    chars.next();
                } else {
                    break;
                }
            }
            if chars.peek().is_none_or(|next| next.is_whitespace()) {
                push_sentence(&mut sentences, &mut current);
            }
        }
    }
    push_sentence(&mut sentences, &mut current);

    let mut chunks: Vec<String> = Vec::new();
    let mut pending = String::new();
    for sentence in sentences {
        if !pending.is_empty() {
            pending.push(' ');
        }
        pending.push_str(&sentence);
        if pending.chars().count() >= MIN_CHARS {
            chunks.push(std::mem::take(&mut pending));
        }
    }
    if !pending.is_empty() {
        match chunks.last_mut() {
            Some(last) if pending.chars().count() < MIN_CHARS / 2 => {
                last.push(' ');
                last.push_str(&pending);
            }
            _ => chunks.push(pending),
        }
    }
    chunks
}

fn push_sentence(sentences: &mut Vec<String>, current: &mut String) {
    let sentence = current.trim();
    if !sentence.is_empty() {
        sentences.push(sentence.to_owned());
    }
    current.clear();
}
