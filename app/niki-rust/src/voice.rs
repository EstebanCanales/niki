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
