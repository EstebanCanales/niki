#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ConnectionStatus {
    Offline { endpoint: String },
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
            Self::Ready { summary } => summary,
        }
    }

    pub fn detail(&self) -> String {
        match self {
            Self::Offline { endpoint } => format!(
                "No encuentro el servicio en {endpoint}. En una Terminal: cd app/backend && npm run dev. Después reintentá la conexión."
            ),
            Self::Ready { .. } => "Hermes está listo para ayudarte.".to_owned(),
        }
    }
}
