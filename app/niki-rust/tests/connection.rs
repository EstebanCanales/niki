use niki_companion::connection::ConnectionStatus;

#[test]
fn offline_status_names_endpoint_and_recovery_command() {
    let status = ConnectionStatus::offline("http://127.0.0.1:8000");

    assert_eq!(status.title(), "Niki necesita el backend");
    assert!(status.detail().contains("127.0.0.1:8000"));
    assert!(status.detail().contains("cd app/backend && npm run dev"));
}

#[test]
fn unauthorized_status_points_to_the_local_key() {
    let status = ConnectionStatus::Unauthorized {
        endpoint: "http://127.0.0.1:8000".to_owned(),
    };
    assert_eq!(status.title(), "El backend no reconoce a Niki");
    assert!(status.detail().contains(".niki/api-key"));
}

#[test]
fn default_key_path_sits_next_to_the_backend() {
    let path = niki_companion::connection::default_key_path();
    assert!(path.ends_with("backend/.niki/api-key"));
}
