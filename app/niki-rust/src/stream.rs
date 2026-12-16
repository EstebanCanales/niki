use std::fmt;

use serde_json::Value;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum StreamEvent {
    Text(String),
    Error(String),
    Done,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StreamError(String);

impl fmt::Display for StreamError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        self.0.fmt(f)
    }
}

impl std::error::Error for StreamError {}

#[derive(Debug, Default)]
pub struct StreamAssembler {
    pending: String,
    text: String,
    terminal_error: Option<String>,
}

impl StreamAssembler {
    pub fn push(&mut self, chunk: &str) -> Vec<StreamEvent> {
        self.pending.push_str(chunk);
        let mut events = Vec::new();

        while let Some(boundary) = self.pending.find("\n\n") {
            let frame = self.pending[..boundary].to_owned();
            self.pending.drain(..boundary + 2);
            if let Some(event) = self.parse_frame(&frame) {
                events.push(event);
            }
        }

        events
    }

    pub fn finish(self) -> Result<String, StreamError> {
        if let Some(error) = self.terminal_error {
            return Err(StreamError(error));
        }
        if self.text.contains("[[exec_status:sin_acciones|hermes]]") {
            return Err(StreamError(normalize_runtime_failure(&self.text)));
        }
        if self.text.trim().is_empty() {
            return Err(StreamError(
                "Niki no recibió texto final de Hermes.".to_owned(),
            ));
        }
        Ok(self.text)
    }

    fn parse_frame(&mut self, frame: &str) -> Option<StreamEvent> {
        let data = frame
            .lines()
            .find_map(|line| line.strip_prefix("data: "))?
            .trim();

        if data == "[DONE]" {
            return Some(StreamEvent::Done);
        }

        let value: Value = match serde_json::from_str(data) {
            Ok(value) => value,
            Err(_) => return None,
        };

        if let Some(error) = value.get("error").and_then(Value::as_str) {
            let error = error.to_owned();
            self.terminal_error = Some(error.clone());
            return Some(StreamEvent::Error(error));
        }

        let content = value
            .pointer("/choices/0/delta/content")
            .and_then(Value::as_str)?;
        self.text.push_str(content);
        Some(StreamEvent::Text(self.text.clone()))
    }
}

fn normalize_runtime_failure(text: &str) -> String {
    let without_marker = text.replace("[[exec_status:sin_acciones|hermes]]", "");
    let visible = without_marker.trim().trim_start_matches('>').trim();

    if visible.is_empty() {
        "Hermes no pudo completar esta respuesta.".to_owned()
    } else {
        visible.to_owned()
    }
}
