//! Session discovery: find `<vibe_home>/logs/session/unified/<uuid>/` dirs and
//! parse their `meta.json`.

use std::path::{Path, PathBuf};

/// Metadata from a session's `meta.json`.
#[derive(Debug, Clone, Default)]
pub struct SessionMeta {
    pub session_id: String,
    pub cwd: Option<String>,
    pub title: Option<String>,
    /// How `title` was set: `auto` (generated) or `manual` (`/rename`).
    pub title_source: Option<String>,
    /// Session start, unix epoch milliseconds (derived from ISO-8601 `start_time`).
    pub start_time_ms: Option<u64>,
    pub end_time_ms: Option<u64>,
    /// Last metadata save, unix epoch milliseconds (from ISO-8601 `bumped_at`).
    /// Freshness signal for "session currently active".
    pub bumped_at_ms: Option<u64>,
    /// Set when this session is a subagent run.
    pub parent_session_id: Option<String>,
    pub child_sessions: Vec<String>,
    /// Model alias active in this session, read from the latest
    /// `generations/*/runtime-state.json` (`session_metadata.active_model`).
    /// Used to price each session's tokens at its own model's rates.
    pub model: Option<String>,
}

/// Discover all sessions, returning `(meta, session_dir)` pairs sorted by start time.
pub fn discover_sessions(vibe_home: &Path) -> Vec<(SessionMeta, PathBuf)> {
    let unified = vibe_home.join("logs").join("session").join("unified");
    let mut out = Vec::new();
    let Ok(entries) = std::fs::read_dir(&unified) else {
        return out;
    };
    for entry in entries.flatten() {
        let dir = entry.path();
        if !dir.is_dir() {
            continue;
        }
        let meta_path = dir.join("meta.json");
        if !meta_path.is_file() {
            continue;
        }
        let Ok(raw) = std::fs::read_to_string(&meta_path) else {
            continue;
        };
        let Ok(v) = serde_json::from_str::<serde_json::Value>(&raw) else {
            continue;
        };
        let meta = SessionMeta {
            session_id: v
                .get("session_id")
                .and_then(|x| x.as_str())
                .unwrap_or_default()
                .to_string(),
            cwd: v.get("environment").and_then(|e| e.get("working_directory")).and_then(|x| x.as_str()).map(str::to_owned)
                .or_else(|| v.get("origin_directory").and_then(|x| x.as_str()).map(str::to_owned)),
            title: v.get("title").and_then(|x| x.as_str()).map(str::to_owned),
            title_source: v.get("title_source").and_then(|x| x.as_str()).map(str::to_owned),
            start_time_ms: iso_to_ms(v.get("start_time").and_then(|x| x.as_str())),
            end_time_ms: iso_to_ms(v.get("end_time").and_then(|x| x.as_str())),
            bumped_at_ms: iso_to_ms(v.get("bumped_at").and_then(|x| x.as_str())),
            parent_session_id: v
                .get("parent_session_id")
                .and_then(|x| x.as_str())
                .filter(|s| !s.is_empty())
                .map(str::to_owned),
            child_sessions: v
                .get("child_sessions")
                .and_then(|x| x.as_array())
                .map(|a| a.iter().filter_map(|x| x.as_str().map(str::to_owned)).collect())
                .unwrap_or_default(),
            model: read_session_model(&dir),
        };
        out.push((meta, dir));
    }
    out.sort_by_key(|(m, _)| m.start_time_ms.unwrap_or(0));
    out
}

/// Parse a subset of ISO-8601 (`2026-09-28T13:26:02.137000+00:00`) into epoch ms.
fn iso_to_ms(s: Option<&str>) -> Option<u64> {
    let s = s?;
    chrono::DateTime::parse_from_rfc3339(s)
        .ok()
        .map(|dt| dt.timestamp_millis().max(0) as u64)
}

/// Read the active model alias from the published runtime state, or the
/// newest retained state for legacy stores without a CURRENT pointer.
/// Returns `None` when no runtime state carries the field (compacted or
/// pruned sessions).
fn read_session_model(session_dir: &Path) -> Option<String> {
    if session_dir.join("CURRENT").exists() {
        let (_, generation) = crate::model_history::published_generation(session_dir)?;
        return read_runtime_model(&generation.join("runtime-state.json"));
    }
    let gens = session_dir.join("generations");
    let Ok(entries) = std::fs::read_dir(&gens) else {
        return None;
    };
    let mut states: Vec<PathBuf> = entries
        .flatten()
        .map(|e| e.path().join("runtime-state.json"))
        .filter(|p| p.is_file())
        .collect();
    states.sort();
    states.iter().rev().find_map(|state| read_runtime_model(state))
}

