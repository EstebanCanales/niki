use std::fs;

#[test]
fn desktop_shell_is_native_rust_not_tauri_or_webview() {
    let root = env!("CARGO_MANIFEST_DIR");
    let manifest = fs::read_to_string(format!("{root}/Cargo.toml")).unwrap();
    let entry = fs::read_to_string(format!("{root}/src/main.rs")).unwrap();

    let app_sources = fs::read_dir(format!("{root}/src"))
        .unwrap()
        .map(|entry| entry.unwrap().path())
        .filter(|path| path.extension().is_some_and(|extension| extension == "rs"))
        .map(|path| fs::read_to_string(path).unwrap())
        .collect::<String>()
        .to_lowercase();

    assert!(
        manifest.contains("iced"),
        "Niki needs the native Iced UI crate"
    );
    assert!(!manifest.to_lowercase().contains("tauri"));
    assert!(!manifest.to_lowercase().contains("dioxus"));
    assert!(!app_sources.contains("webview"));
    assert!(!app_sources.contains("swift"));
    assert!(entry.contains("iced::application"));
    assert!(entry.contains("iced::clipboard::write"));
    assert!(entry.contains("Copiar mensaje"));
    assert!(entry.contains("CompanionState"));
    assert!(entry.contains("Test voice"));
    assert!(entry.contains("Test listen"));
    assert!(entry.contains("Test companion"));
    assert!(entry.contains("voice/synthesize"));
    assert!(entry.contains("Start listening"));
    assert!(entry.contains("Stop and send"));
    assert!(entry.contains("MicrophoneCapture"));
    assert!(entry.contains("play_audio"));
    assert!(entry.contains("transcribe_with_local_whisper"));
    assert!(!entry.contains("voice/transcribe"));
    assert!(entry.contains("Voice lab"));
    assert!(entry.contains("Ready"));
    assert!(entry.contains("Listening"));
    assert!(entry.contains("Thinking"));
    assert!(entry.contains("Speaking"));
    assert!(entry.contains("Needs attention"));
}
