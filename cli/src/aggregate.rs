//! Aggregation of usage events.

use crate::dates::{local_ym, local_ymd};
use crate::models::ModelIdentity;
use crate::{SessionUsage, UsageEvent};
use chrono::{DateTime, Local, TimeZone};

/// Token totals (and optionally cost) over a set of events.
#[derive(Debug, Clone, Default, PartialEq, serde::Serialize)]
pub struct Totals {
    pub requests: u64,
    pub input_tokens: u64,
    pub output_tokens: u64,
    pub cached_input_tokens: u64,
    pub total_tokens: u64,
    /// Estimated cost in the display currency (the field name is historical).
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cost_usd: Option<f64>,
}

impl Totals {
    pub fn from_events<'a>(events: impl Iterator<Item = &'a UsageEvent>) -> Self {
        let mut t = Totals::default();
        for e in events {
            t.add_event(e);
        }
        t
    }

    fn add_event(&mut self, event: &UsageEvent) {
        self.requests += 1;
        self.input_tokens += event.input_tokens;
        self.output_tokens += event.output_tokens;
        self.cached_input_tokens += event.cached_input_tokens;
        self.total_tokens += event.total_tokens;
        if let Some(cost) = event.estimated_cost {
            *self.cost_usd.get_or_insert(0.0) += cost;
        }
    }

    pub fn add(&mut self, other: &Totals) {
        self.requests += other.requests;
        self.input_tokens += other.input_tokens;
        self.output_tokens += other.output_tokens;
        self.cached_input_tokens += other.cached_input_tokens;
        self.total_tokens += other.total_tokens;
        self.cost_usd = match (self.cost_usd, other.cost_usd) {
            (Some(a), Some(b)) => Some(a + b),
            (Some(a), None) | (None, Some(a)) => Some(a),
            (None, None) => None,
        };
    }
}

/// A named aggregation row.
#[derive(Debug, Clone, serde::Serialize)]
pub struct Row {
    pub key: String,
    pub sessions: u64,
    #[serde(flatten)]
    pub totals: Totals,
}

pub fn event_time(e: &UsageEvent) -> DateTime<Local> {
    Local
        .timestamp_millis_opt(e.timestamp_ms as i64)
        .single()
        .unwrap_or_else(Local::now)
}

/// Aggregate all events by a period key (e.g. `YYYY-MM-DD`, `YYYY-MM`).
/// `sessions` counts, per bucket, the number of distinct sessions active in it.
pub fn aggregate_by_period(
    sessions: &[SessionUsage],
    key_of: impl Fn(u64) -> String,
) -> Vec<Row> {
    let mut rows: std::collections::BTreeMap<String, Row> = Default::default();
    for s in sessions {
        let mut seen = std::collections::HashSet::new();
        for e in &s.events {
            let key = key_of(e.timestamp_ms);
            let row = rows.entry(key.clone()).or_insert_with(|| Row {
                key: key.clone(),
                sessions: 0,
                totals: Totals::default(),
            });
            if seen.insert(key) {
                row.sessions += 1;
            }
            row.totals.add_event(e);
        }
    }
    rows.into_values().collect()
}

/// Aggregate all events by local calendar day.
pub fn aggregate_daily(sessions: &[SessionUsage]) -> Vec<Row> {
    aggregate_by_period(sessions, local_ymd)
}

/// Aggregate all events by local calendar month (`YYYY-MM`).
/// This is the "reset" view for monthly plans: each month starts at zero.
pub fn aggregate_monthly(sessions: &[SessionUsage]) -> Vec<Row> {
    aggregate_by_period(sessions, local_ym)
}

/// Per-project aggregate row. Sessions are grouped by git remote when the
/// working directory is a git repo with a remote, else by directory basename.
#[derive(Debug, Clone, serde::Serialize)]
pub struct ProjectRow {
    pub key: String,
    /// Raw git remote URL of the group, when it is a git repo.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub remote: Option<String>,
    /// Paths of linked worktrees used by the group's sessions.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub worktrees: Vec<String>,
    pub sessions: u64,
    #[serde(flatten)]
    pub totals: Totals,
}

