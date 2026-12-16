use std::env;
use std::io::Cursor;
use std::path::PathBuf;
use std::sync::{Arc, Mutex};

use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{SampleFormat, Stream};
use rodio::{Decoder, OutputStream, Sink};
use serde_json::Value;
use whisper_rs::{FullParams, SamplingStrategy, WhisperContext, WhisperContextParameters};

pub const WHISPER_SAMPLE_RATE: u32 = 16_000;

pub struct CapturedAudio {
    pcm: Vec<i16>,
    sample_rate: u32,
}

pub fn is_silence_hallucination(text: &str) -> bool {
    let normalized = text
        .trim()
        .to_lowercase()
        .chars()
        .filter(|character| character.is_alphanumeric() || character.is_whitespace())
        .collect::<String>()
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ");
    matches!(
        normalized.as_str(),
        "" | "gracias" | "gracias por ver el video" | "thanks for watching" | "amara org"
    )
}

pub struct MicrophoneCapture {
    pub device_name: String,
    meter_cursor: usize,
    stream: Stream,
    samples: Arc<Mutex<Vec<i16>>>,
    sample_rate: u32,
}

impl MicrophoneCapture {
    pub fn level(&mut self) -> f32 {
        let Ok(samples) = self.samples.try_lock() else {
            return 0.0;
        };
        let start = self.meter_cursor.max(
            samples
                .len()
                .saturating_sub((self.sample_rate / 10) as usize),
        );
        self.meter_cursor = samples.len();
        signal_level(&samples[start..])
    }

    pub fn start() -> Result<Self, String> {
        let host = cpal::default_host();
        let device = host.default_input_device().ok_or_else(|| {
            "No encuentro un micrófono predeterminado. Conectá uno o elegilo en Configuración del Sistema > Sonido > Entrada."
                .to_owned()
        })?;
        let config = device.default_input_config().map_err(|error| {
            format!(
                "No pude abrir el micrófono. Permití a Niki usarlo en Configuración del Sistema > Privacidad y seguridad > Micrófono. Detalle: {error}"
            )
        })?;
        let sample_rate = config.sample_rate().0;
        let channels = usize::from(config.channels());
        let samples = Arc::new(Mutex::new(Vec::new()));
        let error_handler = |error| eprintln!("Niki microphone stream error: {error}");
        let stream_config = config.config();

        let stream = match config.sample_format() {
            SampleFormat::F32 => {
                let samples = Arc::clone(&samples);
                device.build_input_stream(
                    &stream_config,
                    move |input: &[f32], _| push_mono_f32(input, channels, &samples),
                    error_handler,
                    None,
                )
            }
            SampleFormat::I16 => {
                let samples = Arc::clone(&samples);
                device.build_input_stream(
                    &stream_config,
                    move |input: &[i16], _| push_mono_i16(input, channels, &samples),
                    error_handler,
                    None,
                )
            }
            SampleFormat::U16 => {
                let samples = Arc::clone(&samples);
                device.build_input_stream(
                    &stream_config,
                    move |input: &[u16], _| push_mono_u16(input, channels, &samples),
                    error_handler,
                    None,
                )
            }
            format => {
                return Err(format!(
                    "El micrófono usa un formato no compatible: {format:?}"
                ));
            }
        }
        .map_err(|error| format!("No pude iniciar el micrófono: {error}"))?;
        stream
            .play()
            .map_err(|error| format!("No pude empezar a escuchar el micrófono: {error}"))?;

        Ok(Self {
            device_name: device
                .name()
                .unwrap_or_else(|_| "Micrófono sin nombre".into()),
            meter_cursor: 0,
            stream,
            samples,
            sample_rate,
        })
    }

    pub fn finish(self) -> CapturedAudio {
        let Self {
            stream,
            samples,
            sample_rate,
            ..
        } = self;
        drop(stream);
        let samples = samples
            .lock()
            .map(|samples| samples.clone())
            .unwrap_or_default();
        CapturedAudio {
            pcm: samples,
            sample_rate,
        }
    }
}

