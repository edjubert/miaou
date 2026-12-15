use clap::{Parser, Subcommand};
use std::path::PathBuf;
use miaou::aggregate::{Row, SessionRow};
use miaou::dates::{local_time, local_ymd, parse_local_date_end, parse_local_date_start};
use miaou::prices::VibeConfig;
use miaou::{collect_all, default_vibe_home, Totals};

#[derive(Subcommand)]
enum CalibrateAction {
    /// Record one observation: a Console cost at a period end (UTC).
    Add {
        /// Observation time. RFC3339 UTC (e.g. "2026-09-28T09:36:00Z") or
        /// local time without offset (e.g. "2026-09-28T09:36:00").
        /// Defaults to now.
        #[arg(short = 'a', long)]
        at: Option<String>,
        /// Cost shown by the Console for the month, in its display currency.
        #[arg(short = 'c', long)]
        cost: f64,
    },
    /// Show the calibration ledger.
    List,
    /// Least-squares fit of the ledger into per-million prices.
    Solve,
    /// Delete the calibration ledger.
    Clear,
}

#[derive(Parser)]
#[command(
    name = "miaou",
    about = "Track Mistral Vibe CLI token usage and estimated cost from local session journals",
    version
)]
struct Cli {
    /// Vibe home directory (default: $VIBE_HOME or ~/.vibe).
    #[arg(long, global = true)]
    vibe_home: Option<PathBuf>,

    /// Override the recorded model for cost estimation (alias or canonical name).
    #[arg(long, global = true)]
    model: Option<String>,

    /// Output JSON instead of text tables.
    #[arg(long, global = true)]
    json: bool,

    /// Only count events from this local date (YYYY-MM-DD).
    #[arg(long, global = true)]
    since: Option<String>,

    /// Only count events until this local date, inclusive (YYYY-MM-DD).
    #[arg(long, global = true)]
    until: Option<String>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Subcommand)]
enum Command {
    /// Global totals plus a per-day overview.
    Summary,
    /// Totals for today only.
    Today,
    /// Per-day breakdown.
    Daily {
        /// Number of recent days to show (default: all).
        #[arg(long)]
        days: Option<usize>,
    },
    /// Per-month breakdown (each month starts at zero: the "reset" view).
    Monthly {
        /// Number of recent months to show (default: all).
        #[arg(long)]
        months: Option<usize>,
    },
    /// Per-project breakdown.
    Projects,
    /// Per-model breakdown (alias, canonical and versioned names merged).
    Models {
        /// Number of recent days to show (default: all).
        #[arg(long)]
        days: Option<usize>,
    },
    /// Combined JSON snapshot for menu bar / bar widget consumers.
    Dashboard,
    /// Running tasks only, without scanning usage history.
    Status,
    /// Show the plan type from Vibe's local whoami cache.
    Plan,
    /// Calibrate per-token prices against Mistral Console costs.
    Calibrate {
        #[command(subcommand)]
        action: CalibrateAction,
    },
    /// Month-to-date usage against the plan budget (see README).
    Budget {
        /// Write a template config file to the config path and exit.
        #[arg(long)]
        init: bool,
        /// Config file overriding the default (~/.config/miaou/config.toml).
        #[arg(long)]
        config: Option<PathBuf>,
    },
    /// Per-session breakdown.
    Sessions,
    /// Raw usage events.
    Events,
    /// Re-scan every N seconds and print a summary line on change.
    Watch {
        /// Polling interval in seconds (default: 10).
        #[arg(long, default_value_t = 10)]
        interval: u64,
    },
}

