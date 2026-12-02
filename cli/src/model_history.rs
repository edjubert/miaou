use serde_json::Value;
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

/// Vibe writes model changes between turns as timestamped projection entries.
#[derive(Default)]
pub(crate) struct ModelHistory {
    changes: BTreeMap<u64, String>,
    initial_model: Option<String>,
}

impl ModelHistory {
    pub(crate) fn observe_record(&mut self, kind: &str, payload: &Value) {
        match kind {
            "projection_delta" | "session_relocated" => {
                for op in array(payload.get("delta")) {
                    if let Some(entry) = op.get("entry") {
                        self.observe_entry(entry);
                    }
                    self.observe_entries(op.get("entries"));
                }
            }
            "projection_advanced" => {
                self.observe_entries(payload.pointer("/snapshot/history/entries"));
            }
            _ => {}
        }
    }

    /// Load the published projection and its referenced transcript chunks.
    /// An older retained generation can establish the model before the first
    /// change. The current runtime model alone cannot establish that.
    pub(crate) fn read_published(&mut self, session_dir: &Path) -> Option<()> {
        let (sequence, generation) = published_generation(session_dir)?;
        let generations = session_dir.join("generations");
        let projection = read_json(&generation.join("projection-state.json"))?;
        self.observe_entries(projection.pointer("/snapshot/history/entries"));
        let manifest = read_json(&generation.join("manifest.json"))?;
        for chunk in array(manifest.pointer("/projection_state/chunks")) {
            let digest = chunk.as_str()?;
            if digest.len() != 64 || !digest.bytes().all(|b| b.is_ascii_hexdigit()) {
                return None;
            }
            let raw =
                std::fs::read_to_string(session_dir.join("chunks").join(format!("{digest}.json")))
                    .ok()?;
            if raw.contains("model_change") {
                let entries: Value = serde_json::from_str(&raw).ok()?;
                self.observe_entries(Some(&entries));
            }
        }
        if let Some((first_change, _)) = self.changes.first_key_value() {
            self.initial_model = std::fs::read_dir(&generations)
                .ok()?
                .flatten()
                .filter_map(|entry| {
                    let older_sequence = entry.file_name().to_str()?.parse::<u64>().ok()?;
                    if older_sequence > sequence {
                        return None;
                    }
                    let state = read_json(&entry.path().join("projection-state.json"))?;
                    let at_ms = state.pointer("/snapshot/session/updatedAt")?.as_u64()?;
                    let model = state
                        .pointer("/session_api/agent_config/completion/model")?
                        .as_str()?;
                    (at_ms < *first_change && !model.is_empty())
                        .then(|| (older_sequence, model.to_owned()))
                })
                .max_by_key(|(sequence, _)| *sequence)
                .map(|(_, model)| model);
        }
        Some(())
    }

    pub(crate) fn model_at<'a>(
        &'a self,
        timestamp_ms: u64,
        session_model: Option<&'a str>,
    ) -> Option<&'a str> {
        if self.changes.is_empty() {
            return session_model;
        }
        self.changes
            .range(..=timestamp_ms)
            .next_back()
            .map(|(_, model)| model.as_str())
            .or(self.initial_model.as_deref())
    }

    fn observe_entries(&mut self, entries: Option<&Value>) {
        for entry in array(entries) {
            self.observe_entry(entry);
        }
    }

    fn observe_entry(&mut self, entry: &Value) {
        if entry.get("type").and_then(Value::as_str) != Some("checkpoint")
            || entry.get("kind").and_then(Value::as_str) != Some("model_change")
        {
            return;
        }
        if let (Some(at_ms), Some(model)) = (
            entry.get("createdAt").and_then(Value::as_u64),
            entry.pointer("/details/model").and_then(Value::as_str),
        ) {
            if !model.is_empty() {
                self.changes.insert(at_ms, model.to_owned());
            }
        }
    }
}

fn array(value: Option<&Value>) -> impl Iterator<Item = &Value> {
    value.and_then(Value::as_array).into_iter().flatten()
}

pub(crate) fn published_generation(session_dir: &Path) -> Option<(u64, PathBuf)> {
    let current = read_json(&session_dir.join("CURRENT"))?;
    let name = current.get("generation")?.as_str()?;
    let sequence = name.parse().ok()?;
    Some((sequence, session_dir.join("generations").join(name)))
}

pub(crate) fn read_json(path: &Path) -> Option<Value> {
    serde_json::from_slice(&std::fs::read(path).ok()?).ok()
}
