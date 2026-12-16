use iced::widget::{button, column, container, row, scrollable, text, text_input};
use iced::{Element, Length, Task, Theme};
use niki_companion::audio::{MicrophoneCapture, play_audio, transcribe_with_local_whisper};
use niki_companion::connection::ConnectionStatus;
use niki_companion::stream::StreamAssembler;
use niki_companion::voice::{CompanionState, VoiceAudio, parse_tts_response, voice_lab_hint};
use serde_json::json;

const DEFAULT_BACKEND: &str = "http://127.0.0.1:8000";

fn main() -> iced::Result {
    iced::application("Niki", Niki::update, Niki::view)
        .subscription(|niki: &Niki| {
            if niki.microphone.is_some() {
                iced::time::every(std::time::Duration::from_millis(50)).map(|_| Message::MeterTick)
            } else {
                iced::Subscription::none()
            }
        })
        .theme(|_| Theme::Dark)
        .run_with(Niki::new)
}

#[derive(Debug, Clone)]
enum Message {
    InspectMicrophone,
    MeterTick,
    BackendChecked(ConnectionStatus),
    InputChanged(String),
    Send,
    ChatFinished(Result<String, String>),
    RetryConnection,
    CopyText(String),
    TestVoice,
    VoiceFinished(Result<VoiceAudio, String>),
    StartListening,
    StopAndSend,
    TranscriptionFinished(Result<String, String>),
    TestCompanion,
    CompanionFinished(Result<String, String>),
    PlaybackFinished(Result<(), String>),
}

#[derive(Debug, Clone)]
struct ChatMessage {
    role: &'static str,
    content: String,
}

struct Niki {
    microphone_note: String,
    input_level: f32,
    meter_ticks: u64,
    backend: String,
    connection: ConnectionStatus,
    input: String,
    messages: Vec<ChatMessage>,
    busy: bool,
    error: Option<String>,
    copied: Option<String>,
    companion_state: CompanionState,
    voice_lab_note: Option<String>,
    microphone: Option<MicrophoneCapture>,
}

impl Niki {
    fn new() -> (Self, Task<Message>) {
        let backend = DEFAULT_BACKEND.to_owned();
        (
            Self {
                microphone_note: "Micrófono: pulsá Ver micrófono".into(),
                input_level: 0.0,
                meter_ticks: 0,
                connection: ConnectionStatus::offline(&backend),
                backend: backend.clone(),
                input: String::new(),
                messages: Vec::new(),
                busy: false,
                error: None,
                copied: None,
                companion_state: CompanionState::NeedsAttention,
                voice_lab_note: None,
                microphone: None,
            },
            Task::perform(check_backend(backend), Message::BackendChecked),
        )
    }

