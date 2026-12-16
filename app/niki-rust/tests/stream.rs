use niki_companion::stream::{StreamAssembler, StreamEvent};

#[test]
fn reconstructs_text_split_across_transport_chunks() {
    let mut stream = StreamAssembler::default();

    assert!(
        stream
            .push("data: {\"choices\":[{\"delta\":{\"content\":\"Ho")
            .is_empty()
    );
    assert_eq!(
        stream.push("la\"}}]}\n\ndata: [DONE]\n\n"),
        vec![StreamEvent::Text("Hola".to_owned()), StreamEvent::Done]
    );
    assert_eq!(stream.finish().unwrap(), "Hola");
}

#[test]
fn exposes_terminal_runtime_error() {
    let mut stream = StreamAssembler::default();

    assert_eq!(
        stream.push("data: {\"error\":\"Kimi no tiene acceso\"}\n\n"),
        vec![StreamEvent::Error("Kimi no tiene acceso".to_owned())]
    );
    assert_eq!(
        stream.finish().unwrap_err().to_string(),
        "Kimi no tiene acceso"
    );
}

#[test]
fn rejects_done_stream_without_assistant_text() {
    let mut stream = StreamAssembler::default();
    stream.push("data: [DONE]\n\n");

    assert_eq!(
        stream.finish().unwrap_err().to_string(),
        "Niki no recibió texto final de Hermes."
    );
}

#[test]
fn turns_backend_encoded_hermes_failure_into_a_terminal_error() {
    let mut stream = StreamAssembler::default();
    stream.push(
        "data: {\"choices\":[{\"delta\":{\"content\":\"\\n\\n> Error al conectar con Hermes runtime: Kimi no tiene acceso\\n\\n[[exec_status:sin_acciones|hermes]]\"}}]}\n\n",
    );
    stream.push("data: [DONE]\n\n");

    assert_eq!(
        stream.finish().unwrap_err().to_string(),
        "Error al conectar con Hermes runtime: Kimi no tiene acceso"
    );
}
