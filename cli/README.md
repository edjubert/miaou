# miaou

Track Mistral Vibe CLI usage (tokens, requests, estimated cost) from local
session journals, in the spirit of [Claude God](https://github.com/Lcharvol/Claude-God),
but reading only local files (no credentials, no undocumented APIs).

## DISCLAIMER: local data only, desynchronized from Mistral

Everything reported here is computed from the **local session journals**
written by the Vibe CLI on **this machine**. It is an observation of what
ran locally, not the account-wide truth.

- Usage on other machines, in Vibe on the web, in the IDE plugin or on
  mobile is **not** counted.
- Mistral exposes **no public, documented endpoint** to fetch account
  consumption. The only account-wide source is the Mistral Console web UI.
- Server-side billing may differ from these numbers (batching, rounding,
  what counts as a request, plan-specific accounting).
- The remaining plan envelope cannot be known locally: the monthly budget
  thresholds used by `budget` are observed or manually configured values,
  not server data.

The Mistral Console remains the authoritative source for billing. This
tool reads no credentials and calls no undocumented API.

```
cargo install --path cli    # from the monorepo root
miaou summary
```

## What it reads

`miaou status --json` reports running tasks without reading usage history.
Activity requires a held session lease and uses `snapshot.latestTurn.status`
from the generation published by `CURRENT`, followed by newer journal
projections (`projection_delta` or `projection_advanced`). An `in_progress`
turn is active; a completed, failed or interrupted turn is inactive, even
when an ACP server retains its lease. Older stores without this signal use
the existing 15-minute metadata freshness fallback.

Active rows also carry an `activity_token`, stable for the current turn and
lease. Miaou uses it for **Force idle**: a manual override survives app
relaunches and disappears when the next prompt starts or the lease changes.
The override only changes Miaou's display; CLI output continues to report
Vibe's stored state. No Vibe process, lock or journal is modified.

```
$VIBE_HOME/logs/session/unified/<session-id>/
├── meta.json        # session metadata: cwd, start/end time, parent, title
└── journal/*.jsonl  # append-only records with a global `sequence`
```

- Model usage lives in `action_result` records whose
  `payload.result.type == "completion_succeeded"`
  (`payload.result.result.usage`: input/output/cached/total tokens).
- Journal records carry no timestamp; `core_input` records do
  (`payload.input.determinism.time_unix_ms`). Usage timestamps are
  interpolated from the nearest anchor by sequence, falling back to the
  session start time.
- Completions echoed inside `core_input` records are ignored, so each model
  call is counted exactly once.

## Commands

```
miaou summary              # totals + per-day overview
miaou today                # today's totals
miaou daily [--days N]     # per-day breakdown
miaou monthly [--months N] # per-month breakdown (each month starts at zero)
miaou projects             # per-project breakdown (session cwd basename)
miaou models [--days N]    # per-model breakdown (alias and canonical names merged)
miaou plan                 # plan type from Vibe's whoami cache
miaou budget [--init]      # month-to-date usage vs plan budget
miaou sessions             # per-session breakdown
miaou events               # raw events (one line per model call)
miaou watch [--interval S] # re-scan and print a line on change
```

Global flags: `--json`, `--since 2026-09-01`, `--until 2026-09-30`,
`--model <alias|name>`, `--vibe-home <path>` (default `$VIBE_HOME` or `~/.vibe`).

## Cost estimation

Miaou prices each completion using the model active at the time. Vibe's
stored model-change checkpoints identify switches within a session. Miaou
saves the attributed model in its usage archive so the estimate survives
journal compaction and session pruning.

- `--model` overrides the model for cost estimation. Older usage without
  recoverable model information uses the configured `active_model`;
- prices come from the matching `[[models]]` entry
  (`input_price`, `output_price`, `cached_input_price`, USD per million tokens);
- missing `cached_input_price` bills cached tokens at `input_price`;
- `input_tokens` is assumed to include cached tokens (observed:
  `total = input + output`, cached is a subset of input).

With no price declared for the model, the cost column shows `-` and tokens
remain the source of truth. Plan-based usage (e.g. Vibe Pro) is not billed per
token anyway.

## Per-model breakdown

`miaou models` totals each model over the selected period. A completion can
be labelled three ways: the alias active at the time (`Le Chonk`), the
canonical name (`mistral-large-4`) or the versioned name Vibe's runtime state
reports (`mistral-large-4-0-3`). All three land in one bucket, resolved
through Vibe's `[[models]]` declarations and grouped by canonical name.

- Vibe declares one entry per provider, so the same model served through the
  plan and through the API is one row. Cost stays exact: each completion is
  priced with its own entry before aggregation.
- A label matching no declaration falls back to a normalized form of itself
  (`GLM-5.3` and `glm-5-3` share a bucket); the raw label is kept for display.
- Completions with no recoverable model aggregate under `unknown`; the app
  localizes that bucket as "Unattributed".
- The display label is the shortest declared alias that is not the name
  itself, so the local provider aliases do not rename a model.

`miaou dashboard --json` carries the same data: `models` (period totals) and
`daily_models` (one entry per day, biggest consumer first, empty days kept).
Both use a rolling 30-day window, unlike the rest of the dashboard which
resets with the plan month.

## Plan information

`miaou plan` reads `~/.vibe/whoami_cache.json`, the local cache Vibe
maintains for its own `/whoami` command (TTL ~6h, refreshed by Vibe). No
network call, no credentials. The plan type vocabulary (`api` / `chat` /
`mistral_code`) matches Vibe's `AccountPlanKind`. Run `/whoami` in Vibe once
if the cache does not exist yet. `summary` also shows the plan.

## Budget

`miaou budget` compares month-to-date usage against a monthly envelope.

Threshold resolution order:

1. `~/.config/miaou/config.toml` (create with `miaou budget --init`,
   or point at another file with `--config PATH`). This file always wins.
2. Hardcoded plan defaults deduced from the whoami cache (Pro/INDIVIDUAL:
   $255/month of Vibe usage, an observed value, not an official limit).

```toml
[budget]
monthly_usd = 255.0    # plan envelope, in the calibration currency
overage_usd = 50.0      # extra PAYG allowance, only granted when:
overage_allowed = true # usage beyond the envelope is permitted
# monthly_tokens = 50_000_000  # optional token ceiling

[display]
currency = "EUR"       # symbol shown on costs: EUR -> €, USD -> $
```

The effective ceiling is `monthly_usd + overage_usd` when `overage_allowed`
is true, else `monthly_usd`. The command reports the used share, remaining
amount, whether usage sits in the overage allowance (PAYG) or beyond the
effective ceiling. Cost tracking requires model prices in Vibe's
`config.toml` (`[[models]] input_price`/`output_price`); without prices the
token ceiling applies instead.

**Currency**: the `monthly_usd` field name is historical; the value is in
whatever currency the prices and the calibration observations share. Keep
one currency across the whole chain: prices, envelope and Console
observations. The `[display] currency` setting only changes the symbol
shown.

## Calibrating per-token prices

Mistral does not publish the hosted rate for every model (verified for
`zai-glm-5-3` in September 2026). Two tracks:

1. **Lookup**: Console pricing page or invoice line items. Authoritative
   when available.
2. **Calibration** against the Console usage page, using the `calibrate`
   subcommands:

```
miaou calibrate add --at "2026-09-28T09:36:00Z" --cost 2.36
miaou calibrate list
miaou calibrate solve
```

Each observation pairs a Console month cost with the local token mix at the
same instant. The fit runs on **deltas between consecutive observations**
(`cost_i - cost_{i-1} = d_in*A + d_cached*B + d_out*C`), because the month
total includes usage that never touched this machine (web, mobile, remote
agents, pruned sessions) and would bias an absolute fit. Protocol:

- `--at` takes UTC RFC3339 (`2026-09-28T09:36:00Z`), a local time without
  offset (`2026-09-28T11:36:00`, interpreted in the machine's timezone) or
  nothing (now). There is no ingestion latency: the period end is the read
  time.
- Console costs do NOT track local tokens linearly: usage invisible to
  the local journals (IDE plugin, other surfaces) varies per window, so
  per-window rates swing from ~0.12 EUR/M (pure local) to ~1.65 EUR/M
  (heavy invisible usage). A per-token price fit is therefore not
  identifiable from console pairs.
- Keep the display currency identical across observations.

### Anchored month cost

The authoritative month cost resolves in this order:

1. **Console anchor** (when the ledger holds an observation in the
   current month): the Console total is the truth up to the observation
   time, because it includes usage the local journals never see. Only
   the local tokens consumed **since** the observation are added, valued
   at each completion's model rates. Each `calibrate add`
   re-anchors; the dashboard's `anchor` field shows which observation is
   applied (`at_ms`, `cost`, `delta_usd`).
2. **Local estimate** (no observation this month): each completion's
   tokens priced at its attributed model's rates, summed over the month.
3. Incremental rate from the most recent ledger pair, then the
   single-model estimate, when per-completion pricing is unavailable.

Use case: reading Vibe on the phone (or any other surface) inflates the
Console total with tokens the local journals never record, so the local
estimate lags behind the Console. Record the Console figure once:

```
miaou calibrate add --cost 190.05      # --at defaults to now
```

The month re-anchors on the real total, the display catches up
immediately, and it stays truthful as local usage resumes (the delta
since the anchor is priced per completion).

The tracker bills with the convention "cached tokens are a discounted part
of input": `cost = (in - cached) * input_price + cached * cached_input_price
+ out * output_price`.

## Monthly reset semantics

There is no deletion or explicit reset: `monthly` buckets usage by local
calendar month (`YYYY-MM`), so each month naturally starts at zero while the
full history stays queryable. Use `--since`/`--until` for arbitrary windows.
If a plan resets on a different day, filter with `--since 2026-09-28`.

## Known limits

- Vibe can prune the initial model of older sessions. Completions before
  the first retained model change may use the configured fallback.
- Only what ran on this machine: sessions on other machines, Vibe on web or
  the mobile app are invisible (see the disclaimer above and the Mistral
  Console for account-wide usage).
- Vibe may prune old sessions; the journals under `$VIBE_HOME` are the archive.