    fn update(&mut self, message: Message) -> Task<Message> {
        match message {
            Message::InspectMicrophone => {
                self.microphone_note = match &self.microphone {
                    Some(capture) => format!("En uso: {}", capture.device_name),
                    None => niki_companion::audio::detected_microphone()
                        .map(|name| format!("Predeterminado: {name}"))
                        .unwrap_or_else(|error| error),
                };
                Task::none()
            }
            Message::MeterTick => {
                self.input_level = self
                    .microphone
                    .as_mut()
                    .map(|mic| mic.level())
                    .unwrap_or(0.0);
                self.meter_ticks = self.meter_ticks.wrapping_add(1);
                Task::none()
            }
            Message::BackendChecked(status) => {
                self.companion_state = if matches!(status, ConnectionStatus::Ready { .. }) {
                    CompanionState::Ready
                } else {
                    CompanionState::NeedsAttention
                };
                self.connection = status;
                Task::none()
            }
            Message::InputChanged(input) => {
                self.input = input;
                Task::none()
            }
            Message::RetryConnection => {
                self.voice_lab_note = Some("Probando conexión con Niki…".to_owned());
                Task::perform(check_backend(self.backend.clone()), Message::BackendChecked)
            }
            Message::CopyText(content) => {
                self.copied = Some(content.clone());
                iced::clipboard::write(content)
            }
            Message::Send => {
                let input = self.input.trim().to_owned();
                if input.is_empty() || self.busy {
                    return Task::none();
                }
                if matches!(self.connection, ConnectionStatus::Offline { .. } | ConnectionStatus::Unauthorized { .. }) {
                    self.error = Some(self.connection.detail());
                    return Task::none();
                }

                self.messages.push(ChatMessage {
                    role: "Tú",
                    content: input,
                });
                self.input.clear();
                self.error = None;
                self.busy = true;
                self.companion_state = CompanionState::Thinking;
                Task::perform(
                    send_chat(self.backend.clone(), self.messages.clone()),
                    Message::ChatFinished,
                )
            }
            Message::ChatFinished(result) => {
                self.busy = false;
                match result {
                    Ok(content) => {
                        self.companion_state = CompanionState::Speaking;
                        let voice_text = content.clone();
                        self.messages.push(ChatMessage {
                            role: "Niki",
                            content,
                        });
                        return Task::perform(
                            synthesize_and_play(self.backend.clone(), voice_text),
                            Message::PlaybackFinished,
                        );
                    }
                    Err(error) => {
                        self.companion_state = CompanionState::NeedsAttention;
                        self.error = Some(error);
                    }
                }
                Task::none()
            }
            Message::TestVoice => {
                if self.busy {
                    return Task::none();
                }
                self.busy = true;
                self.companion_state = CompanionState::Thinking;
                self.voice_lab_note = Some("Pidiendo una muestra a Qwen3-TTS…".to_owned());
                Task::perform(test_tts(self.backend.clone()), Message::VoiceFinished)
            }
            Message::VoiceFinished(result) => {
                self.busy = false;
                match result {
                    Ok(audio) => {
                        self.companion_state = CompanionState::Speaking;
                        self.voice_lab_note = Some(format!(
                            "Qwen3-TTS respondió con {} bytes de audio{}.",
                            audio.bytes.len(),
                            audio
                                .format
                                .as_deref()
                                .map(|format| format!(" ({format})"))
                                .unwrap_or_default()
                        ));
                        return Task::perform(
                            play_validated_audio(audio),
                            Message::PlaybackFinished,
                        );
                    }
                    Err(error) => {
                        self.companion_state = CompanionState::NeedsAttention;
                        self.error = Some(error);
                    }
                }
                Task::none()
            }
            Message::StartListening => match MicrophoneCapture::start() {
                Ok(capture) => {
                    self.error = None;
                    self.microphone = Some(capture);
                    self.companion_state = CompanionState::Listening;
                    self.voice_lab_note = Some(
                        "Escuchando. Hablá y presioná Stop and send cuando termines.".to_owned(),
                    );
                    Task::none()
                }
                Err(error) => {
                    self.companion_state = CompanionState::NeedsAttention;
                    self.error = Some(error);
                    Task::none()
                }
            },
            Message::StopAndSend => {
                let Some(capture) = self.microphone.take() else {
                    self.error = Some("El micrófono no estaba grabando.".to_owned());
                    return Task::none();
                };
                self.busy = true;
                self.companion_state = CompanionState::Thinking;
                self.voice_lab_note = Some("Transcribiendo tu voz…".to_owned());
                Task::perform(
                    transcribe_locally(capture.finish()),
                    Message::TranscriptionFinished,
                )
            }
            Message::TranscriptionFinished(result) => match result {
                Ok(transcript) => {
                    self.input = transcript.clone();
                    self.messages.push(ChatMessage {
                        role: "Tú",
                        content: transcript,
                    });
                    self.input.clear();
                    self.voice_lab_note =
                        Some("Te escuché. Niki está preparando su respuesta…".to_owned());
                    Task::perform(
                        send_chat(self.backend.clone(), self.messages.clone()),
                        Message::ChatFinished,
                    )
                }
                Err(error) => {
                    self.busy = false;
                    self.companion_state = CompanionState::NeedsAttention;
                    self.error = Some(error);
                    Task::none()
                }
            },
            Message::TestCompanion => {
                if self.busy || matches!(self.connection, ConnectionStatus::Offline { .. } | ConnectionStatus::Unauthorized { .. }) {
                    return Task::none();
                }
                self.busy = true;
                self.companion_state = CompanionState::Thinking;
                self.voice_lab_note = Some("Probando el turno completo de Niki…".to_owned());
                Task::perform(
                    test_companion(self.backend.clone()),
                    Message::CompanionFinished,
                )
            }
            Message::CompanionFinished(result) => {
                self.busy = false;
                match result {
                    Ok(content) => {
                        self.companion_state = CompanionState::Speaking;
                        self.voice_lab_note = Some("Turno de compañera completado.".to_owned());
                        let voice_text = content.clone();
                        self.messages.push(ChatMessage {
                            role: "Niki",
                            content,
                        });
                        return Task::perform(
                            synthesize_and_play(self.backend.clone(), voice_text),
                            Message::PlaybackFinished,
                        );
                    }
                    Err(error) => {
                        self.companion_state = CompanionState::NeedsAttention;
                        self.error = Some(error);
                    }
                }
                Task::none()
            }
            Message::PlaybackFinished(result) => {
                match result {
                    Ok(()) => self.voice_lab_note = Some("Niki terminó de hablar.".to_owned()),
                    Err(error) => {
                        self.companion_state = CompanionState::NeedsAttention;
                        self.error = Some(error);
                    }
                }
                Task::none()
            }
        }
    }

