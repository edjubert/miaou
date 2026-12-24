# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.13.0] - 2026-12-24

### Added

- **Valentine's Day**: on February 14, rose petals fall across the desktop
  and a second cat joins the red and pink desktop pet. With seasonal
  accessories enabled, Cupid wears heart-shaped glasses and fires a
  heart-tipped arrow as it approaches its companion. Hearts rise from the
  companion until the cats meet, kiss for ten seconds, and go their separate ways.
- On Valentine's Day, a burst of hearts celebrates every 10 love.

### Fixed

- Desktop cats stay on their own display when a negative ground offset
  lowers them past its bottom edge, preventing jumps between stacked displays.

## [0.12.0] - 2026-12-23

### Added

- Hold Command over the desktop cat to keep it still. Small pointer
  movements pet it and send hearts flying. Command-drag picks it up,
  and releasing it above the ground lets it fall back down.
- The Settings window shows the cat's daily love total. It resets at
  local midnight, and a burst of hearts celebrates 10 love and every
  multiple of 100. The cat can ask for pets once or twice a day.
- **Christmas mode** now lets you turn off Santa's sleigh. The snow bank still
  sinks away when you switch desktops with the sleigh off.

## [0.11.0] - 2026-12-21

### Added

- **One-click update**: the update banner now installs what it announces.
  One click downloads the release archive in the background, checks it
  against the release's `SHA256SUMS` and against the signature of the
  extracted bundle, then replaces `Miaou.app` and relaunches once the app
  quits. The previous bundle comes back if the copy fails, and
  `~/Library/Logs/Miaou/update.log` says what happened. A build that cannot
  rewrite its own bundle (`swift run`, a disk image, a read-only folder)
  falls back to the release page.

## [0.10.0] - 2026-12-21

### Added

- **Nemochonk pet**: a third desktop pet alongside the chaton and the
  chonk, a solid clownfish body with the petit chat's head, a dark front
  dorsal fin, an orange rear dorsal fin, an anal fin and a big rounded
  tail with a black margin that wags. On the desktop the fish undulates
  vertically instead of bouncing on its paws, wider and slower than the
  cats, with a lazier tail cadence.
