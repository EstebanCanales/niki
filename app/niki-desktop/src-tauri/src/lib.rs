use std::path::PathBuf;

use serde::Serialize;

/// A dónde y con qué clave habla la ventana. La clave la genera el backend la primera vez
/// que arranca (`app/backend/.niki/api-key`, permisos 600) y sin ella responde 401.
#[derive(Debug, Serialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct BackendConnection {
    pub base_url: String,
    pub api_key: Option<String>,
    pub key_path: String,
}

pub fn default_key_path() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("..")
        .join("backend")
        .join(".niki")
        .join("api-key")
}

/// Solo se acepta un backend en esta misma máquina: la ventana manda la clave local en
/// cada pedido y no tiene que poder mandarla a otro lado aunque alguien cambie el entorno.
pub fn local_base_url(candidate: Option<String>) -> String {
    const DEFAULT: &str = "http://127.0.0.1:8000";
    let Some(url) = candidate.map(|u| u.trim().trim_end_matches('/').to_owned()) else {
        return DEFAULT.to_owned();
    };
    let rest = match url.strip_prefix("http://") {
        Some(rest) => rest,
        None => return DEFAULT.to_owned(),
    };
    let host = rest.split(['/', '?', '#']).next().unwrap_or_default();
    let hostname = host.rsplit_once(':').map(|(h, _)| h).unwrap_or(host);
    if host.contains('@') || !matches!(hostname, "127.0.0.1" | "localhost" | "[::1]") {
        return DEFAULT.to_owned();
    }
    format!("http://{host}")
}

pub fn resolve_connection(
    env_url: Option<String>,
    env_key: Option<String>,
    env_key_file: Option<String>,
) -> BackendConnection {
    let key_path = env_key_file.map(PathBuf::from).unwrap_or_else(default_key_path);
    let api_key = env_key
        .map(|k| k.trim().to_owned())
        .filter(|k| !k.is_empty())
        .or_else(|| {
            std::fs::read_to_string(&key_path)
                .ok()
                .map(|k| k.trim().to_owned())
                .filter(|k| !k.is_empty())
        });
    BackendConnection {
        base_url: local_base_url(env_url),
        api_key,
        key_path: key_path.display().to_string(),
    }
}

#[tauri::command]
fn backend_connection() -> BackendConnection {
    resolve_connection(
        std::env::var("NIKI_BACKEND_URL").ok(),
        std::env::var("NIKI_API_KEY").ok(),
        std::env::var("NIKI_API_KEY_FILE").ok(),
    )
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![backend_connection])
        .run(tauri::generate_context!())
        .expect("no se pudo abrir la ventana de Niki");
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn solo_acepta_backends_locales() {
        assert_eq!(local_base_url(None), "http://127.0.0.1:8000");
        assert_eq!(local_base_url(Some("http://127.0.0.1:9000/".into())), "http://127.0.0.1:9000");
        assert_eq!(local_base_url(Some("http://localhost:8000".into())), "http://localhost:8000");
        assert_eq!(local_base_url(Some("https://evil.example".into())), "http://127.0.0.1:8000");
        assert_eq!(local_base_url(Some("http://evil.example:8000".into())), "http://127.0.0.1:8000");
        assert_eq!(local_base_url(Some("http://127.0.0.1@evil.example".into())), "http://127.0.0.1:8000");
        assert_eq!(local_base_url(Some("http://localhost.evil.example".into())), "http://127.0.0.1:8000");
    }

    #[test]
    fn lee_la_clave_del_archivo_si_no_viene_en_el_entorno() {
        let dir = std::env::temp_dir().join(format!("niki-desktop-test-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let file = dir.join("api-key");
        std::fs::write(&file, "clave-de-prueba\n").unwrap();
        let conn = resolve_connection(None, None, Some(file.display().to_string()));
        assert_eq!(conn.api_key.as_deref(), Some("clave-de-prueba"));
        let conn = resolve_connection(None, Some("  ".into()), Some(file.display().to_string()));
        assert_eq!(conn.api_key.as_deref(), Some("clave-de-prueba"));
        let conn = resolve_connection(None, Some("otra".into()), Some(file.display().to_string()));
        assert_eq!(conn.api_key.as_deref(), Some("otra"));
        std::fs::remove_dir_all(dir).ok();
    }

    #[test]
    fn la_ruta_por_defecto_queda_junto_al_backend() {
        assert!(default_key_path().ends_with("backend/.niki/api-key"));
    }
}