    fn view(&self) -> Element<'_, Message> {
        let presence = column![
            row![
                text("NIKI").size(18),
                text(companion_state_label(self.companion_state)).size(14),
                text(self.connection.title()).size(14),
            ]
            .spacing(12),
            text(voice_lab_hint(self.companion_state)).size(14),
        ]
        .spacing(6);

        let transcript = self
            .messages
            .iter()
            .fold(column![].spacing(14), |items, message| {
                let copied = self.copied.as_deref() == Some(message.content.as_str());
                let copy_label = if copied { "Copiado" } else { "Copiar mensaje" };
                items.push(
                    column![
                        row![
                            text(message.role).size(12),
                            button(copy_label).on_press(Message::CopyText(message.content.clone()))
                        ]
                        .spacing(8),
                        text(&message.content).size(16)
                    ]
                    .spacing(4),
                )
            });

        let status = match &self.error {
            Some(error) => column![
                text(error).size(14),
                row![
                    button("Copiar mensaje").on_press(Message::CopyText(error.clone())),
                    button("Revisar conexión").on_press(Message::RetryConnection)
                ]
                .spacing(8),
            ]
            .spacing(8),
            None if matches!(self.connection, ConnectionStatus::Offline { .. } | ConnectionStatus::Unauthorized { .. }) => column![
                text(self.connection.detail()).size(14),
                button("Revisar conexión").on_press(Message::RetryConnection)
            ]
            .spacing(8),
            None => column![text("Hermes está listo para ayudarte.").size(14)],
        };

        let composer = row![
            text_input("Contame qué necesitás…", &self.input)
                .on_input(Message::InputChanged)
                .on_submit(Message::Send)
                .padding(14)
                .size(16)
                .width(Length::Fill),
            button(if self.busy { "Pensando…" } else { "Enviar" })
                .on_press_maybe((!self.busy).then_some(Message::Send))
        ]
        .spacing(10);

        let can_test_companion =
            !self.busy && matches!(self.connection, ConnectionStatus::Ready { .. });
        let voice_lab = column![
            text("Voice lab").size(13),
            row![
                button("Ver micrófono").on_press(Message::InspectMicrophone),
                button(if self.microphone.is_none() {
                    "Micrófono apagado"
                } else if self.input_level > 0.015 {
                    "Señal de voz · Detener"
                } else {
                    "Escuchando · Detener"
                })
                .on_press_maybe((!self.busy).then_some(if self.microphone.is_some() {
                    Message::StopAndSend
                } else {
                    Message::StartListening
                }))
                .style(move |_, _| {
                    let active = self.microphone.is_some();
                    let voice = active && self.input_level > 0.015;
                    let pulse = 0.35 + 0.25 * ((self.meter_ticks as f32 * 0.2).sin() + 1.0);
                    let color = if voice {
                        iced::Color::from_rgb(0.15, 0.95, 0.55)
                    } else if active {
                        iced::Color::from_rgba(0.2, 0.5, 0.95, pulse)
                    } else {
                        iced::Color::from_rgb(0.2, 0.2, 0.25)
                    };
                    button::Style {
                        background: Some(color.into()),
                        text_color: iced::Color::WHITE,
                        shadow: iced::Shadow {
                            color: if voice {
                                color
                            } else {
                                iced::Color::TRANSPARENT
                            },
                            blur_radius: 16.0,
                            ..Default::default()
                        },
                        ..Default::default()
                    }
                }),
            ]
            .spacing(12),
            text(&self.microphone_note).size(13),
            text("El brillo indica energía de audio; ruido fuerte también puede activarlo.")
                .size(12),
            row![
                button("Test connection")
                    .on_press_maybe((!self.busy).then_some(Message::RetryConnection)),
                button("Test voice").on_press_maybe((!self.busy).then_some(Message::TestVoice)),
                text("Test listen"),
                button(if self.microphone.is_some() {
                    "Stop and send"
                } else {
                    "Start listening"
                })
                .on_press_maybe((!self.busy).then_some(
                    if self.microphone.is_some() {
                        Message::StopAndSend
                    } else {
                        Message::StartListening
                    }
                )),
                button("Test companion")
                    .on_press_maybe(can_test_companion.then_some(Message::TestCompanion)),
            ]
            .spacing(8),
        ]
        .spacing(8);

        container(
            column![
                presence,
                status,
                voice_lab,
                self.voice_lab_note
                    .as_deref()
                    .map(text)
                    .unwrap_or_else(|| text("")),
                scrollable(transcript).height(Length::Fill),
                composer,
            ]
            .spacing(20)
            .padding(28),
        )
        .width(Length::Fill)
        .height(Length::Fill)
        .into()
    }
}