fn main() {
    // Die silently on SIGPIPE (e.g. `miaou events | head`), like cat/grep.
    #[cfg(unix)]
    unsafe {
        libc::signal(libc::SIGPIPE, libc::SIG_DFL);
    }

    let cli = Cli::parse();
    let vibe_home = cli
        .vibe_home
        .clone()
        .unwrap_or_else(default_vibe_home);
    let vibe_config = VibeConfig::load(&vibe_home);
    let currency =
        miaou::budget::currency_symbol(&miaou::budget::default_config_path());
    let price = vibe_config.resolve(cli.model.as_deref()).cloned();

    let since_ms = cli.since.as_deref().and_then(parse_local_date_start);
    let until_ms = cli.until.as_deref().and_then(parse_local_date_end);

    // Config prices are USD; the display currency may be EUR. Convert
    // config-derived costs so they match the ledger/console currency.
    let to_display = |usd: f64| -> f64 {
        if currency == "€" {
            usd * miaou::prices::USD_TO_EUR
        } else {
            usd
        }
    };

    let price_of = |totals: &Totals| {
        price.as_ref()
            .and_then(|p| p.cost_usd(totals.input_tokens, totals.output_tokens, totals.cached_input_tokens))
            .map(to_display)
    };
    let collect_priced = || {
        let mut sessions = collect_all(&vibe_home);
        for event in sessions.iter_mut().flat_map(|session| &mut session.events) {
            let model = event.model.as_deref().filter(|_| cli.model.is_none());
            event.estimated_cost = vibe_config
                .cost_for_session(
                    model,
                    event.input_tokens,
                    event.output_tokens,
                    event.cached_input_tokens,
                    price.as_ref(),
                )
                .map(to_display);
        }
        sessions
    };
    let render = || {
        let mut sessions = collect_priced();
        for session in &mut sessions {
            session.events.retain(|e| {
                since_ms.is_none_or(|t| e.timestamp_ms >= t)
                    && until_ms.is_none_or(|t| e.timestamp_ms < t)
            });
        }
        sessions.retain(|s| !s.events.is_empty());
        sessions
    };
    // One bucket per model, whatever label the journal recorded.
    let model_identity = |raw: Option<&str>| miaou::models::identity(raw, &vibe_config);

    match cli.command {
        Command::Status => {
            let generated_at_ms = now_ms();
            let active = miaou::status::live_sessions(&vibe_home, generated_at_ms);
            let rows: Vec<_> = active.iter().map(|session| {
                let meta = std::fs::read_to_string(vibe_home
                    .join("logs/session/unified").join(&session.id).join("meta.json"))
                    .ok().and_then(|raw| serde_json::from_str::<serde_json::Value>(&raw).ok());
                serde_json::json!({
                    "id": session.id,
                    "age_ms": session.age_ms,
                    "activity_token": session.activity_token,
                    "title": meta.as_ref().and_then(|m| m.get("title")),
                    "title_source": meta.as_ref().and_then(|m| m.get("title_source")),
                })
            }).collect();
            if cli.json {
                println!("{}", serde_json::json!({
                    "generated_at_ms": generated_at_ms, "active": rows,
                }));
            } else {
                for row in rows {
                    println!("{}\t{}", row["id"].as_str().unwrap_or(""),
                        row["title"].as_str().unwrap_or(""));
                }
            }
        }
        Command::Summary => {
            let sessions = render();
            let mut grand = Totals::default();
            let mut sessions_count = 0u64;
            for s in &sessions {
                sessions_count += 1;
                grand.add(&s.totals());
            }
            if cli.json {
                let daily = miaou::aggregate_daily(&sessions);
                println!(
                    "{}",
                    serde_json::json!({
                        "sessions": sessions_count,
                        "totals": grand,
                        "model": price.as_ref().map(|p| p.name.clone()),
                        "plan": miaou::plan::read_cached(&vibe_home),
                        "daily": daily,
                    })
                );
            } else {
                let model = price.as_ref().map(|p| p.name.clone()).unwrap_or_default();
                let plan = miaou::plan::read_cached(&vibe_home);
                println!(
                    "Vibe usage: {} sessions (model: {}, plan: {})",
                    sessions_count,
                    if model.is_empty() { "n/a" } else { &model },
                    plan.as_ref().map(|p| p.describe()).unwrap_or_else(|| "unknown".into())
                );
                print_totals(&grand, &currency);
                println!("\nPer day:");
                let daily = miaou::aggregate_daily(&sessions);
                let w = key_width(3, &daily);
                for row in &daily {
                    print_row(row, w, &currency);
                }
            }
        }
        Command::Today => {
            let today = chrono::Local::now().format("%Y-%m-%d").to_string();
            let mut sessions = collect_priced();
            for s in &mut sessions {
                s.events.retain(|e| local_ymd(e.timestamp_ms) == today);
            }
            sessions.retain(|s| !s.events.is_empty());
            let mut grand = Totals::default();
            for s in &sessions {
                grand.add(&s.totals());
            }
            if cli.json {
                println!("{}", serde_json::json!({"date": today, "totals": grand}));
            } else {
                println!("Vibe usage: {today}");
                print_totals(&grand, &currency);
            }
        }
        Command::Dashboard => {
            let all_sessions = render();
            let now_ms = now_ms();
            let today = local_ymd(now_ms);
            let current_month = miaou::dates::local_ym(now_ms);
            // The menu bar app tracks the plan period: every view resets
            // with the plan month. Full history stays available via the
            // summary/daily/monthly/sessions commands.
            let sessions = miaou::scope_to_month(&all_sessions, &current_month);

            let mut grand = Totals::default();
            for s in &sessions {
                grand.add(&s.totals());
            }
            // Month cost on the same basis as the budget figure below:
            // anchored on the ledger when it has an observation, valued
            // per completion otherwise.
            let month_cost = anchored_month_cost(&sessions, &current_month, &price_of);
            grand.cost_usd = month_cost.as_ref().map(|c| c.cost);

            let mut today_totals = day_totals(&sessions, &today);
            if today_totals.cost_usd.is_none() {
                let ledger = miaou::calibrate::load_ledger(&miaou::calibrate::ledger_path());
                today_totals.cost_usd = miaou::calibrate::anchored_day_cost(
                    &ledger,
                    today_totals.input_tokens + today_totals.output_tokens,
                ).or_else(|| price_of(&today_totals));
            }
            let mtd = month_to_date(&sessions, &current_month);
            let used_usd = month_cost.as_ref().map(|c| c.cost);

            // Anchor currently applied to the month cost, for display.
            let anchor = match &month_cost {
                Some(mc) => mc.anchor.as_ref().map(|a| serde_json::json!({
                    "at_ms": a.at_ms,
                    "cost": a.cost,
                    "delta_usd": mc.delta_usd,
                })),
                None => None,
            };

            let (budget, plan) = resolve_budget(
                &vibe_home,
                &miaou::budget::default_config_path(),
            );
            let status = miaou::budget::BudgetStatus::evaluate(
                &current_month,
                used_usd,
                mtd.total_tokens,
                mtd.requests,
                budget.clone(),
            );

            let daily = miaou::aggregate_daily(&sessions);
            // Per-model views cover a rolling 30-day window instead of the
            // plan month: a month-long heatmap would start empty every
            // month. Totals and grid share that window, so the legend
            // always explains every square.
            let window_days = miaou::dates::last_days(now_ms, 30);
            let window_start = window_days
                .first()
                .and_then(|day| miaou::dates::parse_local_date_start(day))
                .unwrap_or(0);
            let mut recent = all_sessions.clone();
            for session in &mut recent {
                session.events.retain(|e| e.timestamp_ms >= window_start);
            }
            recent.retain(|s| !s.events.is_empty());
            let models = miaou::aggregate_by_model(&recent, &model_identity);
            let daily_models =
                miaou::aggregate_daily_by_model(&recent, &window_days, &model_identity);
            // Full monthly history in the dashboard; only the current month
            // row is floored to the anchored month-to-date figure.
            let mut monthly = miaou::aggregate_monthly(&all_sessions);
            apply_current_month_floor(&mut monthly, &sessions, &current_month, &price_of);
            let projects = miaou::aggregate_by_project(&sessions);
            // Live metadata for every session dir, including event-less ones
            // (merged_sessions only returns sessions with archived events).
            let live_metas: std::collections::HashMap<String, _> = miaou::discover_sessions(&vibe_home)
                .into_iter()
                .map(|(m, _)| (m.session_id.clone(), m))
                .collect();
            let active = miaou::status::live_sessions(&vibe_home, now_ms);
            let active_ids: std::collections::HashSet<&str> =
                active.iter().map(|a| a.id.as_str()).collect();
            let mut session_rows = miaou::aggregate_by_session(&sessions);
            for r in &mut session_rows {
                r.active = active_ids.contains(r.session_id.as_str());
            }

            println!(
                "{}",
                serde_json::json!({
                    "generated_at_ms": now_ms,
                    "currency": currency,
                    "today": today,
                    "current_month": current_month,
                    "plan": plan,
                    // Resolved active model, so the UI can show the chonk
                    // when Vibe runs "Le Chonk".
                    "active_model": vibe_config.resolve(None).map(|m| serde_json::json!({
                        "name": m.name,
                        "alias": m.alias,
                    })),
                    "totals": grand,
                    "today_totals": today_totals,
                    "month_to_date": mtd,
                    "budget_status": status,
                    "budget": budget,
                    "anchor": anchor,
                    "daily": daily,
                    "daily_models": daily_models,
                    "models": models,
                    "monthly": monthly,
                    "projects": projects,
                    "sessions": session_rows,
                    // Active sessions joined with their metadata, so the UI
                    // can label a live session even outside the month scope.
                    "active": active.iter().map(|a| {
                        let meta = live_metas.get(&a.id);
                        serde_json::json!({
                            "id": a.id,
                            "age_ms": a.age_ms,
                            "activity_token": a.activity_token,
                            "title": meta.and_then(|m| m.title.clone()),
                            "title_source": meta.and_then(|m| m.title_source.clone()),
                        })
                    }).collect::<Vec<_>>(),
                })
            );
        }
        Command::Daily { days } => {
            let sessions = render();
            let mut daily = miaou::aggregate_daily(&sessions);
            if let Some(n) = days {
                let len = daily.len();
                daily = daily.into_iter().skip(len.saturating_sub(n)).collect();
            }
            if cli.json {
                println!("{}", serde_json::to_string_pretty(&daily).unwrap());
            } else {
                let w = key_width(3, &daily);
                println!("{:<w$} sessions  requests     input   cached    output     total      cost", "day");
                for row in &daily {
                    print_row(row, w, &currency);
                }
            }
        }
        Command::Monthly { months } => {
            let sessions = render();
            let mut monthly = miaou::aggregate_monthly(&sessions);
            apply_current_month_floor(
                &mut monthly,
                &sessions,
                &miaou::dates::local_ym(now_ms()),
                &price_of,
            );
            if let Some(n) = months {
                let len = monthly.len();
                monthly = monthly.into_iter().skip(len.saturating_sub(n)).collect();
            }
            if cli.json {
                println!("{}", serde_json::to_string_pretty(&monthly).unwrap());
            } else {
                let w = key_width(5, &monthly);
                println!("{:<w$} sessions  requests     input   cached    output     total      cost", "month");
                for row in &monthly {
                    print_row(row, w, &currency);
                }
            }
        }
        Command::Budget { init, config } => {
            let config_path = config
                .clone()
                .unwrap_or_else(miaou::budget::default_config_path);
            if init {
                if config_path.exists() {
                    eprintln!("config already exists: {}", config_path.display());
                } else {
                    let plan = miaou::plan::read_cached(&vibe_home);
                    let template = budget_template(plan.as_ref());
                    if let Some(parent) = config_path.parent() {
                        std::fs::create_dir_all(parent).ok();
                    }
                    match std::fs::write(&config_path, &template) {
                        Ok(()) => println!("wrote {}", config_path.display()),
                        Err(e) => eprintln!("cannot write {}: {e}", config_path.display()),
                    }
                }
                return;
            }

            // Budget source: config file wins, then plan defaults.
            let current_month = miaou::dates::local_ym(now_ms());
            let sessions = render();
            let mtd = month_to_date(&sessions, &current_month);
            let used_usd = anchored_used_usd(&sessions, &current_month, &price_of);

            let (budget, plan) = resolve_budget(
                &vibe_home,
                &config_path,
            );
            let status = miaou::budget::BudgetStatus::evaluate(
                &current_month,
                used_usd,
                mtd.total_tokens,
                mtd.requests,
                budget.clone(),
            );

            if cli.json {
                println!(
                    "{}",
                    serde_json::json!({
                        "month": status.month,
                        "used_usd": status.used_usd,
                        "used_tokens": status.used_tokens,
                        "used_requests": status.used_requests,
                        "budget": budget,
                        "effective_usd": budget.effective_usd(),
                        "remaining_usd": status.remaining_usd(),
                        "in_overage_usd": status.in_overage_usd(),
                        "over_limit_usd": status.over_limit_usd(),
                        "over": status.over(),
                    })
                );
            } else if budget.monthly_usd.is_none() && budget.monthly_tokens.is_none() {
                println!(
                    "no budget configured: create one with `miaou budget --init` ({})",
                    config_path.display()
                );
            } else {
                println!("Month {} - plan: {}", status.month, plan.as_ref().map(|p| p.describe()).unwrap_or_else(|| "unknown".into()));
                println!(
                    "usage: {} requests, {} tokens",
                    status.used_requests, status.used_tokens
                );
                if budget.monthly_usd.is_some() {
                    match (status.used_usd, budget.effective_usd()) {
                        (Some(used), Some(eff)) => {
                            println!(
                                "cost:   {used:.2} {currency} / {eff:.2} {currency} ({:.1}%)",
                                status.pct_usd().unwrap_or(0.0) * 100.0
                            );
                            if let Some(over) = status.in_overage_usd() {
                                println!("  in overage (PAYG): {over:.2} {currency} beyond the envelope");
                            }
                            if let Some(over) = status.over_limit_usd() {
                                println!("  OVER by {over:.2} {currency}");
                            } else if let Some(remaining) = status.remaining_usd() {
                                println!("  remaining: {remaining:.2} {currency}");
                            }
                        }
                        _ => {
                            println!(
                                "cost:   n/a: add input_price/output_price to the model entry in {}",
                                vibe_home.join("config.toml").display()
                            );
                        }
                    }
                } else {
                    println!("cost:   n/a (no price configured for the model)");
                }
                if let Some(token_ceiling) = budget.monthly_tokens {
                    println!(
                        "tokens: {} / {token_ceiling} ({:.1}%){}",
                        status.used_tokens,
                        status.pct_tokens().unwrap_or(0.0) * 100.0,
                        status.over_limit_tokens().map(|o| format!(" (OVER by {o})")).unwrap_or_default()
                    );
                }
                println!(
                    "overage: {}",
                    if budget.overage_allowed { "allowed (PAYG)" } else { "not allowed" }
                );
            }
        }
        Command::Calibrate { action } => {
            let ledger = miaou::calibrate::ledger_path();
            match action {
                CalibrateAction::Add { at, cost } => {
                    let at_ms = match at {
                        Some(at) => miaou::dates::parse_at(&at).unwrap_or_else(|| {
                            eprintln!(
                                "invalid --at (expect RFC3339 UTC like 2026-09-28T09:36:00Z, \
                                 or local time like 2026-09-28T09:36:00)"
                            );
                            std::process::exit(2);
                        }),
                        None => now_ms(),
                    };
                    let at = chrono::DateTime::from_timestamp((at_ms / 1000) as i64, 0)
                        .map(|d| d.to_rfc3339())
                        .unwrap_or_default();
                    let sessions = collect_all(&vibe_home);
                    let mut observation = miaou::calibrate::month_tokens_at(&sessions, at_ms);
                    observation.cost = cost;
                    miaou::calibrate::append_ledger(&ledger, &observation).unwrap();
                    println!(
                        "recorded observation at {at}: cost {cost}, {} input / {} cached / {} output tokens (UTC month {})",
                        observation.input_tokens,
                        observation.cached_input_tokens,
                        observation.output_tokens,
                        miaou::dates::utc_ym(at_ms)
                    );
                    let count = miaou::calibrate::load_ledger(&ledger).len();
                    if count < 4 {
                        println!("ledger has {count} observation(s); 4+ (3 deltas with varied token mixes) are needed to solve");
                    }
                }
                CalibrateAction::List => {
                    let all = miaou::calibrate::load_ledger(&ledger);
                    if all.is_empty() {
                        println!("ledger is empty: {}", ledger.display());
                    }
                    for o in &all {
                        println!(
                            "{}  cost={:<10.4}  in={:<9} cached={:<9} out={:<7}",
                            chrono::DateTime::from_timestamp((o.at_ms / 1000) as i64, 0)
                                .map(|d| d.to_rfc3339())
                                .unwrap_or_default(),
                            o.cost,
                            o.input_tokens,
                            o.cached_input_tokens,
                            o.output_tokens
                        );
                    }
                }
                CalibrateAction::Solve => {
                    let all = miaou::calibrate::load_ledger(&ledger);
                    match miaou::calibrate::solve(&all) {
                        Some(s) => {
                            println!("fitted over {} observations (prices in observation currency, per million tokens):", all.len());
                            println!("input_price         = {:.4}", s.input_price);
                            println!("cached_input_price  = {:.4}", s.cached_input_price);
                            println!("output_price        = {:.4}", s.output_price);
                            println!("rms error            = {:.6}", s.rms);
                            for (i, r) in s.residuals.iter().enumerate() {
                                println!("  obs {i}: residual {r:+.6}");
                            }
                            println!("\nPaste into the [[models]] entry in ~/.vibe/config.toml.");
                        }
                        None => {
                            if all.len() < 4 {
                                eprintln!("need at least 4 observations (3 deltas) to solve, have {}", all.len());
                            } else {
                                eprintln!("observations are degenerate: token mixes too similar to separate input/cached/output prices");
                            }
                        }
                    }
                }
                CalibrateAction::Clear => {
                    match std::fs::remove_file(&ledger) {
                        Ok(()) => println!("deleted {}", ledger.display()),
                        Err(_) => println!("no ledger at {}", ledger.display()),
                    }
                }
            }
        }
        Command::Plan => {
            match miaou::plan::read_cached(&vibe_home) {
                Some(plan) => {
                    if cli.json {
                        println!("{}", serde_json::to_string_pretty(&plan).unwrap());
                    } else {
                        println!("plan: {}", plan.describe());
                        println!("plan_type: {}", plan.plan_type.as_deref().unwrap_or("?"));
                        println!("plan_name: {}", plan.plan_name.as_deref().unwrap_or("?"));
                        println!(
                            "organization_kind: {}",
                            plan.organization_kind.as_deref().unwrap_or("?")
                        );
                    }
                }
                None => {
                    if cli.json {
                        println!("null");
                    } else {
                        println!("plan: unknown (no whoami cache; run /whoami in Vibe once)");
                    }
                }
            }
        }
        Command::Projects => {
            let sessions = render();
            let rows = miaou::aggregate_by_project(&sessions);
            if cli.json {
                println!("{}", serde_json::to_string_pretty(&rows).unwrap());
            } else {
                let w = project_key_width(7, &rows);
                println!("{:<w$} sessions  requests     input   cached    output     total      cost  remote  worktree", "project");
                for row in &rows {
                    print_project_row(row, w, &currency);
                }
            }
        }
        Command::Models { days } => {
            let mut sessions = render();
            if let Some(n) = days {
                let axis = miaou::dates::last_days(now_ms(), n);
                let start = axis
                    .first()
                    .and_then(|day| miaou::dates::parse_local_date_start(day))
                    .unwrap_or(0);
                for session in &mut sessions {
                    session.events.retain(|e| e.timestamp_ms >= start);
                }
                sessions.retain(|s| !s.events.is_empty());
            }
            let rows = miaou::aggregate_by_model(&sessions, &model_identity);
            if cli.json {
                println!("{}", serde_json::to_string_pretty(&rows).unwrap());
            } else {
                let w = rows.iter().map(model_label).map(str::len).max().unwrap_or(0).max(5);
                let grand: u64 = rows.iter().map(|r| r.totals.total_tokens).sum();
                println!(
                    "{:<w$} {:>8} {:>9} {:>8} {:>8} {:>9} {:>10} {:>6}",
                    "model", "requests", "input", "cached", "output", "total", "cost", "share"
                );
                for row in &rows {
                    let share = if grand == 0 {
                        0.0
                    } else {
                        row.totals.total_tokens as f64 / grand as f64 * 100.0
                    };
                    println!(
                        "{:<w$} {:>8} {:>9} {:>8} {:>8} {:>9} {:>10} {:>5.1}%",
                        model_label(row),
                        row.totals.requests,
                        row.totals.input_tokens,
                        row.totals.cached_input_tokens,
                        row.totals.output_tokens,
                        row.totals.total_tokens,
                        cost_str(row.totals.cost_usd, &currency),
                        share,
                    );
                }
            }
        }
        Command::Sessions => {
            let sessions = render();
            let active_ids: std::collections::HashSet<String> = miaou::status::live_sessions(&vibe_home, now_ms())
                .into_iter()
                .map(|a| a.id)
                .collect();
            let mut rows: Vec<SessionRow> = miaou::aggregate_by_session(&sessions);
            for r in &mut rows {
                r.active = active_ids.contains(&r.session_id);
            }
            if cli.json {
                println!("{}", serde_json::to_string_pretty(&rows).unwrap());
            } else {
                let pw = rows
                    .iter()
                    .map(|r| r.project.len())
                    .max()
                    .unwrap_or(0)
                    .max(7);
                println!(
                    "{:<9} {:<pw$} {:>8} {:>9} {:>8} {:>8} {:>9} {:>10}",
                    "session", "project", "req", "input", "cached", "output", "total", "cost"
                );
                for r in &rows {
                    let name = if r.subagent { format!("{}*", r.short_id) } else { r.short_id.clone() };
                    println!(
                        "{:<9} {:<pw$} {:>8} {:>9} {:>8} {:>8} {:>9} {:>10}",
                        name,
                        r.project,
                        r.totals.requests,
                        r.totals.input_tokens,
                        r.totals.cached_input_tokens,
                        r.totals.output_tokens,
                        r.totals.total_tokens,
                        cost_str(r.totals.cost_usd, &currency),
                    );
                }
            }
        }
        Command::Events => {
            let sessions = render();
            let mut events: Vec<&miaou::UsageEvent> = sessions.iter().flat_map(|s| s.events.iter()).collect();
            events.sort_by_key(|e| e.timestamp_ms);
            if cli.json {
                let owned: Vec<miaou::UsageEvent> = events.into_iter().cloned().collect();
                println!("{}", serde_json::to_string_pretty(&owned).unwrap());
            } else {
                for e in events {
                    println!(
                        "{} {} req={:>9} in={:>7} out={:>6} {} {}",
                        local_time(e.timestamp_ms),
                        &e.session_id[..8],
                        e.total_tokens,
                        e.input_tokens,
                        e.output_tokens,
                        e.finish_reason,
                        e.model.as_deref().unwrap_or("-"),
                    );
                }
            }
        }
        Command::Watch { interval } => {
            let mut last = None;
            loop {
                let sessions = render();
                let mut grand = Totals::default();
                for s in &sessions {
                    grand.add(&s.totals());
                }
                if last.as_ref() != Some(&grand) {
                    println!(
                        "{} requests={:<5} in={:<9} cached={:<9} out={:<8} total={:<9} cost={}",
                        chrono::Local::now().format("%H:%M:%S"),
                        grand.requests,
                        grand.input_tokens,
                        grand.cached_input_tokens,
                        grand.output_tokens,
                        grand.total_tokens,
                        cost_str(grand.cost_usd, &currency),
                    );
                    last = Some(grand);
                }
                std::thread::sleep(std::time::Duration::from_secs(interval.max(1)));
            }
        }
    }
}