fn read_runtime_model(state: &Path) -> Option<String> {
    let value = crate::model_history::read_json(state)?;
    value
        .pointer("/session_metadata/active_model")?
        .as_str()
        .filter(|model| !model.is_empty())
        .map(str::to_owned)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn iso_parsing() {
        assert_eq!(
            iso_to_ms(Some("2026-09-28T13:26:02.137000+00:00")),
            Some(1790601962137)
        );
        assert_eq!(iso_to_ms(Some("garbage")), None);
        assert_eq!(iso_to_ms(None), None);
    }

    fn write_session(unified: &Path, id: &str, meta_json: &str) {
        let dir = unified.join(id);
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::write(dir.join("meta.json"), meta_json).unwrap();
    }

    #[test]
    fn discovers_and_sorts_sessions() {
        let tmp = tempfile::tempdir().unwrap();
        let unified = tmp.path().join("logs").join("session").join("unified");
        std::fs::create_dir_all(&unified).unwrap();

        write_session(
            &unified,
            "newer",
            r#"{"session_id": "newer",
                "environment": {"working_directory": "/home/me/proj-a"},
                "start_time": "2026-09-28T13:00:00+00:00",
                "end_time": "2026-09-28T14:00:00+00:00",
                "parent_session_id": null,
                "child_sessions": ["kid-1"],
                "title": "Some title",
                "title_source": "manual",
                "bumped_at": "2026-09-28T13:05:00+00:00"}"#,
        );
        write_session(
            &unified,
            "older",
            r#"{"session_id": "older",
                "environment": {"working_directory": "/home/me/proj-b"},
                "start_time": "2026-09-27T09:00:00+00:00",
                "parent_session_id": "some-parent",
                "child_sessions": []}"#,
        );
        // Decoys: no meta.json, not a directory.
        std::fs::create_dir(unified.join("no-meta")).unwrap();
        std::fs::write(unified.join("stray.txt"), "").unwrap();

        let found = discover_sessions(tmp.path());
        assert_eq!(found.len(), 2);
        assert_eq!(found[0].0.session_id, "older"); // sorted by start_time
        assert_eq!(found[1].0.session_id, "newer");

        let newer = &found[1].0;
        assert_eq!(newer.cwd.as_deref(), Some("/home/me/proj-a"));
        assert_eq!(newer.title.as_deref(), Some("Some title"));
        assert_eq!(newer.title_source.as_deref(), Some("manual"));
        assert_eq!(newer.bumped_at_ms, Some(1790600700000)); // 2026-09-28T13:05Z
        assert!(newer.parent_session_id.is_none());
        assert_eq!(newer.child_sessions, vec!["kid-1".to_string()]);
        assert_eq!(newer.start_time_ms, Some(1790600400000)); // 2026-09-28T13:00Z

        let older = &found[0].0;
        assert_eq!(older.parent_session_id.as_deref(), Some("some-parent"));
        assert!(older.title.is_none());
        assert!(older.title_source.is_none());
    }

    #[test]
    fn reads_model_from_latest_runtime_state() {
        let tmp = tempfile::tempdir().unwrap();
        let unified = tmp.path().join("logs").join("session").join("unified");
        let dir = unified.join("s1");
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::write(dir.join("meta.json"), r#"{"session_id": "s1"}"#).unwrap();

        // Older generation without model, newer with model.
        let g1 = dir.join("generations").join("0000000000000001");
        let g2 = dir.join("generations").join("0000000000000002");
        std::fs::create_dir_all(&g1).unwrap();
        std::fs::create_dir_all(&g2).unwrap();
        std::fs::write(g1.join("runtime-state.json"), r#"{"session_metadata": {}}"#).unwrap();
        std::fs::write(
            g2.join("runtime-state.json"),
            r#"{"session_metadata": {"active_model": "glm-5-3"}}"#,
        )
        .unwrap();

        let found = discover_sessions(tmp.path());
        assert_eq!(found.len(), 1);
        assert_eq!(found[0].0.model.as_deref(), Some("glm-5-3"));
    }

    #[test]
    fn model_is_none_without_runtime_state() {
        let tmp = tempfile::tempdir().unwrap();
        let unified = tmp.path().join("logs").join("session").join("unified");
        let dir = unified.join("s1");
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::write(dir.join("meta.json"), r#"{"session_id": "s1"}"#).unwrap();

        let found = discover_sessions(tmp.path());
        assert_eq!(found.len(), 1);
        assert!(found[0].0.model.is_none());
    }
}