fn companion_state_label(state: CompanionState) -> &'static str {
    match state {
        CompanionState::Ready => "Ready",
        CompanionState::Listening => "Listening",
        CompanionState::Thinking => "Thinking",
        CompanionState::Speaking => "Speaking",
        CompanionState::NeedsAttention => "Needs attention",
    }
}

/// Cliente con la clave local en cada pedido; el backend rechaza todo lo que llega sin ella.
fn backend_request(method: reqwest::Method, url: String) -> reqwest::RequestBuilder {
    let request = reqwest::Client::new().request(method, url);
    match niki_companion::connection::local_api_key() {
        Some(key) => request.header("x-niki-api-key", key),
        None => request,
    }
}

async fn check_backend(backend: String) -> ConnectionStatus {
    match backend_request(reqwest::Method::GET, format!("{backend}/healthz"))
        .send()
        .await
    {
        Ok(response) if response.status().is_success() => ConnectionStatus::Ready {
            summary: "Hermes conectado".to_owned(),
        },
        Ok(response) if response.status() == reqwest::StatusCode::UNAUTHORIZED => {
            ConnectionStatus::Unauthorized { endpoint: backend }
        }
        _ => ConnectionStatus::offline(backend),
    }
}

async fn send_chat(backend: String, messages: Vec<ChatMessage>) -> Result<String, String> {
    let conversation = messages
        .iter()
        .map(|message| {
            json!({
                "role": if message.role == "Niki" { "assistant" } else { "user" },
                "content": message.content,
            })
        })
        .collect::<Vec<_>>();
    let input = messages
        .last()
        .map(|message| message.content.as_str())
        .unwrap_or_default();
    let body = json!({
        "sessionId": "niki-rust-local",
        "channel": "niki-rust",
        "input": input,
        "messages": conversation,
    });

    let response = backend_request(reqwest::Method::POST, format!("{backend}/chat/stream"))
        .json(&body)
        .send()
        .await
        .map_err(|_| format!("No encuentro el servicio en {backend}. En una Terminal: cd app/backend && npm run dev"))?;
    if !response.status().is_success() {
        return Err(format!("El backend respondió HTTP {}.", response.status()));
    }

    let payload = response.text().await.map_err(|error| error.to_string())?;
    let mut stream = StreamAssembler::default();
    stream.push(&payload);
    stream.finish().map_err(|error| error.to_string())
}

async fn test_tts(backend: String) -> Result<VoiceAudio, String> {
    test_tts_for_text(backend, "Hola. Estoy aquí contigo.".to_owned()).await
}

async fn transcribe_locally(audio: niki_companion::audio::CapturedAudio) -> Result<String, String> {
    tokio::task::spawn_blocking(move || transcribe_with_local_whisper(audio))
        .await
        .map_err(|error| format!("Niki no pudo iniciar Whisper local: {error}"))?
}

/// Habla frase por frase: mientras suena una, la siguiente ya se está sintetizando.
async fn synthesize_and_play(backend: String, text: String) -> Result<(), String> {
    let chunks = niki_companion::voice::speech_chunks(&text);
    let Some(first) = chunks.first() else {
        return Ok(());
    };
    let mut next = Some(tokio::spawn(test_tts_for_text(backend.clone(), first.clone())));
    for index in 0..chunks.len() {
        let audio = match next.take() {
            Some(task) => task
                .await
                .map_err(|error| format!("Niki no pudo preparar la voz: {error}"))??,
            None => break,
        };
        next = chunks
            .get(index + 1)
            .map(|chunk| tokio::spawn(test_tts_for_text(backend.clone(), chunk.clone())));
        play_validated_audio(audio).await?;
    }
    Ok(())
}

async fn play_validated_audio(audio: VoiceAudio) -> Result<(), String> {
    tokio::task::spawn_blocking(move || play_audio(audio.bytes))
        .await
        .map_err(|error| format!("Niki no pudo iniciar la reproducción: {error}"))?
}

async fn test_tts_for_text(backend: String, text: String) -> Result<VoiceAudio, String> {
    let response = backend_request(reqwest::Method::POST, format!("{backend}/voice/synthesize"))
        .json(&json!({
            "text": text,
            "language": "es-ES",
            "voice": "serena",
        }))
        .send()
        .await
        .map_err(|_| format!("No encuentro el servicio de voz en {backend}."))?;
    if !response.status().is_success() {
        return Err(format!(
            "El servicio de voz respondió HTTP {}.",
            response.status()
        ));
    }
    let payload = response.text().await.map_err(|error| error.to_string())?;
    parse_tts_response(&payload)
}

async fn test_companion(backend: String) -> Result<String, String> {
    send_chat(
        backend,
        vec![ChatMessage {
            role: "Tú",
            content: "Respondé solo con una frase corta confirmando que estás presente.".to_owned(),
        }],
    )
    .await
}
