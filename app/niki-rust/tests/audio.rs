use niki_companion::audio::{
    encode_pcm16_wav, is_silence_hallucination, parse_stt_response, resample_to_whisper_rate,
};

#[test]
fn encodes_mono_pcm16_as_a_valid_wav() {
    let wav = encode_pcm16_wav(&[1, -2, 3], 16_000);

    assert_eq!(&wav[0..4], b"RIFF");
    assert_eq!(&wav[8..12], b"WAVE");
    assert_eq!(u32::from_le_bytes(wav[24..28].try_into().unwrap()), 16_000);
    assert_eq!(u16::from_le_bytes(wav[22..24].try_into().unwrap()), 1);
    assert_eq!(u16::from_le_bytes(wav[34..36].try_into().unwrap()), 16);
    assert_eq!(&wav[44..], &[1, 0, 254, 255, 3, 0]);
}

#[test]
fn accepts_a_nonempty_transcription() {
    assert_eq!(
        parse_stt_response(r#"{"ok":true,"text":"hola Niki"}"#).unwrap(),
        "hola Niki"
    );
}

#[test]
fn rejects_empty_or_failed_transcription() {
    assert_eq!(
        parse_stt_response(r#"{"ok":true,"text":" "}"#).unwrap_err(),
        "No escuché palabras. Intentá hablar un poco más cerca del micrófono."
    );
    assert_eq!(
        parse_stt_response(r#"{"ok":false,"error":"STT unavailable"}"#).unwrap_err(),
        "STT unavailable"
    );
}

#[test]
fn resamples_device_audio_for_the_native_whisper_model() {
    let source = vec![0_i16, 1_000, 2_000, 3_000, 4_000, 5_000];
    let samples = resample_to_whisper_rate(&source, 48_000);

    assert_eq!(samples.len(), 2);
    assert_eq!(samples[0], 0.0);
    assert!(samples[1] > 0.0);
}

#[test]
fn rejects_common_whisper_silence_hallucinations_with_punctuation() {
    assert!(is_silence_hallucination("Gracias por ver el video."));
    assert!(is_silence_hallucination("¡Gracias por ver el video!"));
    assert!(!is_silence_hallucination("Gracias por el dato, Niki."));
}
