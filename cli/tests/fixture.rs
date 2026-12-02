//! End-to-end tests over a synthetic `$VIBE_HOME`: discover sessions, parse
//! journals, aggregate, and estimate cost against a configured price table.

use std::path::Path;
use miaou::aggregate::{aggregate_by_project, aggregate_by_session};
use miaou::prices::VibeConfig;
use miaou::{collect_all_with_archive, scope_to_month, SessionUsage, Totals};

fn record(sequence: u64, r#type: &str, body: serde_json::Value) -> String {
    serde_json::json!({"type": r#type, "sequence": sequence, "payload": body}).to_string()
}

fn completion(sequence: u64, input: u64, output: u64, cached: u64) -> String {
    record(
        sequence,
        "action_result",
        serde_json::json!({
            "result": {
                "result": {
                    "finish_reason": "stop",
                    "usage": {
                        "input_tokens": input, "output_tokens": output,
                        "cached_input_tokens": cached,
                        "total_tokens": input + output
                    }
                },
                "type": "completion_succeeded"
            },
            "state": "succeeded"
        }),
    )
}

fn anchor(sequence: u64, ms: i64) -> String {
    record(
        sequence,
        "core_input",
        serde_json::json!({"input": {"determinism": {"time_unix_ms": ms}}}),
    )
}

fn write_session(
    unified: &Path,
    id: &str,
    cwd: &str,
    start_iso: &str,
    parent: Option<&str>,
    journal: &str,
) {
    let dir = unified.join(id);
    std::fs::create_dir_all(dir.join("journal")).unwrap();
    let meta = serde_json::json!({
        "session_id": id,
        "environment": {"working_directory": cwd},
        "start_time": start_iso,
        "parent_session_id": parent,
        "child_sessions": [],
    });
    std::fs::write(dir.join("meta.json"), meta.to_string()).unwrap();
    std::fs::write(dir.join("journal").join("0000000000000001.jsonl"), journal).unwrap();
}

fn collect(home: &std::path::Path) -> Vec<SessionUsage> {
    let archive = tempfile::tempdir().unwrap();
    collect_all_with_archive(home, &archive.path().join("events-archive.jsonl"))
}

fn synthetic_home() -> tempfile::TempDir {
    let tmp = tempfile::tempdir().unwrap();
    let unified = tmp.path().join("logs").join("session").join("unified");
    std::fs::create_dir_all(&unified).unwrap();

    write_session(
        &unified,
        "session-aaaa",
        "/home/me/alpha",
        "2026-09-28T10:00:00+00:00",
        None,
        &format!(
            "{}\n{}\n{}\n{}\n",
            anchor(1, 1790599200000),
            completion(2, 1000, 100, 500),
            anchor(3, 1790602800000),
            completion(4, 2000, 200, 1000),
        ),
    );
    write_session(
        &unified,
        "session-bbbb",
        "/home/me/beta",
        "2026-09-28T11:00:00+00:00",
        Some("session-aaaa"),
        &format!("{}\n{}\n", anchor(1, 1790602800000), completion(2, 3000, 300, 0)),
    );
    // Decoy: a directory without meta.json must be ignored.
    std::fs::create_dir_all(unified.join("decoy").join("journal")).unwrap();

    tmp
}

#[test]
fn scope_to_month_filters_and_drops_empty() {
    let home = synthetic_home();
    let sessions = collect(home.path());
    assert_eq!(sessions.len(), 2);
    // The fixture events live at 2026-09-28/29 timestamps: a different
    // month scopes everything out.
    let october = scope_to_month(&sessions, "2026-10");
    assert!(october.is_empty());
    let september = scope_to_month(&sessions, "2026-09");
    assert_eq!(september.len(), 2);
}

#[test]
fn end_to_end_collects_and_aggregates() {
    let home = synthetic_home();
    let sessions = collect(home.path());
    assert_eq!(sessions.len(), 2);

    let all: Vec<&miaou::SessionUsage> = sessions.iter().collect();
    let mut grand = Totals::default();
    for s in &all {
        grand.add(&s.totals());
    }
    assert_eq!(grand.requests, 3);
    assert_eq!(grand.input_tokens, 6000);
    assert_eq!(grand.output_tokens, 600);
    assert_eq!(grand.cached_input_tokens, 1500);
    assert_eq!(grand.total_tokens, 6600);

    // Timestamps interpolated from the nearest anchors.
    let a = sessions.iter().find(|s| s.meta.session_id == "session-aaaa").unwrap();
    assert_eq!(a.events[0].timestamp_ms, 1790599200000);
    assert_eq!(a.events[1].timestamp_ms, 1790602800000);

    // Projects.
    let projects = aggregate_by_project(&sessions);
    let find = |k: &str| projects.iter().find(|r| r.key == k).unwrap();
    assert_eq!(find("alpha").totals.requests, 2);
    assert_eq!(find("beta").totals.requests, 1);

    // Sessions: subagent flagged, newest first.
    let rows = aggregate_by_session(&sessions);
    assert_eq!(rows.len(), 2);
    assert_eq!(rows[0].session_id, "session-bbbb"); // started later
    assert!(rows[0].subagent);
    assert!(!rows[1].subagent);
}

#[test]
fn cost_estimation_uses_configured_prices() {
    let home = synthetic_home();
    let sessions = collect(home.path());

    let mut grand = Totals::default();
    for s in &sessions {
        grand.add(&s.totals());
    }
    assert!(grand.cost_usd.is_none());

    std::fs::write(
        home.path().join("config.toml"),
        r#"
active_model = "glm-5-3"

[[models]]
name = "zai-glm-5-3"
provider = "mistral"
alias = "glm-5-3"
input_price = 2.0
output_price = 6.0
cached_input_price = 0.2
"#,
    )
    .unwrap();

    let config = VibeConfig::load(home.path());
    let price = config.resolve(None).expect("active model resolves");
    let cost = price
        .cost_usd(grand.input_tokens, grand.output_tokens, grand.cached_input_tokens)
        .unwrap();
    // uncached 4500 * 2.0 + cached 1500 * 0.2 + 600 * 6.0, per million tokens.
    assert!((cost - 0.0129).abs() < 1e-9, "{cost}");
}

#[test]
fn empty_home_yields_nothing() {
    let tmp = tempfile::tempdir().unwrap();
    assert!(collect(tmp.path()).is_empty());
}

#[test]
fn prices_each_completion_across_model_switches_and_compaction() {
    use serde_json::{json, Value};
    use std::process::Command;

    let home = tempfile::tempdir().unwrap();
    let unified = home.path().join("logs/session/unified");
    let dir = unified.join("mixed-models");
    let archive = home.path().join("archive.jsonl");
    let config = home.path().join("config.toml");
    let flash_config = r#"
active_model = "flash"
[[models]]
name = "flash"
input_price = 1.0
output_price = 1.0
[[models]]
name = "standard"
input_price = 4.0
output_price = 4.0
"#;
    std::fs::write(&config, flash_config).unwrap();
    let write_json = |path: &Path, value: Value| {
        std::fs::write(path, value.to_string()).unwrap();
    };
    let change = |at_ms, model| {
        json!({
            "type": "checkpoint", "kind": "model_change",
            "createdAt": at_ms, "details": {"model": model}
        })
    };
    write_session(
        &unified,
        "mixed-models",
        "/work/mixed",
        "2026-09-28T10:00:00Z",
        None,
        &[
            anchor(6, 4700),
            completion(7, 1000, 0, 0),
            record(
                8,
                "projection_delta",
                json!({
                    "delta": [{"op": "append_entry", "entry": change(5000, "flash")}]
                }),
            ),
            anchor(9, 5100),
            completion(10, 1000, 0, 0),
        ]
        .join("\n"),
    );
    let digest = "a".repeat(64);
    std::fs::create_dir(dir.join("chunks")).unwrap();
    write_json(
        &dir.join("chunks").join(format!("{digest}.json")),
        json!([change(3000, "standard")]),
    );
    for (sequence, time, model) in [(1, 1000, "flash"), (5, 4000, "standard")] {
        let generation = dir.join(format!("generations/{sequence:016}"));
        std::fs::create_dir_all(&generation).unwrap();
        write_json(
            &generation.join("projection-state.json"),
            json!({
                "snapshot": {"session": {"updatedAt": time}, "history": {"entries": []}},
                "session_api": {"agent_config": {"completion": {"model": model}}}
            }),
        );
        write_json(
            &generation.join("runtime-state.json"),
            json!({
                "session_metadata": {"active_model": model}
            }),
        );
    }
    write_json(
        &dir.join("CURRENT"),
        json!({"generation": "0000000000000005", "snapshot_sequence": 5}),
    );
    write_json(
        &dir.join("generations/0000000000000005/manifest.json"),
        json!({
            "projection_state": {"chunks": [digest]}
        }),
    );
    let legacy_event = |sequence, time| {
        json!({
            "session_id": "mixed-models", "sequence": sequence, "timestamp_ms": time,
            "input_tokens": 1000, "output_tokens": 0, "cached_input_tokens": 0, "total_tokens": 1000,
        })
    };
    std::fs::write(
        &archive,
        format!("{}\n{}\n", legacy_event(2, 2000), legacy_event(4, 4000)),
    )
    .unwrap();

    let run = |args: &[&str]| -> Value {
        let output = Command::new(env!("CARGO_BIN_EXE_miaou"))
            .args(["--vibe-home", home.path().to_str().unwrap(), "--json"])
            .args(args)
            .env("XDG_CONFIG_HOME", home.path())
            .env("MIAOU_ARCHIVE_PATH", &archive)
            .output()
            .unwrap();
        assert!(
            output.status.success(),
            "{}",
            String::from_utf8_lossy(&output.stderr)
        );
        serde_json::from_slice(&output.stdout).unwrap()
    };
    let summary = run(&["summary"]);
    assert_eq!(summary["totals"]["requests"], 4);
    assert!((summary["totals"]["cost_usd"].as_f64().unwrap() - 0.010).abs() < 1e-10);
    assert_eq!(
        summary["daily"][0]["cost_usd"],
        summary["totals"]["cost_usd"]
    );
    let events = run(&["events"]);
    let models: Vec<_> = events
        .as_array()
        .unwrap()
        .iter()
        .map(|event| event["model"].as_str().unwrap())
        .collect();
    assert_eq!(models, ["flash", "standard", "standard", "flash"]);

    std::fs::remove_dir_all(&dir).unwrap();
    std::fs::write(
        &config,
        flash_config.replace("active_model = \"flash\"", "active_model = \"standard\""),
    )
    .unwrap();
    assert_eq!(run(&["summary"])["totals"], summary["totals"]);
    let override_summary = run(&["summary", "--model", "standard"]);
    assert!((override_summary["totals"]["cost_usd"].as_f64().unwrap() - 0.016).abs() < 1e-10);
}