fn budget_template(plan: Option<&miaou::plan::PlanInfo>) -> String {
    let defaults = plan.and_then(miaou::budget::Budget::defaults_for_plan);
    let line = |comment: &str, key: &str, value: Option<String>| match value {
        Some(v) => format!("{key} = {v}"),
        None => format!("# {comment}\n# {key} = 0.0"),
    };
    format!(
        r#"# miaou budget configuration.
# Values here override the hardcoded plan defaults.
# Cost estimation also needs model prices in Vibe's config.toml
# ([[models]] input_price / output_price / cached_input_price).

[budget]
# Plan envelope for the month, USD of API-equivalent usage.
{monthly_usd}

# Extra allowance consumed only when overage_allowed is true (PAYG credits).
{overage_usd}

# Whether usage beyond the envelope is permitted at all.
overage_allowed = {overage_allowed}

# Optional token ceiling (used when cost estimation is not available).
# monthly_tokens = 50_000_000
"#,
        monthly_usd = line("No plan default found; set your envelope.", "monthly_usd", defaults.as_ref().and_then(|b| b.monthly_usd).map(|v| v.to_string())),
        overage_usd = line("No overage allowance by default.", "overage_usd", defaults.as_ref().and_then(|b| b.overage_usd).map(|v| v.to_string())),
        overage_allowed = defaults.map(|b| b.overage_allowed).unwrap_or(true),
    )
}

