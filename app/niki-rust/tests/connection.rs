use niki_companion::connection::ConnectionStatus;

#[test]
fn offline_status_names_endpoint_and_recovery_command() {
    let status = ConnectionStatus::offline("http://127.0.0.1:8000");

    assert_eq!(status.title(), "Niki necesita el backend");
    assert!(status.detail().contains("127.0.0.1:8000"));
    assert!(status.detail().contains("cd app/backend && npm run dev"));
}