- **Snow counters**: the season settings count the bank width the cat,
  the pointer and the automatic cleaning (the thaw, a desktop switch,
  Santa's sleigh) clear, and the average depth of new snow, read like a
  forecast in centimeters per square meter. Each screen converts its
  points at its own physical width, falling back to one millimeter per
  point, and a reset button zeroes the counters. Totals persist in
  `~/.config/miaou/snow-stats.json`.

### Changed

- **Dropdown pickers**: the settings pickers become dropdowns, with
  readable labels for the pet size and the season intensity.

### Fixed

- **Stuttering snow**: the cat and the snow each polled the window server
  five times a second, and the animation's Core Animation commits queued
  behind them on the connection lock, which a sample of the running app
  showed eating a fifth of the main thread's time. One shared observer
  now polls every half second on a utility queue.
- The widget target sources in `build-app.py`, and a floating point drift
  between the glass backdrop and the dot outline.

## [0.9.1] - 2026-12-15

### Added

- **Per-model breakdown**: the new `miaou models` command and the
  dashboard's `models` / `daily_models` fields report usage per model,
  merging the alias, canonical and versioned names of the same model. The
  app gains a **Modèles** tab: a 30-day grid of stacked squares colored by
  model, the exact split of a day on hover, and a table with requests,
  tokens, cost and share, switchable between requests and tokens.

### Changed

- **Every screen**: the screen option of the desktop cat and of the seasonal
  effects widens from Both to All. All puts one companion and one overlay on
  every connected display, in the order the system reports them, and a
  display plugged in later joins on its own. A stored Both keeps its
  multi-screen choice.

### Fixed

- The weather no longer stays frozen after a screen wake. Pausing the overlay
  on screen sleep leaves its windows showing their last frame, and the wake
  notification was the only way back to a running driver: when it did not
  arrive, nothing moved again until the app was relaunched. The overlay now
  checks that frames keep landing and arms the driver again, never while the
  display is asleep. Relaunching Miaou restores a frozen overlay meanwhile.

## [0.9.0] - 2026-12-13

### Added

- **Snow on the windows**: what falls settles on the roofs of the other apps'
  windows, winter and Christmas alike. A ledge keeps half of the snow
  that reaches it and the rest falls past; what stays piles no deeper than a
  hand's width, sheds a small clump every few seconds, tapers down to the ends
  of every edge and starts inside the window's rounded corners. The Stage Manager
  thumbnails and the notch companion are kept out by geometry, which the window
  server always reports, with or without the screen recording permission.
- **Rain on the windows**: the April showers and the autumn rain hit the edges
  of the other apps' windows instead of falling through them. A drop splashes
  on the first ledge under it and is gone, and one the wind pushes across a
  window's flank splashes on the side it crosses. The autumn leaves fall past
  the roofs to the bed.
- **Full-screen stand-down**: a display another app takes over, a video or a
  whole app under its own custom full screen, hides the weather, the bank and
  the cat on that display alone, frozen until the take over ends. A setting,
  off by default, keeps the effects up over a full screen for whoever wants
  the cat walking over a film.

### Fixed

- Fast rain no longer jumps across the screen on a late frame: whatever falls
  advances by at most one frame's worth per tick, so a main-thread hiccup
  slows the fall instead of teleporting it.
- A blizzard no longer swallows the snow a moved window drops: the released
  flakes ride in a headroom above the ambient particle cap, and the fall
  thins back to its own quota as they land.


## [0.8.0] - 2026-12-12

### Added

- **Seasonal themes**: the desktop decorations follow the calendar. Both winter
  seasons are drawn. Christmas dresses the cat in a Santa hat. Winter gives it
  blue goggles closed all the way round, a white ski jumper over the whole body
  and a ski under the paws, which lifts it out of the screen edge so the gear
  stays whole. The settings only ever speak about today's season: one
  section, its own wording, nothing about the others. `docs/seasons.md` holds
  the calendar and what each window will bring.
- **April showers**: a new window from the spring equinox to the end of April,
  with rain instead of snow. The streaks run off the bottom edge and never pile
  up, and the cat holds an umbrella. Spring now starts on May 1st.
- **Spring**: petals drift down over the windows and grow tufts of grass along
  the bottom edge, one tuft in three carrying a grove of flowers in four shapes
  and four colours.
- **Summer**: a thin strip of beach runs along the bottom of each screen.
  Sandcastles appear on it at random, in five shapes and every size up to the
  height of the cat (a tower on a hill with a flag, a bucket tower, a keep,
  terraces, drip spires), and now and then a plastic bucket or shovel in a vivid
  colour lies beside one, painted beach huts stand among them as on the Île
  d'Oléron: white boards, four stripes of paint, a white door and a gable roof,
  white or painted in another colour, all of it narrow enough to be the cabin
  one changes in.
  Striped parasols, deckchairs, surfboards planted in
  the sand, beach balls and seashells appear among them, now and then an
  ice-cream tricycle (a striped canopy with a scalloped edge over a freezer box
  on wheels, a waffle cone with two scoops and a cherry on top, one a screen at
  most), and crabs
  scuttle across the sand,
  stopping and turning back, before they go under it again. The cat and the
  pointer sweep away whatever they cross, in a spray of sand, and what they
  reach does not always fall: a ball rolls off and bursts, a parasol, a
  deckchair and a surfboard take off spinning and the sand swallows them where
  they land, the ice-cream tricycle drives off the screen, a crab runs a few
  body widths before it dives. Switching desktops washes a breaking wave over the
  beach from one edge, its lip curled over a hollow, which carries off what it
  passes, fades in and out, and falls into foam towards the far edge. The cat wears sunglasses,
  which the season's accessory toggle turns on and off. The intensity step sets how
  many things the beach
  holds and how fast it fills.
- **Autumn**: leaves in five colours, from gold to red through the oranges,
  drift down over the windows, each turning on its own axis and tumbling as
  it falls, and a light rain falls with them. A drop that reaches the bottom
  plops on the bed and throws a few droplets that die out, like the April
  showers. The leaves settle into a thin bed along the destination edge, where
  each one adds a leaf of its own colour where it falls, so the heap
  accumulates as mixed leaves and not as a bar of mud. A landed leaf is drawn as
  three leaves in the colour it fell in, about the size of a leaf in the air,
  fell in and in one of the two shapes the fall uses, all of it cut by the heaped
  profile the snow uses, so the bed lies as one lit of leaves with a soft crest. Nothing is drawn under the blades. The leaves are bigger and fall faster than the spring petals, the rain
  only comes from the third step up, and the cat ploughs the bed as it ploughs
  the snow: what it crosses goes, and flies up in the colours of the leaves it
  lifted.
- **Halloween**: jack-o'-lanterns with a lit face (three faces) come up along
  the bottom edge, and grey tombstones with RIP cut into them come up, leaning,
  each followed by a zombie that claws its way out (a hand first, then the body,
  arms up, then out in front as it shuffles) or a skeleton that climbs straight
  out, its jaw chattering and a hand waving. The stone stays where it opened
  until the cat or the pointer smashes it on the way through, and it falls into
  a heap of grey gravel; a pumpkin they cross bursts in an orange splash, seeds
  and all. A touch bursts a zombie in a red cloud and makes a skeleton fall
  apart, bone by bone, into a heap that sinks away. Bats beat their wings across the sky, witches ride their
  brooms with their cloaks streaming and sparks falling off, spiders come down
  their white thread, hang, and climb back up, and the cat is painted in a green
  ramp of its own. Every sprite is drawn to be read small and to show over a
  white window as well as a black one.
- **Christmas sleigh**: at Christmas, switching desktops no longer sinks the
  snow bank. Santa's sleigh crosses the screen instead, in from the left or the
  right at random, two reindeer in harness ahead of it (the lead one with a red
  nose), Santa in the sleigh with a sack and a stack of gifts, gold dust in its
  wake, and clears the bank under its runner as it passes, throwing the snow up
  as the cat does. The rest of the winter keeps the sinking bank and the snow
  globe.
- A development switch to force a season: `MIAOU_SEASON` in any build, or
  `seasonDevOverride` behind `-DSEASON_DEV` (`make -C app dev`).

## [0.7.1] - 2026-12-09

### Fixed

- The snow keeps its screen refresh instead of falling back to a plain timer.
  A display link created before the app has its display connection never
  delivers a frame, which left the snow on a 60 Hz timer that is not aligned
  with the screen, and read as small stutters. The link is now retried every
  fifteen seconds and taken back as soon as it delivers.

## [0.7.0] - 2026-12-09

### Added

- **Update check**: at launch, at most once a day, the app compares its
  bundled version with the newest tag published on GitHub's releases API and
  announces a newer one in the menu window. Settings → Mises à jour turns the
  automatic check off, checks on demand and shows the last check time. The
  download action opens the release page: Miaou does not update itself. This
  is the app's only network call, one unauthenticated GET of public data.

## [0.6.10] - 2026-12-09

### Fixed

- The snow no longer freezes when the screen's display link never delivers a
  frame, which is the case on some Macs: a watchdog falls back to a 60 Hz timer
  after a second and a half.
- App Nap no longer throttles the desktop cat and the snow to a standstill while
  the app sits in the background, and both stop simulating while the screens
  sleep.

## [0.6.9] - 2026-12-09

### Added

- A fourth menu bar icon style, **Aucune**, keeps the numbers without a glyph.
  It replaces the separate "show icon" switch, and an install that still
  carries that switch off reads as **Aucune**.

### Changed

- The snow takes its frames from a display link on every screen refresh
  instead of a free-running timer, so its motion stays on cadence at the
  screen's own rate, and each flake only moves its position instead of
  rebuilding its frame. Together these cut the overlay's cost by a third.
- The menu bar cat animates at a sixteenth of its previous rate: every frame
  re-renders the whole status item, which cost an order of magnitude more than
  the glyph it moves. At 2.5 seconds per frame the cat still breathes without
  keeping the app awake.

## [0.6.8] - 2026-12-08

### Added

- Optional **snow** over the whole screen: one transparent click-through window
  per selected display, flakes with their own terminal speed and sway, and a
  bank that piles up along the bottom edge and melts slowly. The walking cat
  ploughs the bank it crosses, leaving a slope the snowfall fills back in, and
  the moving pointer wipes the snow it sweeps. The removed snow is thrown in the
  air, falls back and fades instead of vanishing, and a saturated bank keeps
  its relief instead of flattening into a bar. Switching desktop sinks the bank
  away on that screen alone, in a third of a second rather than blinking out,
  and shakes the airborne snow like a snow globe. Five intensity steps ported
  from CadencR's season mode, off by default, stopped by the Reduce Motion
  setting.
- Optional **Santa hat** on the desktop cat: a white brim across the head, a red
  cone and a white pompom, six dot rows tall and drawn over the crown so it
  reads as worn. The companion grows three dot rows taller to fit it, so the cat
  keeps its dot size and stands on the same line, and the hat follows the head
  when the cat lies down.
- Add **Force idle** to active sessions in the menu and dashboard, with a
  persistent override for the current Vibe turn and automatic detection on
  the next prompt. A restore action cancels manual overrides.

### Fixed

- Verify bundled CLIs expose a distinct activity token for each resumed turn.

## [0.6.7] - 2026-12-02

### Fixed

- Estimate Vibe costs using the model active for each completion, including
  when the model changes within a session.
- Preserve the attributed model in the local archive through journal
  compaction and session pruning. Apply the same pricing to usage after a
  Console anchor.

## [0.6.6] - 2026-11-10

### Added

- Desktop cat end-of-session setting: sleep immediately in place or walk to
  the nearest screen edge before sleeping (default), turning around if needed.
- Animated cat SVG exports in `chaton.svg` and `chaton-carre.svg`.

### Fixed

- Restore the CLI's `status` subcommand used by the app's activity polling.
- Session activity follows Vibe's explicit turn state: completed, failed and
  interrupted ACP tasks stop counting as active even when their server keeps
  the session lease. Resumed and long-running tasks remain detectable.
- The app checks activity every two seconds without rescanning usage history.
  Older dashboard responses cannot restore a task already reported as finished.
- App builds embed the CLI rebuilt from the same checkout by default, instead
  of silently using an older globally installed binary.
- App builds and installs validate the selected CLI's activity detection,
  including explicit `CLI_BIN` artifacts, before replacing the installed app.

## [0.6.5] - 2026-11-09

### Added

- Projects are grouped by git remote when the session's working directory is a
  git repo (key `host/owner/repo`), with the raw remote URL and the linked
  worktree paths shown per project; non-git directories keep the basename.
- The Months view shows the full monthly history, not just the plan month.
- Desktop cat: pet selector (Chaton / Le Chonk) independent of the menu bar
  icon, color mode (Session / Always / Grayscale), per-screen-kind bottom
  offset sliders (-10..+10 pt) and a walking speed slider (10..120 pt/s).
- Speech bubble: own glass intensity slider (full Liquid Glass by default) and
  border dots matching the cat's pixel size and spacing.

### Changed

- The desktop cat walks on the physical bottom edge of each screen, so its
  position is identical on every display regardless of Dock or DPI.
- Dot grids snap to whole device pixels per screen scale, so small sizes keep
  a visible margin between pixels; the glass backdrop is clipped to the dot
  outline and no longer sticks out past the pet.
- A message wrapped in FEATURE_NAME markers is shown as a small gray
  "Renamed session:" label above the white output; the "Vibe session" title is
  hidden for those messages.

### Fixed

- Session liveness: ACP-held leases (user sessions driven through ACP) count as
  active again; only vibe-app-server leases are excluded, now matched on the
  full command line since the Vibe tools are Python scripts.

## [0.6.4] - 2026-11-09

### Added

- Desktop cat pet selector: Chaton or Le Chonk for the desktop companion,
  independent of the menu bar icon.
- Desktop cat color mode: Session (default), Always, or Grayscale, replacing
  the "color while moving" toggle.
- Speech bubble glass intensity slider; the bubble keeps its Liquid Glass
  background by default.

### Changed

- The speech bubble's border dots match the desktop cat's pixel size and
  spacing at every size.

## [0.6.3] - 2026-11-09

### Fixed

- Desktop cat dots keep a visible margin at every size: the dot grid snaps to
  whole device pixels with a gap of at least two device pixels, so the small
  size no longer merges adjacent pixels.
- The desktop cat's glass backdrop no longer sticks out past the pet: it is
  clipped to the dot outline and only fills the gaps between dots.

## [0.6.2] - 2026-11-08

### Fixed

- The desktop cat no longer falls asleep when it reaches a screen edge while a
  session is active or while animation is set to always. It only sleeps at an
  edge when no task is in progress; otherwise it turns around and keeps walking.

## [0.6.1] - 2026-11-08

### Added

- Desktop cat screen selector: Primary (default), Built-in, or Both, applied
  live and remembered across launches. Each selected display has its own cat
  and synchronized speech bubble. Display changes update placement automatically;
  unavailable built-in displays fall back to the primary display, and selecting
  Both never duplicates the cat when primary and built-in are the same display.

### Changed

- Hovering the desktop cat keeps its glass background at the selected intensity.
  The hover still triggers a hop and an independent walk toward a screen edge.

## [0.6.0] - 2026-11-07

### Added

- Optional speech bubble above the desktop cat: show a short excerpt of the
  newest completed answer among active or just-closed Vibe sessions for five
  seconds, once per message. The bubble follows the cat and stays within the
  screen. Journal reads run in the background; unfinished and tool-call
  completions are ignored.
- Desktop companion size selector: S, M (the current size, default), or L.
  Changes apply live, persist, and preserve the current walk.

### Changed

- Desktop speech bubbles match the cat with a Liquid Glass background,
  a stepped square-dot border in brand colors and monospace text. The cat's
  glass intensity slider also controls the bubble's background.

### Fixed

- Closing a Vibe session no longer hides its final speech bubble early or
  drops an answer flushed just after the session closes. Bubbles remain visible
  for their full five seconds, and already shown replies from other sessions
  cannot hide a new completion.

## [0.5.0] - 2026-11-07

### Changed

- The menu bar and widget pets' sleeping pause lasts a random 40 s to 2 min
  instead of a random 5–20 s.
- The main window's liquid glass cards use the clearest glass variant
  (`.clear` on macOS 26+, `.ultraThinMaterial` before), so the background
  shows through more.
- New **Animation** setting in the app's icon settings: the menu bar pet
  animates **Always** or only **When a session is active** (the default,
  its previous behavior).
- The desktop companion stays gray at rest. Hovering wakes it for a
  hop and a walk to a bottom corner.
  A separate color setting allows brand colors during movement even without an
  active session.

### Added

- New **Show in menu bar** setting hides the entire menu bar item, independently
  of Dock visibility, without stopping the desktop companion or widgets.
- Independent **Animation** setting for the desktop companion: automatic walks
  always or only during active sessions (default), with 40–120 second pauses at
  screen edges. Hover stays responsive in both modes. When the last session
  ends, session mode finishes the current walk and then stays asleep.
- New **Glass intensity** slider for the desktop companion: fade the glass
  effect live from its full native appearance to completely hidden, keeping the
  dot outline visible. The setting persists and hovering still hides the glass.
  No glass is 0% on the left and the full glass effect is 100% on the right.
- Restore the desktop companion alongside the widget and menu bar settings.
  Its enablement persists across app upgrades.
- New **Show in Dock** setting: turn it off to hide Miaou's Dock icon and
  run as a menu-bar-only app (activation policy `.accessory`).
- Hovering the desktop companion makes it hop aside, rising by half its height
  and walking to a corner after landing, even when it was sleeping. Its glass body
  becomes transparent while hovered, keeping the dots visible and
  letting clicks pass through.

### Fixed

- Switching the desktop pet between Chaton and Chonk when a session starts or
  ends preserves its current trip to the screen edge instead of resetting it.
- `miaou dashboard` no longer runs synchronously on the main thread. The
  lock watcher fires exactly when a session ends (when the pet freezes),
  and a slow CLI call was blocking the menu bar for the whole subprocess.
- Installation unregisters all older widget copies, including superseded
  or disabled entries, before registering the installed extension.
- Installation rejects a widget signed with the restricted host entitlement
  `com.apple.private.chrono-extension-host`: static signature verification
  accepts it, but macOS refuses to launch it without an Apple provisioning profile.

## [0.4.0] - 2026-11-06

### Added

- Native main window with a sidebar for graphs, projects and settings,
  metric cards, tables, and a refresh action.
- Le Chonk in the menu bar and banner, selected automatically when Vibe's
  active model is Le Chonk or manually in the app's icon settings.
- Desktop widget **Chaton** (small and medium): shows only the animated cat,
  with a choice of **Chaton** or **Le Chonk** and a parameter to animate always
  or only while a Vibe session is active; brand colors while active, grayscale
  otherwise.
- The pet widget's **Colors** setting offers session-based colors, always
  in color, or grayscale, independently of the animation mode.

### Changed

- The menu bar focuses on budget, today's usage and active sessions;
  per-session folds show metadata and unfold on hover.

### Fixed

- Session activity requires both a held lease and recent metadata;
  leases held by `vibe-app-server` no longer count as active sessions.
- App settings use working native pickers and a grouped form.
- The Chaton widget shares the menu banner's 0.16 s animation steps and
  5–20 s sleeping pauses. Timeline refreshes preserve its pose and pause,
  and pose changes no longer use implicit crossfade transitions.
- Widget configuration labels resolve the app's English and French
  catalogs instead of displaying raw localization keys.
- Chaton and Le Chonk fill more of their widget: automatic content
  margins are disabled and internal padding is reduced.
- The always-on animation uses compact vector paths so macOS can accept
  its timeline archive instead of rejecting it as too large.

## [0.3.0] - 2026-11-05

### Added

- Session rows expose `title_source` and an `active` flag (OS lock held) in
  `miaou sessions` and `miaou dashboard` JSON; the dashboard's `active` list
  also carries `title` and `title_source`.
- Menu bar app: sessions render as folds. Live sessions are labeled
  `titre title_source.  session_id`; hovering a row shows a metadata popover
  without flickering, clicking anywhere on a row toggles the fold, and
  clicking the id copies it to the pasteboard. The live section is a fold
  with a generic label showing the active session count.
- `make install` at the repo root builds the app and installs it into
  `~/Applications`.

### Fixed

- Budget config accepts integer USD amounts: `monthly_usd = 255` was silently
  dropped (only TOML floats were read), leaving the menu bar without a
  percentage once the plan cache no longer provided a default.
- Installing the app quits a running instance started from the installed
  bundle, so relaunching cannot keep serving the old binary from memory.

## [0.2.1] - 2026-11-02

### Added

- Native macOS desktop and Notification Center widget in three sizes, with
  monthly cost and budget, today's usage, session activity and a daily chart.
- Widget refresh action and dashboard link, localized in English and French.
- Console cost input to anchor the month's estimate on the latest observation.

### Changed

- App bundles build with native Xcode app and WidgetKit extension targets,
  sharing a signed App Group and matching build numbers.
- Installation registers the widget and removes obsolete extension candidates.
- App and CLI versions share a single source of truth.

### Fixed

- Session activity checks the held OS lock instead of the lock file's age,
  ignoring orphaned files after a process exits and Vibe's cleanup lease.
- Open sessions stay active even when their lock file is older than five minutes.
- Widget activity expires from the latest verified observation rather than
  the lock file's modification time.
- Console cost adjustment remains available before the first anchor.
- CLI subprocesses inherit the app's environment when no override is supplied.

## [0.2.0] - 2026-10-12

### Added

- Daily chart hover: moving the cursor over a bar dims the others and shows a popover with the day and the exact token count.
- Localized short units on the daily chart y-axis: `M`/`B` in English, `M`/`Md` in French, instead of scientific notation.
- Per-session pricing with model attribution and USD to EUR conversion.

### Changed

- Daily chart: per-bar value labels and x-axis day labels are hidden; the details live in the hover popover.

### Fixed

- `calibrate add --at` accepts a local time without offset.

## [0.1.0] - 2026-10-07

First release: the fused monorepo (Rust CLI + macOS menu bar app).

### Added

- CLI (`miaou`) tracking Mistral Vibe usage (tokens, requests, estimated cost) from local session journals: `summary`, `daily`, `projects`, `sessions`, `events` and `watch` subcommands.
- Monthly aggregation with natural month reset.
- Monthly budget with plan defaults, manual config and PAYG overage display.
- Plan type exposed from Vibe's `whoami` cache.
- Price calibration against Mistral Console costs (`calibrate`).
- Configurable display currency, surfaced in the dashboard JSON.
- Append-only event archive with snapshot floor.
- `dashboard` JSON endpoint with active session detection.
- macOS menu bar app (Miaou.app): menu bar label with selectable display mode (cost, percentage, both, none), cat glyph icon colored by session liveness, green status dot for live sessions.
- In-app analytics window with daily/monthly/sessions tabs, budget section, today section and projects share bars.
- App bundle with launch-at-login support.
- UI localized in English and French, with an in-app language picker.
- Version badge in the menu footer.

### Notes

- Local data only: no credentials, no undocumented APIs. Other machines and surfaces are invisible to it.