fn now_ms() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

/// Totals of the events in `sessions` that fall on local day `ymd`.
fn day_totals(sessions: &[miaou::SessionUsage], ymd: &str) -> Totals {
    Totals::from_events(
        sessions.iter().flat_map(|s| &s.events).filter(|e| local_ymd(e.timestamp_ms) == ymd),
    )
}

/// Totals of the events in `sessions` that fall in local month `ym`.
fn month_to_date(sessions: &[miaou::SessionUsage], ym: &str) -> Totals {
    month_to_date_floored(sessions, ym)
}

/// Overwrite the current-month row with the floored month totals, so the
/// monthly tables agree with the budget and the menu bar.
fn apply_current_month_floor(
    monthly: &mut [Row],
    sessions: &[miaou::SessionUsage],
    ym: &str,
    price_of: &impl Fn(&Totals) -> Option<f64>,
) {
    if let Some(row) = monthly.iter_mut().find(|r| r.key == ym) {
        let mtd = month_to_date_floored(sessions, ym);
        row.totals = mtd;
        row.totals.cost_usd = anchored_used_usd(sessions, ym, price_of);
    }
}

/// Authoritative month cost, with the anchor it was built on. When the
/// calibration ledger holds an observation in the month, the cost
/// anchors on it: the Console total is the truth up to the observation
/// time (it includes usage invisible to the local journals, like Vibe
/// on the phone), and only the local tokens consumed since are added,
/// valued at the model used by each completion. Without an observation,
/// the whole month uses the same event prices. The last resorts are the incremental
/// rate from the ledger pairs, then the single-model estimate.
struct AnchoredMonthCost {
    cost: f64,
    /// The ledger observation the cost is anchored on, when there is one.
    anchor: Option<miaou::calibrate::Observation>,
    /// Cost of the local tokens consumed since the anchor. `None` when
    /// no anchor is applied or no delta estimate was available.
    delta_usd: Option<f64>,
}

