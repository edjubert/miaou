# Miaou

Monitor Mistral Vibe usage from the **macOS menu bar**, in the spirit of
[Claude God](https://github.com/Lcharvol/Claude-God), but reading only local
data (no credentials, no undocumented APIs).

## DISCLAIMER: local data only, desynchronized from Mistral

Every number shown in the menu bar comes from `miaou`, which reads
the **local session journals** of this machine. It is not the account-wide
truth: usage from other machines, Vibe on the web, the IDE plugin or mobile
is not counted, and Mistral exposes no public endpoint to fetch account
consumption. The Mistral Console web UI is the only authoritative source
for billing, and it may differ from these numbers. The remaining plan
envelope cannot be known locally (thresholds are observed or manually
configured values, not server data).

## Architecture

```
Vibe sessions (~/.vibe/logs/session/unified/)
        │
        ▼
miaou (Rust, local binary)      cli/ in this monorepo
        │  summary --json / budget --json / daily --json / ...
        ▼
Miaou (SwiftUI menu bar app, app/)
```

The CLI is the single source of truth for parsing and aggregation; this app
is a consumer of its JSON output and bundles a copy of the binary inside
`Miaou.app`.

## Install

`make -C app install-app` builds the CLI from this checkout, embeds it into
the app, then installs the app. This keeps the app and its CLI on the same
source revision even when an older `miaou` exists in `PATH` or `~/.cargo/bin`.
Set `CLI_BIN=/path/to/miaou` to embed an explicitly selected release artifact.
The installed app is self-contained and does not depend on a global CLI install.
Before building or replacing the installed app, the selected CLI is checked
against an isolated session: it must detect running, completed and resumed
tasks while the same session lease stays held. Stale artifacts are rejected.

From scratch (monorepo root):

```bash
# Prerequisites: full Xcode (app and widget), Rust (cargo), Python 3
git clone git@github.com:edjubert/miaou.git
cd miaou
# Build the CLI and app, then install the self-contained bundle
make -C app install-app
```

Or release artifacts: `make release` produces `Miaou.app` plus `miaou`
binaries for macOS ARM and Linux.

`make install-app` builds, bundles and installs to
`~/Applications/Miaou.app`. Launch it from there, then enable
"Lancer au démarrage" in its settings (uses SMAppService and requires
the installed .app, not `swift run`).

Dev: `swift build --manifest-cache none && swift run --manifest-cache none`
(uses the CLI from `~/.cargo/bin` or
`/opt/homebrew/bin`, not the embedded copy).

## Update check

The installed version is stamped from `cli/Cargo.toml` into the bundle by
`make app`. At launch, and whenever the menu window opens, the app reads the
newest tag from GitHub's public releases API
(`/repos/edjubert/miaou/releases/latest`) and compares it with that version,
at most once a day. This is the app's only outbound request: one
unauthenticated GET of public data, no credentials and no usage data.

**Settings → Updates** (Mises à jour) turns the automatic check off, checks
on demand and shows the last check time. A failed check is not recorded, so
the next launch retries instead of waiting a day. Builds with no version to
compare (`swift run` reports `dev`) skip the check.

When a newer release exists, the menu window announces it above the footer and
both places offer **Install the update**. One click downloads the release
archive in the background, checks it against the release's `SHA256SUMS`, and
verifies the signature of the extracted bundle before anything is replaced.
The swap itself runs after the app quits, from a small script: the previous
`Miaou.app` is moved aside, the new one copied in, and the app reopened, with
the old bundle restored if the copy fails. What the script did lands in
`~/Library/Logs/Miaou/update.log`.

Miaou only replaces itself from a bundle it may rewrite: `~/Applications` or
an equivalent writable folder. Running from `swift run`, a disk image, a
read-only folder or a quarantined translocation path falls back to the
release page, which stays one click away in both places.

## Desktop cat (experimental)

Enable **Settings → Desktop cat → Show the cat along the bottom of the screen**.
The companion follows the selected pet (Chaton, Le Chonk or Nemochonk) and rests
gray and asleep along the bottom of the selected screen. It stays visible when the
main window closes, and clicks pass through it.

**Screen** offers **Primary** (the macOS primary display, default), **Built-in**
(the Mac's integrated display), and **All**, which puts one companion on every
connected display. When the built-in display is unavailable, the cat falls back
to the primary display. Selection applies live and persists across launches.
Connecting, disconnecting or rearranging displays updates the companions
automatically. Each cat has its own path, direction and random resting pauses.
With several displays selected, initial positions and directions are chosen
independently. Hovering one cat does not affect the other. Speech
bubbles appear together on the selected displays for the same five seconds.

**Size** offers S (140 points wide), M (200 points) and L (280 points).
M is the default and preserves the original size. Height follows the selected
pet's proportions. Changes apply live and persist without restarting the
current walk; hops and screen bounds follow the chosen dimensions.

**Santa hat** is off by default. It draws a white brim across the head two dot
rows below the crown, a red cone above it and a white pompom on top: six dot
rows in all, on the pet's own grid. The companion grows three dot rows taller
to give the hat room, so the cat keeps its dot size and still stands on the same
line. The hat follows the head when the cat lies down and mirrors with the walk.
It keeps its red and white tones in color mode and turns gray with the dots
otherwise.

The winter gear draws three things on the same grid: blue goggles closed all the
way round a pale lens, a white ski jumper with a red snowflake, and a ski under
the paws. The jumper covers the whole torso, from the back down to two dot rows
above the ground, which keeps the paws bare, and it stops before the head and
past the tail, so neither ever wears any of it. On the chonk its last column
runs along the face and keeps the cat's own dots from the top of the goggles
down, so the pull wraps the face instead of eating its outline. The ski is one
row of blue, spanning the paws of the reference pose and sticking out two columns
past them on each side. A pale tip rises one row at each end, one column outside
the blade, and the whole ski keeps the same cells through the animation. It is
the ground contact, so the crop ends on its bottom row, and it widens to hold
both ends.

The dot outline surrounds a transparent glass body: Liquid Glass on macOS 26,
with a native blur fallback on earlier versions. **Glass intensity** adjusts
the glass effect live, from no glass at 0% on the left to its full native
appearance at 100% on the right.
The slider fades only the glass, keeping the dot outline visible, and its value
persists across launches. It defaults to 100% to preserve the current appearance.
The native material still controls its own blur and refraction.
Hovering the cat triggers a sideways hop, even while sleeping.
Its glass body keeps the intensity selected in settings during hover,
hops and walks.
The hop rises by half the cat's height, lands one cat-width away within the
screen bounds. In **Walk to an edge** mode, it then walks to the corner in
that direction and lies down; **Sleep now** keeps it resting after the hop
when no session is active. A continuous hover
triggers one hop; move away and hover again to trigger another.
The dots remain visible and clicks still pass through it.
**Color while moving** is enabled by default: dots use brand colors during hops
and walks, even without a live session, and turn gray when the pet reaches the
edge and lies down. Turn this color option off to keep the pet gray.
The desktop cat has its own **Animation** setting, independent of the menu bar:
**Always** walks automatically even without a session; **When a session is
active** (the default) only starts automatic walks during live sessions.
Automatic walks turn around at each edge while a session is active or animation
is set to **Always**. **When a session ends** chooses what happens when session
mode loses its last running task: **Walk to an edge** (default) heads toward the
nearest edge, turning around if needed; **Sleep now** rests immediately in place.
An ongoing hop finishes before the cat rests. Hover remains responsive in both modes.
Switching Chonk back to Chaton when a session ends preserves the current trip.
**Show the last message in a speech bubble** is optional and off by default.
It shows a short plain-text excerpt (up to 280 characters) of the latest
completed answer among active Vibe sessions. Each new completion appears once
for five seconds, and a new answer replaces the current bubble with a fresh
five-second duration. The bubble follows the cat, points toward it, stays
within the screen, and lets clicks pass through. Closing a session does not
shorten the five-second display; turning the option off hides it immediately.
Its background uses the same Liquid Glass (or native blur fallback) and glass
intensity as the cat. Small square dots in the cat's yellow-to-red palette form
the stepped border and pointer; the title and message use a monospace font.
Only completed text answers (`finish_reason: stop`) are used, excluding tool
calls, streaming responses and failed completions. Active journals are checked
every two seconds on a background queue and unchanged files are cached.
Previously active sessions remain readable for ten seconds after closing, to
catch a final answer flushed just after the lease disappears. Already displayed
answers from other sessions never block a new completion.
Text stays in memory; no model call, archive or widget export is involved.
Turn **Show the cat along the bottom of the screen** off to hide the companion.

## Seasonal effects

The desktop decorations follow the calendar: **Season** in the settings names
today's season, its screen effect and the accessory the cat wears. Seven windows
are drawn: Christmas (Santa hat, snow, optional sleigh clearing the bank when the
desktop changes), winter (snow, goggles, ski jumper and
skis), the April showers (rain falling in streaks, a small splash where each drop
lands and where the pointer touches the bottom edge, an umbrella) and spring
(petals drifting down into tufts of grass, some of them flowering) and summer
(sandcastles up to the height of the cat, striped beach huts like the ones on
the Île d'Oléron, parasols, deckchairs, surfboards, beach balls, seashells and
ice-cream tricycles appearing at random on a thin
strip of sand, crabs scuttling across it, what the cat and the pointer cross
swept away in a spray of sand, except a ball that rolls off and bursts, a
parasol, a deckchair or a surfboard that flies away, a tricycle that drives off
the screen and a crab that runs before it dives, a wave washing the beach when
the desktop changes, and the cat itself in sunglasses) and autumn (leaves in
five colours, from gold to red, turning on their own axis, mixed with a light
rain whose drops plop where they land, settling into a thin bed where each
leaf comes to rest in its own colour, the rain only from the third step up) and
Halloween (carved pumpkins with a lit face along the bottom edge, tombstones coming up, zombies clawing out of
them hand first, skeletons climbing out, a touch bursting one in red and leaving
the other in a heap of bones, bats and witches crossing the sky, spiders coming
down their white thread, and the cat itself in green); the other
windows are
declared and shown as "not drawn yet".
The full calendar and the plan are in
[`docs/seasons.md`](../docs/seasons.md).

Enable **Settings → Season → Show the season's effect across the screen**. One transparent,
click-through window per selected screen draws the snowfall above the other
apps: nothing takes focus, no click is intercepted, and the menu bar, the Dock
and the system UI keep working. **Screen** offers the same Primary, Built-in and
All choices as the desktop cat.

**Intensity** runs from 1 to 5, after CadencR's season mode: 1 is a handful of
flakes, 3 the reference snowfall, 5 a wind-driven blizzard. Each step adds
flakes, speeds them up, widens their sway and, from 4 on, blows them sideways.
Flakes ease toward their own terminal speed and swing on a sine, so no two fall
alike. They land in a bank along the bottom edge that grows column by column,
tops out at 26 points so it never hides the Dock, and melts slowly once the snow
stops. The bank only draws where snow actually lies: no snow, no line across the
screen.

The walking cat ploughs the bank it crosses. It clears the snow under its body
and leaves a slope on each side, so the trail reads as shoved aside, then the
snowfall fills it back in. A cat hopping above the bank leaves it alone.

The pointer wipes the bank too, but only while it moves: the stroke drawn since
the previous frame is swept as one box, so a quick flick leaves a clean trail,
and a cursor parked on the snow digs nothing.

The snow a sweep removes is not deleted: it is thrown in the air, comes back
down under its own gravity and fades out over about a second, without settling
again. A single sweep throws a handful of puffs, and ninety at most live at
once, so a fast flick never turns into a snowstorm.

Switching desktop sinks the accumulated bank away in about a third of a second,
with no spray, so a new space never inherits snow it did not earn but the change
still reads as an effect, and shakes the flakes still in the air like a snow
globe: they swirl sideways and up, then settle back into their fall within
about a second. Only the screen whose desktop changed does it, the
one under the pointer, since a separate-spaces switch follows it. macOS posts
the notification when the space has changed, not when the slide starts, so the
sink is as early as the system allows.

In **Christmas mode**, **Show Santa's sleigh** is on by default and can be
changed when the snow effect is enabled. On a desktop switch, the sleigh enters
from the left or right at random, with two reindeer in harness, and clears the
bank under its runner as it passes, in the same spray of snow as the cat. The
sleigh starts and ends off screen, and a second desktop switch during the
crossing is ignored. With the sleigh turned off, switching desktops sinks the
bank as it does in winter.

A full bank keeps its relief: each column has its own ceiling, a fraction
deeper or shallower than the deepest drift, so the snow tops out in soft
undulations instead of flattening into a bar.

The seasonal effect is off by default and the app runs no timer for it while it
is off.
Refreshes follow the display: a display link advances the snow every other
screen refresh, so the motion stays on cadence instead of drifting with a free
timer. Turning on the **Reduce Motion** accessibility setting stops the snow,
whatever the app setting says.

## Planned features

| Area | Feature |
|---|---|
| Menu bar | Month-to-date cost/tokens vs budget, refresh interval |
| Quotas | Progress bar against the plan envelope (see miaou budget) |
| Analytics | Daily/weekly sparkline, per-project and per-session breakdown |
| Alerts | Notification when approaching the envelope or entering PAYG overage |
| Live | Detect held Vibe session locks under ~/.vibe/logs/session/active; orphaned files and the cleanup lease are ignored |

## Roadmap

- macOS (SwiftUI, menu bar) first.
- Linux/Wayland equivalent later (tooling TBD: a Wayland bar widget via
  wlr-foreign-toplevel or a status-command for waybar/i3-style bars).

The data layer being shared, the Linux variant should reuse `miaou`
as-is.

## Desktop and Notification Center widget

The menu bar app supports macOS 13 or later. On macOS 14 or later, open the
installed Miaou app, use **Edit Widgets**, search for **Miaou**, and choose
the small, medium or large format.

| Size | Display |
|---|---|
| Small | Month cost (tokens fallback), budget progress and session activity |
| Medium | Month budget plus today's cost, requests and tokens |
| Large | Budget, remaining amount, today's metrics and a daily token chart |

Click the widget background to open the dashboard. The refresh button opens
Miaou and refreshes its data. The widget follows the app's language setting
and currency configuration.

A second widget, **Chaton**, only shows the animated cat in small and medium
formats. Choose **Chaton**, **Le Chonk** or **Nemochonk** in its **Cat** setting. Existing
widgets keep Chaton by default. Its configuration offers two animation modes:
**Always** loops the animation forever, **When a session is active** animates
while a Vibe session is live (same activity signal as the green dot above) and freezes the cat on
its rest pose otherwise. The **Colors** setting offers **By session** (brand
colors while active, grayscale when idle), **Always in color**, and
**Grayscale**, independently of the animation mode. By session remains the
default for existing widgets. The widget shares the menu banner's animation clock:
poses advance every 0.16 s and pause for 40 s to 2 min on each cat's rest pose
(the sleeping Chaton, the lying Chonk or the blinking Nemochonk). WidgetKit
receives 15 minutes of pose changes ahead of time, without crossfades between
poses. Refreshing the widget or reopening the menu preserves the current
pose and the remaining pause.
Both sizes use a minimal inset so the selected cat fills the available width.

The app publishes display metrics to a private App Group after each refresh.
The sandboxed widget reads that snapshot; it does not run the CLI or read Vibe
journals. Keep Miaou running for fresh figures. If it quits, the last snapshot
remains visible with its update age. Old session activity expires, and a new
calendar month asks you to reopen the app instead of showing the previous
month's spending as current. At midnight, daily metrics retain their date
until the app publishes the new day's figures.

WidgetKit controls refresh timing: Miaou requests another update after 60
seconds, and macOS may defer it. Desktop widget colors also follow macOS's
widget appearance settings.

The app bundle now builds with **full Xcode**, using native app and extension
targets. Swift Package Manager remains available for development and tests.
Both bundles use the same Apple signing identity and App Group. The builder
selects an available Apple Development identity automatically; override with:

```bash
SIGN_IDENTITY="Apple Development: Your Name (ID)" TEAM_ID=YOURTEAMID make -C app install-app
```

`APP_GROUP` can override the default `TEAM_ID.com.edjubert.miaou`.
`SIGN_IDENTITY=-` builds an ad-hoc development bundle; macOS widget activation
requires a valid Apple signing identity. The app and widget receive matching
build numbers, and installation unregisters older widget copies before
registering the installed extension.

## Settings

**Show in menu bar** controls the entire menu bar item, independently of
**Show in Dock**. Turn it off to hide both the icon and text while the desktop
cat and widgets keep working. The choice persists across launches; reopen
Miaou's main window to enable it again.

The menu window has a "Barre de menu" section with a segmented picker:
**Coût** (month-to-date cost), **Pourcentage** (share of the effective
envelope) or **Les deux** (`€68.75 (27%)`). The choice persists in
`UserDefaults` (key `barMode`). Without cost estimation, all modes fall
back to month tokens. A `•` suffix marks live sessions.

The icon picker offers **Logo**, **Chaton**, **Le Chonk**, **Nemochonk** and
**Aucune**. The
last one keeps the numbers only, with no glyph. Picking it replaces the older
"show icon" switch, and installs that still carry that switch off read as
**Aucune**. A bar set to no text keeps a logo, so the item never becomes an
invisible click target.

**Nemochonk** is a third pet: a clownfish body with a cat's head, drawn on the
same dot lattice as the other two. The body is solid clownfish orange, crossed
by two white bands capped in black. A dark front dorsal fin rises behind the
head, notched off from the orange rear dorsal fin edged in black, and an anal
fin mirrors it under the rear belly. The tail is a big rounded paddle with a
black rear margin that wags up and down. The head is the petit chat's own,
transcribed cell for cell and sitting one row lower, its left edge overlapping
the body's front wall: same ears, same eyes, same nose, same ramp. Its cycle swings the
tail through three poses and blinks once per loop; it rests on the blink, eyes
closed. Its colours are not the row ramp: the head cells take the ramp and the
body takes three clownfish tones appended after it, which desaturate in
grayscale like the rest.

The UI ships in English and French. It follows the system language by
default; the segmented language picker in the settings forces
Français or English (key `language`), which also localizes month and
day names.

## Status

Milestone 2: menu bar app consuming the single `miaou dashboard`
JSON endpoint. Bar shows the envelope percentage (tokens fallback) plus a
live-session dot; the window shows budget progress, today's usage, a
14-day token sparkline (Swift Charts), top-5 projects and quick commands.
The window's fourth tab, **Modèles**, breaks the last 30 days down per
model: a grid of stacked squares colored by model (the busiest day fills
the column), the exact split of a day on hover, and a table with requests,
tokens, cost and share. A segmented picker switches the grid between
requests and tokens. Colors cover the five biggest models of the period;
the rest merges into a gray "Autres (n)" row. Usage refreshes every 60 s
and on menu open. Running tasks are checked every
two seconds through `miaou status --json`, including ACP tasks whose lock
files remain present between prompts. The CLI binary is looked up in
the app bundle first (embedded by `make app`), then `~/.cargo/bin` and
Homebrew paths: GUI processes inherit a minimal PATH.

If Vibe leaves a finished task marked as running, expand the active sessions
in the menu or dashboard and click the moon button (**Force idle**) beside
the affected session. Miaou immediately clears its activity in the app,
desktop cat and widgets without stopping Vibe or modifying its journals
and locks. The choice survives app relaunches and ends automatically when
a new turn starts or the session lease changes. **Restore automatic
detection** in the menu or settings cancels all manual overrides.

When the CLI's calibration ledger holds a Console observation for the
current month, the month cost anchors on it (see the CLI README) and the
budget section shows the applied anchor: its cost and the time it was
recorded (`Ancre console : 190.05 € à 12 oct. 14:31`). The displayed
used amount is then anchor cost + local usage since, valued per completion.

The "Console month cost" field and "Anchor" button above that line record
the Console's current month total in the displayed currency at the current
time. Submit with the button or Return; both `190.05` and `190,05` are
accepted. After saving, the dashboard and menu bar refresh automatically.

The bundle carries LSUIElement (no Dock icon). Structure:
`Sources/Miaou` (app + CLI bridge), `Shared` (widget snapshot, view and
refresh intent), `Widget` (WidgetKit extension), `Sources/MiaouTests`
(CLI decoding and widget tests). `build-app.py` generates the native
Xcode project under `.build/native-app`; it is not checked into Git.
