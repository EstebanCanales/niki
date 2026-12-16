use niki_companion::voice::{CompanionState, parse_tts_response, voice_lab_hint};

#[test]
fn accepts_nonempty_qwen_audio() {
    let audio =
        parse_tts_response(r#"{"ok":true,"audio":"AQID","format":"wav","mime":"audio/wav"}"#)
            .expect("a populated Qwen response should be accepted");

    assert_eq!(audio.bytes, vec![1, 2, 3]);
    assert_eq!(audio.format.as_deref(), Some("wav"));
}

#[test]
fn preserves_backend_tts_failure() {
    assert_eq!(
        parse_tts_response(r#"{"ok":false,"error":"Qwen3-TTS no está listo"}"#).unwrap_err(),
        "Qwen3-TTS no está listo"
    );
}

#[test]
fn rejects_invalid_or_empty_tts_audio() {
    assert_eq!(
        parse_tts_response("not json").unwrap_err(),
        "La respuesta de voz no es JSON válido."
    );
    assert_eq!(
        parse_tts_response(r#"{"ok":true,"audio":""}"#).unwrap_err(),
        "Qwen3-TTS no devolvió audio."
    );
}

#[test]
fn each_companion_state_has_a_honest_voice_lab_hint() {
    assert_eq!(
        voice_lab_hint(CompanionState::Ready),
        "Lista para acompañarte."
    );
    assert_eq!(
        voice_lab_hint(CompanionState::Listening),
        "Escuchando una prueba de voz."
    );
    assert_eq!(
        voice_lab_hint(CompanionState::Thinking),
        "Pensando contigo."
    );
    assert_eq!(
        voice_lab_hint(CompanionState::Speaking),
        "La respuesta de voz está lista."
    );
    assert_eq!(
        voice_lab_hint(CompanionState::NeedsAttention),
        "Necesito tu atención para continuar."
    );
}

#[test]
fn speech_chunks_split_by_sentence_without_breaking_numbers() {
    use niki_companion::voice::speech_chunks;
    let chunks = speech_chunks(
        "Listo, abrí el proyecto y corrí las pruebas. Pasaron todas en 3.5 segundos. ¿Querés que haga el commit ahora mismo?",
    );
    assert_eq!(
        chunks,
        vec![
            "Listo, abrí el proyecto y corrí las pruebas.",
            "Pasaron todas en 3.5 segundos.",
            "¿Querés que haga el commit ahora mismo?",
        ]
    );
}

#[test]
fn speech_chunks_join_very_short_sentences() {
    use niki_companion::voice::speech_chunks;
    assert_eq!(speech_chunks("Sí. Ya está. Lo dejé en el escritorio."), vec!["Sí. Ya está. Lo dejé en el escritorio."]);
    assert!(speech_chunks("   ").is_empty());
}