/// See [`AnchoredMonthCost`].
fn anchored_month_cost(
    sessions: &[miaou::SessionUsage],
    ym: &str,
    price_of: &impl Fn(&Totals) -> Option<f64>,
) -> Option<AnchoredMonthCost> {
    let ledger = miaou::calibrate::load_ledger(&miaou::calibrate::ledger_path());
    let now = now_ms();
    match miaou::calibrate::latest_anchor_cost(&ledger, ym, now) {
        Some(anchor) => {
            let after = month_event_totals(sessions, ym, Some(anchor.at_ms));
            if let Some(delta) = after.cost_usd {
                return Some(AnchoredMonthCost {
                    cost: anchor.cost + delta,
                    anchor: Some(anchor),
                    delta_usd: Some(delta),
                });
            }
            // Fallback delta: incremental rate of the most recent pair.
            if let Some(cost) = miaou::calibrate::anchored_cost_with_delta(
                &ledger, sessions, ym, now,
            ) {
                return Some(AnchoredMonthCost {
                    cost,
                    anchor: Some(anchor.clone()),
                    delta_usd: Some(cost - anchor.cost),
                });
            }
            // Last resort delta: single-model price on the delta tokens.
            if let Some(delta) = price_of(&after) {
                return Some(AnchoredMonthCost {
                    cost: anchor.cost + delta,
                    anchor: Some(anchor),
                    delta_usd: Some(delta),
                });
            }
            // No delta estimate at all: the anchor stands alone.
            Some(AnchoredMonthCost {
                cost: anchor.cost,
                anchor: Some(anchor),
                delta_usd: None,
            })
        }
        None => {
            if let Some(cost) = month_event_totals(sessions, ym, None).cost_usd {
                return Some(AnchoredMonthCost { cost, anchor: None, delta_usd: None });
            }
            if let Some(cost) =
                miaou::calibrate::anchored_cost_with_delta(&ledger, sessions, ym, now)
            {
                return Some(AnchoredMonthCost { cost, anchor: None, delta_usd: None });
            }
            let mtd = month_to_date_floored(sessions, ym);
            price_of(&mtd).map(|cost| AnchoredMonthCost { cost, anchor: None, delta_usd: None })
        }
    }
}