pub fn detected_microphone() -> Result<String, String> {
    let device = cpal::default_host()
        .default_input_device()
        .ok_or_else(|| "No hay micrófono predeterminado. Revisá Sonido > Entrada.".to_owned())?;
    device
        .name()
        .map_err(|e| format!("No pude leer el nombre del micrófono: {e}"))
}

pub fn signal_level(samples: &[i16]) -> f32 {
    if samples.is_empty() {
        return 0.0;
    }
    (samples
        .iter()
        .map(|s| (f32::from(*s) / 32768.0).powi(2))
        .sum::<f32>()
        / samples.len() as f32)
        .sqrt()
}

pub fn transcribe_with_local_whisper(audio: CapturedAudio) -> Result<String, String> {
    if audio.pcm.len() < (audio.sample_rate / 4) as usize {
        return Err(
            "No escuché palabras. Mantené pulsado un poco más y hablá cerca del micrófono."
                .to_owned(),
        );
    }
    let peak = audio
        .pcm
        .iter()
        .map(|sample| i32::from(*sample).unsigned_abs())
        .max()
        .unwrap_or_default();
    if peak < 300 {
        return Err(
            "No detecté suficiente voz. Revisá el nivel de entrada de tu micrófono.".to_owned(),
        );
    }

    let model = local_whisper_model_path();
    if !model.is_file() {
        return Err(format!(
            "No encuentro el modelo local de Whisper en {}.",
            model.display()
        ));
    }
    let model_path = model.to_string_lossy();
    let context = WhisperContext::new_with_params(&model_path, WhisperContextParameters::default())
        .map_err(|error| format!("No pude cargar Whisper local: {error}"))?;
    let mut state = context
        .create_state()
        .map_err(|error| format!("No pude iniciar Whisper local: {error}"))?;
    let mut params = FullParams::new(SamplingStrategy::Greedy { best_of: 1 });
    params.set_language(Some("es"));
    params.set_translate(false);
    params.set_no_context(true);
    params.set_suppress_blank(true);
    params.set_print_special(false);
    params.set_print_progress(false);
    params.set_print_realtime(false);
    params.set_print_timestamps(false);
    let samples = resample_to_whisper_rate(&audio.pcm, audio.sample_rate);
    state
        .full(params, &samples)
        .map_err(|error| format!("Whisper local no pudo transcribir el audio: {error}"))?;
    let text = state
        .as_iter()
        .filter_map(|segment| segment.to_str().ok().map(str::to_owned))
        .collect::<String>()
        .trim()
        .to_owned();
    if text.is_empty() || is_silence_hallucination(&text) {
        return Err(
            "No escuché palabras claras. Intentá hablar un poco más cerca del micrófono."
                .to_owned(),
        );
    }
    Ok(text)
}

fn local_whisper_model_path() -> PathBuf {
    env::var_os("NIKI_WHISPER_MODEL")
        .map(PathBuf::from)
        .unwrap_or_else(|| {
            PathBuf::from(env!("CARGO_MANIFEST_DIR"))
                .join("../backend/whisper/models/ggml-base.bin")
        })
}

pub fn play_audio(bytes: Vec<u8>) -> Result<(), String> {
    let (_stream, handle) = OutputStream::try_default()
        .map_err(|error| format!("No encuentro una salida de audio: {error}"))?;
    let sink = Sink::try_new(&handle)
        .map_err(|error| format!("No pude preparar la salida de audio: {error}"))?;
    let source = Decoder::new(Cursor::new(bytes))
        .map_err(|error| format!("Niki recibió audio de voz inválido: {error}"))?;
    sink.append(source);
    sink.sleep_until_end();
    Ok(())
}

fn push_mono_i16(input: &[i16], channels: usize, samples: &Arc<Mutex<Vec<i16>>>) {
    if let Ok(mut output) = samples.lock() {
        output.extend(
            input
                .chunks(channels.max(1))
                .filter_map(|frame| frame.first().copied()),
        );
    }
}

