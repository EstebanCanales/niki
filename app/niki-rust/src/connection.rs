use std::path::PathBuf;

/// Clave local del backend. El backend la genera la primera vez que arranca y la deja en
/// `app/backend/.niki/api-key` (permisos 600); sin ella responde 401 a todo salvo `/livez`.
/// Orden: `NIKI_API_KEY`, `NIKI_API_KEY_FILE`, y el archivo junto al backend.
pub fn local_api_key() -> Option<String> {
    if let Ok(key) = std::env::var("NIKI_API_KEY") {
        let key = key.trim().to_owned();
        if !key.is_empty() {
            return Some(key);
        }
    }
    let path = std::env::var("NIKI_API_KEY_FILE")
        .map(PathBuf::from)
        .unwrap_or_else(|_| default_key_path());
    std::fs::read_to_string(path)
        .ok()
        .map(|key| key.trim().to_owned())
        .filter(|key| !key.is_empty())
}

pub fn default_key_path() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("backend")
        .join(".niki")
        .join("api-key")
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ConnectionStatus {
    Offline { endpoint: String },
    /// El backend responde pero no acepta la clave (o no hay clave).
    Unauthorized { endpoint: String },
    Ready { summary: String },
}

impl ConnectionStatus {
    pub fn offline(endpoint: impl Into<String>) -> Self {
        Self::Offline {
            endpoint: endpoint.into(),
        }
    }

    pub fn title(&self) -> &str {
        match self {
            Self::Offline { .. } => "Niki necesita el backend",
            Self::Unauthorized { .. } => "El backend no reconoce a Niki",
            Self::Ready { summary } => summary,
        }
    }

    pub fn detail(&self) -> String {
        match self {
            Self::Offline { endpoint } => format!(
                "No encuentro el servicio en {endpoint}. En una Terminal: cd app/backend && npm run dev. Después reintentá la conexión."
            ),
            Self::Unauthorized { endpoint } => format!(
                "El backend en {endpoint} pide su clave local. Está en app/backend/.niki/api-key; arrancá el backend una vez para que se cree, o pasala en NIKI_API_KEY."
            ),
            Self::Ready { .. } => "Hermes está listo para ayudarte.".to_owned(),
        }
    }
}
