# Seasonal themes

The desktop decorations follow the calendar. One `Season` per window of the
year, each bringing a screen effect and an accessory for the desktop cat. The
two winter seasons, the April showers and spring are drawn today; the others are
declared so the settings and the code already speak about seasons, and so the
plan below can be picked up later.

## Calendar

Windows are calendar dates, not weather: the app never guesses where you live,
so the southern hemisphere simply gets the northern calendar for now.

| Window | Season | Screen | Cat | Drawn |
|---|---|---|---|---|
| Nov 1 → Dec 24 | Christmas | Snow falling and piling up | Santa hat | yes |
| Dec 25 → Mar 19 | Winter | Snow falling and piling up | Goggles, ski jumper and skis | yes |
| Mar 20 → Apr 30 | April showers | Rain falling in streaks, no accumulation, a small splash where each drop lands and where the pointer touches the bottom edge | Umbrella | yes |
| May 1 → Jun 20 | Spring | Petals falling, settling into a bed of grass and flowers | None | yes |
| Jun 21 → Sep 21 | Summer | A strip of sea and sand along the bottom, about 80 % of the width, with small waves breaking on it | Sunglasses and straw hat | no |
| Sep 22 → Oct 23 | Autumn | Russet leaves falling to the ground | None | no |
| Oct 24 → Oct 31 | Halloween | Zombies crawling out of the bottom edge, bats flying, spider webs | Green cat | no |

## Decisions taken

- The Halloween window is the eight days around the 31st, so the event stays
  an event. It used to be described as "Halloween → Christmas", which overlaps
  the Christmas window that starts on November 1st; the Christmas window wins
  because it is the longer, calmer one.
- The solstices and equinoxes are approximated to the day (20 March, 21 June,
  22 September) rather than computed astronomically: a decoration does not
  need the ephemeris.
- An effect or an accessory that is not drawn yet falls back to nothing
  (`CatAccessory.available`, `SeasonEffects.weather`). A season can therefore
  announce itself in the settings before its art exists, without pretending.
- The April showers window runs from the spring equinox to the end of April,
  and spring starts on May 1st: the giboulées are a March and April weather,
  and giving them May would leave spring two months long. The umbrella moved
  from autumn to them, since a lone umbrella in October has nothing to stand
  under.
- The spring bed is not a snow bank. The petals grow tufts of grass, one
  every four columns, and only one tuft in three carries flowers, in groves of
  two heads: four shapes and four colours, picked from the tuft's index so the
  mix never repeats in a visible pattern. A continuous drift in green would
  have read as snow with a filter on it.
- `Weather` is a closed set (none, snow, rain, petals) rather than a boolean: rain
  reuses the snow field, which already integrates real time and reads the
  season, but it never fills the bank. It does reuse the puff particles,
  short-lived and low, for the ploc of a drop on the edge and of the pointer
  on the bottom band.
- The user setting stays the wish, the calendar has the last word: snow runs
  only when the setting is on *and* the season calls for it.

## Wording: keep the mystery

The settings must never announce the catalogue. Everything a season shows is
written for that season alone, and stored per season: the section title, the
effect toggle, the paragraph under it and the cat accessory toggle. Nothing
lists the themes, nothing says "coming soon", nothing is disabled in a way that
explains itself, and nothing mentions another season's effect. When the
calendar flips, the title, the toggle, the paragraph and the scenery change
together, and that change is the surprise.

A season whose effects are still to draw keeps its whole section out of the
settings (`Season.hasVisibleEffect`), rather than showing an empty theme. Its
strings exist and say "nothing on screen for this season", so nothing has to be
invented when the art lands.

## Dev override

Two switches, deliberately small:

```bash
# At launch, in any build: only a process started from a terminal sees it.
MIAOU_SEASON=winter ~/Applications/Miaou.app/Contents/MacOS/Miaou

# Through the preferences, in a build made for it, so a release cannot be
# talked into the wrong theme by a stale default:
make -C app dev
defaults write com.edjubert.Miaou seasonDevOverride halloween
defaults delete com.edjubert.Miaou seasonDevOverride   # back to the calendar
```

`Season.effective()` applies the override, `Season.current(at:calendar:)` stays
pure so the tests keep pinning the real calendar.

## Where it lives

- `Season.swift`: the windows (`Season.current(at:calendar:)`), what a season
  shows (`SeasonEffects`), and the cat accessories (`CatAccessory`). Pure and
  tested: `SeasonTests` pins every boundary.
- `SnowOverlay.swift`: refuses to start when the season has no weather, and
  draws flakes or rain streaks from the same field.
- `Decoration.swift`: what the cat wears, drawn on its own dot grid
  (`SantaHat`, `SkiGear`, `Umbrella`).
- `DesktopPet.swift`: the season's accessory dresses the cat.
- Settings: the snow section became a **Season** section that names today's
  season, its effect and its accessory.

## Next steps, in the order they make sense

1. Turn `SeasonEffects` into a list of independent effects (`SeasonEffect`
   protocol with `apply`, `tick`, `clear`) so a season can compose several:
   snow plus a Santa hat, sea plus sunglasses, zombies plus webs.
2. The sea needs a different field model: a fixed strip with a wave function,
   not falling particles. Reuse the bank renderer for the shoreline.
3. The autumn leaves share the petals' particle code with their own sprite
   and a thinner bed.
4. Halloween needs a second particle layer that walks upward from the bottom
   edge, plus a green tint on the cat glyph and a web overlay.
5. Each new accessory is one more `CatAccessory` case drawn on the pet's dot
   grid, next to `SantaHat`.
6. A "season" setting may be worth it later: follow the calendar (default),
   force one season, or disable decorations entirely.
