//! Append-only archive of usage events.
//!
//! Vibe compacts session journals and deletes old records: history seen
//! once can disappear from the journals. The archive keeps every event
//! ever ingested, deduplicated by (session_id, sequence), so aggregations
//! survive compaction and session pruning. Events also record the project
//! name and model attribution, so sessions whose directory disappears
//! keep the information needed to group and price their events.
//!
//! Stored at `~/.config/miaou/events-archive.jsonl`.

use crate::scan::SessionMeta;
use crate::{SessionUsage, UsageEvent};
use std::collections::HashMap;
use std::path::PathBuf;

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq)]
pub struct ArchivedEvent {
    pub session_id: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub parent_session_id: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub project: Option<String>,
    pub sequence: u64,
    pub timestamp_ms: u64,
    pub input_tokens: u64,
    pub output_tokens: u64,
    pub cached_input_tokens: u64,
    pub total_tokens: u64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub model: Option<String>,
}

impl From<&UsageEvent> for ArchivedEvent {
    fn from(e: &UsageEvent) -> Self {
        ArchivedEvent {
            session_id: e.session_id.clone(),
            parent_session_id: e.parent_session_id.clone(),
            project: None,
            sequence: e.sequence,
            timestamp_ms: e.timestamp_ms,
            input_tokens: e.input_tokens,
            output_tokens: e.output_tokens,
            cached_input_tokens: e.cached_input_tokens,
            total_tokens: e.total_tokens,
            model: e.model.clone(),
        }
    }
}

impl ArchivedEvent {
    fn into_usage_event(self) -> UsageEvent {
        UsageEvent {
            session_id: self.session_id,
            parent_session_id: self.parent_session_id,
            sequence: self.sequence,
            timestamp_ms: self.timestamp_ms,
            input_tokens: self.input_tokens,
            output_tokens: self.output_tokens,
            cached_input_tokens: self.cached_input_tokens,
            total_tokens: self.total_tokens,
            finish_reason: String::new(),
            model: self.model,
            estimated_cost: None,
        }
    }
}

pub fn archive_path() -> PathBuf {
    if let Some(overridden) = std::env::var_os("MIAOU_ARCHIVE_PATH") {
        return PathBuf::from(overridden);
    }
    crate::budget::default_config_path()
        .parent()
        .map(|p| p.join("events-archive.jsonl"))
        .unwrap_or_else(|| PathBuf::from("events-archive.jsonl"))
}

/// Load the archive, deduplicating by (session_id, sequence). An old
/// writer can append the same event again without losing its model.
pub fn load(path: &std::path::Path) -> Vec<ArchivedEvent> {
    let raw = std::fs::read_to_string(path).unwrap_or_default();
    let mut map: HashMap<(String, u64), ArchivedEvent> = HashMap::new();
    for line in raw.lines() {
        let Ok(mut event) = serde_json::from_str::<ArchivedEvent>(line) else {
            continue;
        };
        let key = (event.session_id.clone(), event.sequence);
        if event.model.is_none() {
            event.model = map.get(&key).and_then(|previous| previous.model.clone());
        }
        map.insert(key, event);
    }
    let mut events: Vec<ArchivedEvent> = map.into_values().collect();
    events.sort_by_key(|e| (e.session_id.clone(), e.sequence));
    events
}

/// Append events new to the archive: for each session, everything with a
/// sequence above the archived watermark. Returns the number appended.
pub fn append_new(path: &std::path::Path, sessions: &[SessionUsage]) -> usize {
    let archived = load(path);
    let mut watermark: HashMap<&str, u64> = HashMap::new();
    for e in &archived {
        let entry = watermark.entry(e.session_id.as_str()).or_insert(0);
        if e.sequence > *entry {
            *entry = e.sequence;
        }
    }
    let mut new = Vec::new();
    for s in sessions {
        let project = project_of(&s.meta);
        for e in &s.events {
            if e.sequence > *watermark.get(s.meta.session_id.as_str()).unwrap_or(&0) {
                let mut record = ArchivedEvent::from(e);
                record.project.clone_from(&project);
                new.push(record);
            }
        }
    }
    append_records(path, &new);
    new.len()
}

fn append_records(path: &std::path::Path, records: &[ArchivedEvent]) {
    if !records.is_empty() {
        use std::io::Write;
        let mut out = String::new();
        for record in records {
            out.push_str(&serde_json::to_string(record).expect("archive records serialize"));
            out.push('\n');
        }
        if let Some(parent) = path.parent() {
            let _ = std::fs::create_dir_all(parent);
        }
        if let Ok(mut file) = std::fs::OpenOptions::new().create(true).append(true).open(path) {
            let _ = file.write_all(out.as_bytes());
        }
    }
}

fn project_of(meta: &SessionMeta) -> Option<String> {
    meta.cwd
        .as_deref()
        .map(|c| c.rsplit('/').next().unwrap_or(c))
        .map(str::to_owned)
}