fn push_mono_u16(input: &[u16], channels: usize, samples: &Arc<Mutex<Vec<i16>>>) {
    if let Ok(mut output) = samples.lock() {
        output.extend(
            input
                .chunks(channels.max(1))
                .filter_map(|frame| frame.first().copied())
                .map(|sample| (i32::from(sample) - 32_768) as i16),
        );
    }
}

fn push_mono_f32(input: &[f32], channels: usize, samples: &Arc<Mutex<Vec<i16>>>) {
    if let Ok(mut output) = samples.lock() {
        output.extend(
            input
                .chunks(channels.max(1))
                .filter_map(|frame| frame.first().copied())
                .map(|sample| (sample.clamp(-1.0, 1.0) * f32::from(i16::MAX)) as i16),
        );
    }
}

pub fn encode_pcm16_wav(samples: &[i16], sample_rate: u32) -> Vec<u8> {
    let data_len = u32::try_from(samples.len() * 2).unwrap_or(u32::MAX);
    let file_len = 36_u32.saturating_add(data_len);
    let byte_rate = sample_rate.saturating_mul(2);
    let mut wav = Vec::with_capacity(44 + samples.len() * 2);

    wav.extend_from_slice(b"RIFF");
    wav.extend_from_slice(&file_len.to_le_bytes());
    wav.extend_from_slice(b"WAVEfmt ");
    wav.extend_from_slice(&16_u32.to_le_bytes());
    wav.extend_from_slice(&1_u16.to_le_bytes());
    wav.extend_from_slice(&1_u16.to_le_bytes());
    wav.extend_from_slice(&sample_rate.to_le_bytes());
    wav.extend_from_slice(&byte_rate.to_le_bytes());
    wav.extend_from_slice(&2_u16.to_le_bytes());
    wav.extend_from_slice(&16_u16.to_le_bytes());
    wav.extend_from_slice(b"data");
    wav.extend_from_slice(&data_len.to_le_bytes());
    for sample in samples {
        wav.extend_from_slice(&sample.to_le_bytes());
    }
    wav
}

pub fn resample_to_whisper_rate(samples: &[i16], source_rate: u32) -> Vec<f32> {
    if samples.is_empty() || source_rate == 0 {
        return Vec::new();
    }
    if source_rate == WHISPER_SAMPLE_RATE {
        return samples
            .iter()
            .map(|sample| f32::from(*sample) / f32::from(i16::MAX))
            .collect();
    }

    let length = ((samples.len() as u64 * u64::from(WHISPER_SAMPLE_RATE))
        .div_ceil(u64::from(source_rate))) as usize;
    (0..length)
        .map(|index| {
            let source_position =
                index as f64 * f64::from(source_rate) / f64::from(WHISPER_SAMPLE_RATE);
            let lower = source_position.floor() as usize;
            let upper = lower.saturating_add(1).min(samples.len() - 1);
            let fraction = (source_position - lower as f64) as f32;
            let low = f32::from(samples[lower.min(samples.len() - 1)]);
            let high = f32::from(samples[upper]);
            (low + (high - low) * fraction) / f32::from(i16::MAX)
        })
        .collect()
}

pub fn parse_stt_response(payload: &str) -> Result<String, String> {
    let response: Value = serde_json::from_str(payload)
        .map_err(|_| "La respuesta de transcripción no es JSON válido.".to_owned())?;
    if response.get("ok").and_then(Value::as_bool) != Some(true) {
        return Err(response
            .get("error")
            .and_then(Value::as_str)
            .filter(|error| !error.trim().is_empty())
            .unwrap_or("Niki no pudo transcribir el audio.")
            .to_owned());
    }

    let text = response
        .get("text")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|text| !text.is_empty())
        .ok_or_else(|| {
            "No escuché palabras. Intentá hablar un poco más cerca del micrófono.".to_owned()
        })?;
    Ok(text.to_owned())
}