/// Aggregate by project: git remote source when the session's working
/// directory is a git repo, else the directory basename.
pub fn aggregate_by_project(sessions: &[SessionUsage]) -> Vec<ProjectRow> {
    let mut rows: std::collections::BTreeMap<String, ProjectRow> = Default::default();
    for s in sessions {
        let cwd = s.meta.cwd.as_deref();
        let info = cwd.and_then(crate::git::git_info);
        let key = info
            .as_ref()
            .and_then(|g| g.remote_key.clone())
            .or_else(|| cwd.map(|c| c.rsplit('/').next().unwrap_or(c).to_string()))
            .unwrap_or_else(|| "(unknown)".to_string());
        let row = rows.entry(key.clone()).or_insert_with(|| ProjectRow {
            key,
            remote: info.as_ref().and_then(|g| g.remote.clone()),
            worktrees: Vec::new(),
            sessions: 0,
            totals: Totals::default(),
        });
        if let Some(worktree) = info.as_ref().and_then(|g| g.worktree.as_ref()) {
            let path = worktree.to_string_lossy().to_string();
            if !row.worktrees.contains(&path) {
                row.worktrees.push(path);
            }
        }
        row.sessions += 1;
        let t = s.totals();
        row.totals.add(&t);
    }
    rows.into_values().collect()
}

/// Per-session rows, newest first.
pub fn aggregate_by_session(sessions: &[SessionUsage]) -> Vec<SessionRow> {
    let mut rows: Vec<SessionRow> = sessions
        .iter()
        .map(|s| SessionRow {
            session_id: s.meta.session_id.clone(),
            short_id: s.meta.session_id[..8.min(s.meta.session_id.len())].to_string(),
            project: s
                .meta
                .cwd
                .as_deref()
                .map(|c| c.rsplit('/').next().unwrap_or(c))
                .unwrap_or("(unknown)")
                .to_string(),
            title: s.meta.title.clone(),
            title_source: s.meta.title_source.clone(),
            active: false, // set by the caller from status::active_sessions
            subagent: s.meta.parent_session_id.is_some(),
            started_ms: s.meta.start_time_ms,
            totals: s.totals(),
        })
        .filter(|r| r.totals.requests > 0)
        .collect();
    rows.sort_by_key(|r| std::cmp::Reverse(r.started_ms.unwrap_or(0)));
    rows
}

/// Per-session aggregate row (session metadata joined with totals).
#[derive(Debug, Clone, serde::Serialize)]
pub struct SessionRow {
    pub session_id: String,
    pub short_id: String,
    pub project: String,
    pub title: Option<String>,
    pub title_source: Option<String>,
    /// Whether the session's OS lock is currently held (it is running).
    pub active: bool,
    pub subagent: bool,
    pub started_ms: Option<u64>,
    #[serde(flatten)]
    pub totals: Totals,
}

/// One model's consumption over a set of events.
#[derive(Debug, Clone, serde::Serialize)]
pub struct ModelRow {
    /// Grouping key, shared by every spelling of the same model.
    pub key: String,
    /// Display label: Vibe's alias when the config declares the model,
    /// else the label the journal held. Empty when no model was recorded.
    pub label: String,
    #[serde(flatten)]
    pub totals: Totals,
}

/// One day of per-model consumption, for the model heatmap.
#[derive(Debug, Clone, serde::Serialize)]
pub struct DayModelsRow {
    pub day: String,
    /// Biggest consumer first; empty for a day without usage.
    pub models: Vec<ModelRow>,
}

/// Accumulator keyed by model identity.
#[derive(Default)]
struct ModelRows {
    rows: std::collections::HashMap<String, ModelRow>,
}