/// Build the full session list: archive events (complete history) with
/// live session metadata where the session still exists.
pub fn merged_sessions(vibe_home: &std::path::Path) -> Vec<SessionUsage> {
    merged_sessions_with(vibe_home, &archive_path())
}

/// Same, with an explicit archive location (tests must not touch the user's
/// archive).
pub fn merged_sessions_with(
    vibe_home: &std::path::Path,
    archive: &std::path::Path,
) -> Vec<SessionUsage> {
    let mut by_session: HashMap<String, Vec<ArchivedEvent>> = HashMap::new();
    for event in load(archive) {
        by_session
            .entry(event.session_id.clone())
            .or_default()
            .push(event);
    }
    let mut live_meta = HashMap::new();
    let mut updates = Vec::new();
    for (meta, dir) in crate::scan::discover_sessions(vibe_home) {
        let (live, mut history) = crate::journal::parse_session_with_model_history(&dir, &meta);
        let records = by_session.entry(meta.session_id.clone()).or_default();
        let watermark = records.last().map_or(0, |event| event.sequence);
        let first_new = records.len();
        let project = project_of(&meta);
        records.extend(
            live.iter()
                .filter(|event| event.sequence > watermark)
                .map(|event| {
                    let mut record = ArchivedEvent::from(event);
                    record.project.clone_from(&project);
                    record
                }),
        );
        if records.iter().any(|event| event.model.is_none()) {
            let complete = history.read_published(&dir).is_some() || !dir.join("CURRENT").exists();
            for (index, event) in records.iter_mut().enumerate() {
                if event.model.is_some() {
                    continue;
                }
                // A projection can disappear during compaction. Retry on the next
                // scan rather than freezing a guess from a partial history.
                if complete {
                    event.model = history
                        .model_at(event.timestamp_ms, meta.model.as_deref())
                        .map(str::to_owned);
                }
                if index >= first_new || event.model.is_some() {
                    updates.push(event.clone());
                }
            }
        }
        live_meta.insert(meta.session_id.clone(), meta);
    }
    append_records(archive, &updates);

    let mut sessions: Vec<SessionUsage> = Vec::new();
    for (id, mut records) in by_session {
        // Old and new journal segments can overlap during a rotation.
        records.reverse();
        records.sort_by_key(|event| event.sequence);
        records.dedup_by_key(|event| event.sequence);
        let Some(first) = records.first() else {
            continue;
        };
        let mut meta = live_meta.remove(&id).unwrap_or_else(|| SessionMeta {
            session_id: id,
            cwd: first.project.as_ref().map(|project| format!("/{project}")),
            parent_session_id: first.parent_session_id.clone(),
            ..Default::default()
        });
        meta.start_time_ms.get_or_insert(first.timestamp_ms);
        let events = records
            .into_iter()
            .map(ArchivedEvent::into_usage_event)
            .collect();
        sessions.push(SessionUsage { meta, events });
    }
    sessions.sort_by_key(|s| s.meta.start_time_ms.unwrap_or(0));
    sessions
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::scan::SessionMeta;

    fn session(id: &str, seq: u64, tokens: u64) -> SessionUsage {
        SessionUsage {
            meta: SessionMeta {
                session_id: id.into(),
                cwd: Some("/work/proj-a".into()),
                start_time_ms: Some(1000),
                ..Default::default()
            },
            events: vec![UsageEvent {
                session_id: id.into(),
                parent_session_id: None,
                sequence: seq,
                timestamp_ms: 1000 + seq,
                input_tokens: tokens,
                output_tokens: 1,
                cached_input_tokens: 0,
                total_tokens: tokens + 1,
                finish_reason: "stop".into(),
                model: None,
                estimated_cost: None,
            }],
        }
    }

    fn temp() -> std::path::PathBuf {
        tempfile::tempdir().unwrap().keep()
    }

    #[test]
    fn append_then_reload_without_duplicates() {
        let dir = temp();
        let archive = dir.join("archive.jsonl");
        let live = vec![session("a", 1, 100), session("a", 2, 200), session("b", 1, 50)];
        assert_eq!(append_new(&archive, &live), 3);
        // Re-ingesting the same sessions appends nothing.
        assert_eq!(append_new(&archive, &live), 0);
        let events = load(&archive);
        assert_eq!(events.len(), 3);
        assert!(events.iter().all(|e| e.project.as_deref() == Some("proj-a")));
    }

    #[test]
    fn archive_survives_journal_loss() {
        let dir = temp();
        let archive = dir.join("archive.jsonl");
        // First ingest: two sessions.
        let live = vec![session("a", 1, 100), session("b", 5, 900)];
        append_new(&archive, &live);
        // Compaction: session b's journal records disappear entirely.
        let shrunk = vec![session("a", 1, 100)];
        append_new(&archive, &shrunk);
        let events = load(&archive);
        let total: u64 = events.iter().map(|e| e.input_tokens).sum();
        assert_eq!(total, 1000, "b's history must survive in the archive");
    }
}