/// Month cost only; see `anchored_month_cost` for the anchor detail.
fn anchored_used_usd(
    sessions: &[miaou::SessionUsage],
    ym: &str,
    price_of: &impl Fn(&Totals) -> Option<f64>,
) -> Option<f64> {
    anchored_month_cost(sessions, ym, price_of).map(|c| c.cost)
}

fn month_event_totals(sessions: &[miaou::SessionUsage], ym: &str, after_ms: Option<u64>) -> Totals {
    Totals::from_events(
        sessions
            .iter()
            .flat_map(|s| &s.events)
            .filter(|e| miaou::dates::local_ym(e.timestamp_ms) == ym
                && after_ms.is_none_or(|at| e.timestamp_ms > at)),
    )
}

fn month_to_date_floored(sessions: &[miaou::SessionUsage], ym: &str) -> Totals {
    let ledger = miaou::calibrate::load_ledger(
        &miaou::calibrate::ledger_path(),
    );
    miaou::calibrate::floored_month_totals(sessions, ym, now_ms(), &ledger)
}

/// Budget from the config file (when it declares one), else plan defaults.
/// Returns the plan for display purposes.
fn resolve_budget(
    vibe_home: &std::path::Path,
    config_path: &std::path::Path,
) -> (miaou::budget::Budget, Option<miaou::plan::PlanInfo>) {
    let from_file = miaou::budget::Budget::load(config_path);
    let plan = miaou::plan::read_cached(vibe_home);
    let configured = from_file.monthly_usd.is_some()
        || from_file.overage_usd.is_some()
        || from_file.monthly_tokens.is_some();
    let budget = if configured {
        from_file
    } else {
        plan.as_ref()
            .and_then(miaou::budget::Budget::defaults_for_plan)
            .unwrap_or(from_file)
    };
    (budget, plan)
}