impl ModelRows {
    fn add(&mut self, event: &UsageEvent, identity: &ModelIdentity) {
        let row = self.rows.entry(identity.key.clone()).or_insert_with(|| ModelRow {
            key: identity.key.clone(),
            label: identity.label.clone(),
            totals: Totals::default(),
        });
        row.totals.add_event(event);
    }

    /// Biggest consumer first, then by requests, then by key so the order
    /// never depends on the hash map.
    fn sorted(self) -> Vec<ModelRow> {
        let mut rows: Vec<ModelRow> = self.rows.into_values().collect();
        rows.sort_by(|a, b| {
            b.totals
                .total_tokens
                .cmp(&a.totals.total_tokens)
                .then_with(|| b.totals.requests.cmp(&a.totals.requests))
                .then_with(|| a.key.cmp(&b.key))
        });
        rows
    }
}

/// Per-model totals, biggest first. `identity` maps a journal label to its
/// bucket (see `models::identity`), so the alias, canonical and versioned
/// names of one model share a row.
pub fn aggregate_by_model(
    sessions: &[SessionUsage],
    identity: impl Fn(Option<&str>) -> ModelIdentity,
) -> Vec<ModelRow> {
    let mut rows = ModelRows::default();
    for event in sessions.iter().flat_map(|s| &s.events) {
        rows.add(event, &identity(event.model.as_deref()));
    }
    rows.sorted()
}