fn print_project_row(
    row: &miaou::ProjectRow,
    key_width: usize,
    currency: &str,
) {
    let remote = row.remote.as_deref().unwrap_or("");
    let worktrees = row.worktrees.join(", ");
    println!(
        "{:<key_width$} {:<8} {:>8} {:>9} {:>8} {:>8} {:>9} {:>10}  {remote} {worktrees}",
        row.key,
        row.sessions,
        row.totals.requests,
        row.totals.input_tokens,
        row.totals.cached_input_tokens,
        row.totals.output_tokens,
        row.totals.total_tokens,
        cost_str(row.totals.cost_usd, currency),
    );
}

fn print_totals(t: &Totals, currency: &str) {
    println!(
        "requests={:<6} input={:<10} cached={:<10} output={:<9} total={:<10} cost={}",
        t.requests,
        t.input_tokens,
        t.cached_input_tokens,
        t.output_tokens,
        t.total_tokens,
        cost_str(t.cost_usd, currency),
    );
}

fn print_row(row: &Row, key_width: usize, currency: &str) {
    println!(
        "{:<key_width$} {:<8} {:>8} {:>9} {:>8} {:>8} {:>9} {:>10}",
        row.key,
        row.sessions,
        row.totals.requests,
        row.totals.input_tokens,
        row.totals.cached_input_tokens,
        row.totals.output_tokens,
        row.totals.total_tokens,
        cost_str(row.totals.cost_usd, currency),
    );
}

/// Column width for a key: at least the header length, at most the longest key.
fn key_width(header_len: usize, rows: &[Row]) -> usize {
    rows.iter()
        .map(|r| r.key.len())
        .max()
        .unwrap_or(0)
        .max(header_len)
}

fn project_key_width(header_len: usize, rows: &[miaou::ProjectRow]) -> usize {
    rows.iter()
        .map(|r| r.key.len())
        .max()
        .unwrap_or(0)
        .max(header_len)
}

fn cost_str(cost: Option<f64>, currency: &str) -> String {
    cost.map(|c| format!("{c:.4} {currency}")).unwrap_or_else(|| "-".to_string())
}

/// Display label of a model row: older completions carry no model.
fn model_label(row: &miaou::ModelRow) -> &str {
    if row.label.is_empty() { "unknown" } else { &row.label }
}