/// Per-day per-model totals over an explicit day axis (oldest first). Days
/// without usage come back with an empty model list, so the caller always
/// gets one row per requested day and can draw a continuous grid.
pub fn aggregate_daily_by_model(
    sessions: &[SessionUsage],
    days: &[String],
    identity: impl Fn(Option<&str>) -> ModelIdentity,
) -> Vec<DayModelsRow> {
    let wanted: std::collections::HashSet<&str> = days.iter().map(String::as_str).collect();
    let mut by_day: std::collections::BTreeMap<String, ModelRows> = Default::default();
    for event in sessions.iter().flat_map(|s| &s.events) {
        let day = local_ymd(event.timestamp_ms);
        if !wanted.contains(day.as_str()) {
            continue;
        }
        by_day
            .entry(day)
            .or_default()
            .add(event, &identity(event.model.as_deref()));
    }
    days.iter()
        .map(|day| DayModelsRow {
            day: day.clone(),
            models: by_day.remove(day).map(ModelRows::sorted).unwrap_or_default(),
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::scan::SessionMeta;

    fn event(ts: u64, input: u64, output: u64) -> UsageEvent {
        UsageEvent {
            session_id: "s".into(),
            parent_session_id: None,
            sequence: 0,
            timestamp_ms: ts,
            input_tokens: input,
            output_tokens: output,
            cached_input_tokens: 0,
            total_tokens: input + output,
            finish_reason: "stop".into(),
            model: None,
            estimated_cost: None,
        }
    }

    fn session(id: &str, cwd: Option<&str>, start: u64, events: Vec<UsageEvent>) -> SessionUsage {
        SessionUsage {
            meta: SessionMeta {
                session_id: id.into(),
                cwd: cwd.map(str::to_owned),
                start_time_ms: Some(start),
                parent_session_id: None,
                ..Default::default()
            },
            events,
        }
    }

    #[test]
    fn totals_sum_tokens() {
        let evs = [event(0, 100, 10), event(0, 50, 5)];
        let t = Totals::from_events(evs.iter());
        assert_eq!(t.requests, 2);
        assert_eq!(t.input_tokens, 150);
        assert_eq!(t.output_tokens, 15);
        assert_eq!(t.total_tokens, 165);
        assert_eq!(t.cached_input_tokens, 0);
    }

    #[test]
    fn add_merges_cost_when_both_sides_priced() {
        let mut a = Totals { requests: 1, cost_usd: Some(0.5), ..Default::default() };
        let b = Totals { requests: 2, cost_usd: Some(1.5), ..Default::default() };
        a.add(&b);
        assert_eq!(a.requests, 3);
        assert_eq!(a.cost_usd, Some(2.0));

        // One side unpriced keeps the priced value.
        let mut c = Totals::default();
        c.add(&b);
        assert_eq!(c.cost_usd, Some(1.5));

        let mut d = Totals { cost_usd: Some(1.0), ..Default::default() };
        d.add(&Totals::default());
        assert_eq!(d.cost_usd, Some(1.0));
    }

    #[test]
    fn daily_groups_by_local_date_and_counts_sessions() {
        // Local noons: stable within a calendar day in any timezone
        // (DST transitions happen at night, never between noon hours).
        let noon = |days_ahead: i64| {
            let date = chrono::Local::now().date_naive() + chrono::Duration::days(days_ahead);
            let naive = date.and_hms_opt(12, 0, 0).unwrap();
            naive
                .and_local_timezone(chrono::Local)
                .single()
                .unwrap()
                .timestamp_millis() as u64
        };
        let noon0 = noon(0);
        let noon2 = noon(2);

        let a = session("a", None, noon0, vec![event(noon0, 10, 1), event(noon0 + 3_600_000, 20, 2)]);
        let b = session("b", None, noon0, vec![event(noon0, 30, 3)]);
        let c = session("c", None, noon2, vec![event(noon2, 40, 4)]);

        let rows = aggregate_daily(&[a, b, c]);
        let by_key: std::collections::BTreeMap<_, _> =
            rows.iter().map(|r| (r.key.clone(), r.clone())).collect();

        // Day of noon0: sessions a and b, 3 requests.
        let row0 = &by_key[&local_ymd(noon0)];
        assert_eq!(row0.sessions, 2);
        assert_eq!(row0.totals.requests, 3);
        assert_eq!(row0.totals.input_tokens, 60);
        assert_eq!(row0.totals.output_tokens, 6);

        // Day of noon2: session c alone. noon1 has no events, so only 2 buckets.
        let row2 = &by_key[&local_ymd(noon2)];
        assert_eq!(row2.sessions, 1);
        assert_eq!(row2.totals.requests, 1);
        assert_eq!(rows.len(), 2);
    }

    #[test]
    fn monthly_buckets_reset_at_month_boundaries() {
        use chrono::Datelike;
        // Local noons on the 1st of two consecutive months.
        let noon_first = |months_ahead: i64| {
            let today = chrono::Local::now().date_naive();
            let date = today
                .with_day(1)
                .unwrap()
                .checked_add_months(chrono::Months::new(months_ahead as u32))
                .unwrap();
            let naive = date.and_hms_opt(12, 0, 0).unwrap();
            naive
                .and_local_timezone(chrono::Local)
                .single()
                .unwrap()
                .timestamp_millis() as u64
        };
        let this_month = noon_first(0);
        let next_month = noon_first(1);

        // Same session spanning two months: requests split per month,
        // and each month bucket counts the session once.
        let a = session("a", None, this_month, vec![
            event(this_month, 10, 1),
            event(this_month + 3_600_000, 20, 2),
            event(next_month, 40, 4),
        ]);
        let rows = aggregate_monthly(std::slice::from_ref(&a));
        assert_eq!(rows.len(), 2);

        let m0 = rows.iter().find(|r| r.key == local_ym(this_month)).unwrap();
        assert_eq!(m0.sessions, 1);
        assert_eq!(m0.totals.requests, 2);
        assert_eq!(m0.totals.input_tokens, 30);
        assert_eq!(m0.totals.output_tokens, 3);

        let m1 = rows.iter().find(|r| r.key == local_ym(next_month)).unwrap();
        assert_eq!(m1.sessions, 1);
        assert_eq!(m1.totals.requests, 1);
        assert_eq!(m1.totals.input_tokens, 40);

        // A second session in the same month bumps the session count only there.
        let b = session("b", None, this_month, vec![event(this_month, 50, 5)]);
        let rows = aggregate_monthly(&[a, b]);
        let m0 = rows.iter().find(|r| r.key == local_ym(this_month)).unwrap();
        assert_eq!(m0.sessions, 2);
        assert_eq!(m0.totals.requests, 3);
    }

    #[test]
    fn projects_use_cwd_basename_and_unknown_fallback() {
        let a = session("a", Some("/home/me/proj-x"), 0, vec![event(0, 10, 1)]);
        let b = session("b", Some("/home/me/proj-x/sub"), 0, vec![event(0, 20, 2)]);
        let c = session("c", None, 0, vec![event(0, 30, 3)]);

        let rows = aggregate_by_project(&[a, b, c]);
        let find = |k: &str| rows.iter().find(|r| r.key == k).unwrap();

        assert_eq!(find("proj-x").sessions, 1);
        assert_eq!(find("proj-x").totals.input_tokens, 10);
        assert_eq!(find("sub").sessions, 1); // basename, not path
        assert_eq!(find("(unknown)").totals.input_tokens, 30);
    }

    #[test]
    fn projects_group_by_git_remote_and_list_worktrees() {
        let tmp = tempfile::tempdir().unwrap();
        let repo = tmp.path().join("miaou");
        std::fs::create_dir_all(repo.join(".git")).unwrap();
        std::fs::write(
            repo.join(".git/config"),
            "[remote \"origin\"]\n\turl = git@github.com:edjubert/miaou.git\n",
        )
        .unwrap();
        // A linked worktree of the same repo.
        let wt = tmp.path().join("miaou-wt-8809");
        std::fs::create_dir_all(&wt).unwrap();
        let gitdir = repo.join(".git/worktrees/wt-8809");
        std::fs::create_dir_all(&gitdir).unwrap();
        std::fs::write(wt.join(".git"), format!("gitdir: {}\n", gitdir.display())).unwrap();

        let main = session("a", Some(repo.to_str().unwrap()), 0, vec![event(0, 10, 1)]);
        let sub = session("b", Some(repo.join("app").to_str().unwrap()), 0, vec![event(0, 20, 2)]);
        let in_wt = session("c", Some(wt.to_str().unwrap()), 0, vec![event(0, 30, 3)]);
        let plain = session("d", Some("/home/me/not-a-repo"), 0, vec![event(0, 40, 4)]);

        let rows = aggregate_by_project(&[main, sub, in_wt, plain]);
        let find = |k: &str| rows.iter().find(|r| r.key == k).unwrap();

        // The repo, its subdirectory and its worktree merge into one row
        // keyed by the normalized remote.
        let group = find("github.com/edjubert/miaou");
        assert_eq!(group.sessions, 3);
        assert_eq!(group.totals.input_tokens, 60);
        assert_eq!(
            group.remote.as_deref(),
            Some("git@github.com:edjubert/miaou.git")
        );
        assert_eq!(group.worktrees, vec![wt.to_string_lossy().to_string()]);
        // Non-git directories keep the basename fallback.
        assert_eq!(find("not-a-repo").sessions, 1);
    }

    #[test]
    fn session_rows_skip_empty_and_sort_newest_first() {
        let older = session("older", Some("/p/aaa"), 100, vec![event(100, 10, 1)]);
        let newer = session("newer", Some("/p/bbb"), 200, vec![event(200, 20, 2)]);
        let empty = session("empty", Some("/p/ccc"), 300, vec![]);

        let mut rows = aggregate_by_session(&[older, newer, empty]);
        assert_eq!(rows.len(), 2); // empty session filtered out
        rows.sort_by_key(|r| std::cmp::Reverse(r.started_ms.unwrap_or(0)));
        assert_eq!(rows[0].session_id, "newer");
        assert_eq!(rows[0].project, "bbb");
        assert_eq!(rows[0].totals.requests, 1);
        assert!(!rows[0].subagent);
    }

    #[test]
    fn session_row_flags_subagent() {
        let mut s = session("kid", Some("/p"), 0, vec![event(0, 1, 1)]);
        s.meta.parent_session_id = Some("parent".into());
        let rows = aggregate_by_session(&[s]);
        assert!(rows[0].subagent);
        assert_eq!(rows[0].short_id, "kid");
    }

    #[test]
    fn session_row_carries_title_source_and_defaults_inactive() {
        let mut s = session("s", Some("/p"), 0, vec![event(0, 1, 1)]);
        s.meta.title = Some("My title".into());
        s.meta.title_source = Some("manual".into());
        let rows = aggregate_by_session(&[s]);
        assert_eq!(rows[0].title.as_deref(), Some("My title"));
        assert_eq!(rows[0].title_source.as_deref(), Some("manual"));
        assert!(!rows[0].active);
    }

    /// Two labels of one model, plus an unlabelled completion.
    fn model_event(ts: u64, model: Option<&str>, input: u64, cost: f64) -> UsageEvent {
        UsageEvent {
            model: model.map(str::to_owned),
            estimated_cost: Some(cost),
            ..event(ts, input, 0)
        }
    }

    fn identity(raw: Option<&str>) -> ModelIdentity {
        match raw {
            Some("Le Chonk") | Some("mistral-large-4") => ModelIdentity {
                key: "le-chonk".into(),
                label: "Le Chonk".into(),
            },
            Some(other) => ModelIdentity { key: other.into(), label: other.into() },
            None => ModelIdentity { key: "unknown".into(), label: String::new() },
        }
    }

    #[test]
    fn model_rows_group_every_spelling_and_sort_by_tokens() {
        let s = session(
            "s",
            Some("/p"),
            0,
            vec![
                model_event(0, Some("Le Chonk"), 100, 1.0),
                model_event(0, Some("mistral-large-4"), 300, 2.0),
                model_event(0, Some("GLM-5.3"), 50, 0.5),
                model_event(0, None, 10, 0.25),
            ],
        );
        let rows = aggregate_by_model(&[s], identity);
        assert_eq!(rows.len(), 3);
        // Biggest consumer first: the two Le Chonk labels merged.
        assert_eq!(rows[0].key, "le-chonk");
        assert_eq!(rows[0].label, "Le Chonk");
        assert_eq!(rows[0].totals.requests, 2);
        assert_eq!(rows[0].totals.total_tokens, 400);
        assert!((rows[0].totals.cost_usd.unwrap() - 3.0).abs() < 1e-9);
        assert_eq!(rows[1].key, "GLM-5.3");
        // Unattributed usage keeps an empty label: the UI localizes it.
        assert_eq!(rows[2].key, "unknown");
        assert_eq!(rows[2].label, "");
        assert_eq!(rows[2].totals.requests, 1);
    }

    #[test]
    fn daily_model_rows_follow_the_day_axis() {
        let today = local_ymd(0); // epoch: a real date, used as the axis day
        let s = session(
            "s",
            Some("/p"),
            0,
            vec![
                model_event(0, Some("Le Chonk"), 100, 1.0),
                model_event(0, Some("GLM-5.3"), 20, 0.2),
                // Outside the requested axis: must not appear.
                model_event(86_400_000, Some("GLM-5.3"), 999, 9.0),
            ],
        );
        let days = vec![today.clone(), "1999-01-01".to_string()];
        let rows = aggregate_daily_by_model(&[s], &days, identity);
        assert_eq!(rows.len(), 2);
        assert_eq!(rows[0].day, today);
        assert_eq!(rows[0].models.len(), 2);
        assert_eq!(rows[0].models[0].key, "le-chonk");
        assert_eq!(rows[0].models[0].totals.total_tokens, 100);
        assert_eq!(rows[0].models[1].key, "GLM-5.3");
        // A day without usage keeps its slot with an empty stack.
        assert_eq!(rows[1].day, "1999-01-01");
        assert!(rows[1].models.is_empty());
    }
}
