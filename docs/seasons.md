# Seasonal themes

The desktop decorations follow the calendar. One `Season` per window of the
year, each bringing a screen effect and an accessory for the desktop cat. The
two winter seasons, the April showers and spring are drawn today, and so is the
summer's screen effect (its cat accessory is not); the others are declared so
the settings and the code already speak about seasons, and so the plan below can
be picked up later.

## Calendar

Windows are calendar dates, not weather: the app never guesses where you live,
so the southern hemisphere simply gets the northern calendar for now.

| Window | Season | Screen | Cat | Drawn |
|---|---|---|---|---|
| Nov 1 → Dec 24 | Christmas | Snow falls and piles up. Switching desktops clears the bank, with an optional pass by Santa's sleigh | Santa hat | yes |
| Dec 25 → Mar 19 (except Feb 14) | Winter | Snow falling and piling up | Goggles, ski jumper and skis | yes |
| Feb 14 | Valentine's Day | Rose petals drift down and disappear at the bottom of the screen | The red and pink desktop cat wears Cupid's costume and fires a heart-tipped arrow as it approaches its companion. Hearts rise from the companion until the cats meet. They stop for ten seconds to kiss, then go their separate ways. A burst of hearts celebrates every 10 loves | yes |
| Mar 20 → Apr 30 | April showers | Rain falling in streaks, no accumulation, a small splash where each drop lands and where the pointer touches the bottom edge | Umbrella | yes |
| May 1 → Jun 20 | Spring | Petals falling, settling into a bed of grass and flowers | Flower crown | yes |
| Jun 21 → Sep 21 | Summer | A thin strip of sand along the bottom, where sandcastles (up to the height of the cat, a plastic bucket or shovel beside some), parasols, deckchairs, surfboards, beach balls, seashells and ice-cream tricycles appear at random, and beach huts painted like the ones on the Île d'Oléron, and crabs scuttle across; the cat and the pointer sweep away what they cross, in a spray of sand, though a ball rolls off and bursts, a parasol, a deckchair and a surfboard fly away, the tricycle drives off the screen and a crab runs before it dives. Switching desktops washes a wave over it | Sunglasses | yes |
| Sep 22 → Oct 23 | Autumn | Leaves in five colours, from gold to red, bigger and faster than the spring petals, turning on their own axis, mixed with a light rain whose drops plop where they land, and settling into a thin bed of leaf pixels, each cell the colour of the leaf that fell there | None | yes |
| Oct 24 → Oct 31 | Halloween | Pumpkins carved and lit along the bottom edge, and tombstones coming up, each followed by a zombie clawing its way out (a hand first) or a skeleton climbing out, bursting in a red cloud or falling into a heap of bones when the cat or the pointer crosses them (a pumpkin splashes in orange and a stone falls into grey gravel), with bats and witches crossing the sky and spiders coming down their white threads | Green cat | yes |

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
- The autumn bed accumulates, it is not painted. The first attempt stacked
  gold, orange and red bands from the crest down, and it read as a bar of mud
  with a coloured rim. A leaf that lands now adds one leaf of its own colour,
  five points tall and as wide as its column, oldest at the bottom, and one
  layer per colour paints the leaves that colour laid. A column stops at its
  ceiling: the oldest leaves are eaten away rather than dropped, so the stack
  stays short and the heap keeps its shape. Each leaf that fell is drawn as three
  leaves in the colour it fell in, about the size of a leaf in the air: they spill
  over the column and over each other, so the heap lies, and what is under them
  still shows. A blade takes one of the two shapes the fall uses and is turned a little
  off the vertical. There is no bed drawn underneath: the blades are the bed, cut
  by the snow's heaped profile taken through three rounds of the average, so the
  heap lies as one lit of leaves with a soft crest instead of a row of spikes.
- The autumn rain does not join the bed, it plops on it: a drop that reaches
  the ground throws the same short-lived droplets as the April showers and is
  gone. Rain comes with the third step and above: the two softest keep only the
  leaves. A droplet is water, so it keeps the plain grain instead of being drawn
  as a leaf. The cat ploughs the leaf bed as it ploughs the snow: it takes the
  cells it crosses, top first, and what it takes goes up as bits of leaves in
  the colours they had in the heap.
- Halloween is a night, not a particle. A tombstone comes up first, then a hand
  for a zombie, then the body: a skeleton has no hand and climbs straight out
  behind its stone. The stone stays where it opened until the cat or the pointer
  walks through it and smashes it into gravel, up to eight of them making room
  for the next, and a pumpkin it walks through splashes in orange. A touch
  bursts a zombie in a cloud of red and leaves a skeleton in a heap of bones
  that fades on its own, and the cat is painted green by its own ramp. New
  graves and pumpkins keep a stone's width from what is already on the ground,
  so that no two stones are drawn one over the other.
- The Halloween sprites are drawn to be read at the size they are: a zombie or
  a skeleton is half a cat high, so they are chunky, outlined and flat in two or
  three tones. The screen may be white or black behind them, so a pale shape
  (bone, skin, stone, pumpkin) is outlined in the dark and a dark one (bat,
  spider, the witch's hat) is edged in a lighter violet. All of it is drawn from
  the state of the model alone, on the shared `Sketch` canvas, one path per ink:
  `HalloweenArt` holds the palette and the order, and `UndeadArt` (mound, hand,
  zombie, skeleton, heap of bones, red cloud), `GraveyardArt` (tombstones,
  pumpkins) and `SkyArt` (spider, bat, witch) hold the creatures. They move with
  the model's own clocks: a zombie climbs with its arms up and lowers them,
  then walks; a skeleton's jaw chatters and one hand waves; the wings beat; the
  spider's legs work while it moves and while it hangs; the witch's cloak and
  hair stream. A creature mirrors the way it faces, and what rises is drawn
  lower and cut by the edge of the screen, so nothing needs a mask. A touched
  skeleton falls in the very parts it is drawn in (legs, pelvis, ribs, arms,
  skull), each turning about its own middle, so the heap starts as the skeleton
  and nothing jumps; the red cloud and the heap thin out by shrinking and
  sinking and not by fading, since a layer has one opacity for every creature on
  it. A smashed pumpkin and a smashed stone are `Halloween.Wreck`s of their own:
  the pumpkin goes up in an orange cloud with rind, seeds, its carved eyes and
  its stem thrown up and falling back, and the stone shakes and cracks, then
  breaks into pieces that each fall from where they were in the slab and settle
  into a heap of gravel under a puff of grey dust, which then sinks. A witch
  and a spider are drawn at two thirds of their first size (`witchScale` and
  `spiderScale` in `SkyArt`), the owner having found them too big once they
  were drawn properly. The tombstone is the one the owner drew: a grey slab with a rounded top,
  RIP cut into it, moss and grass at its foot, and the thread of a spider is
  white and 0.6 points thick, over a faint dark halo that keeps it visible on a
  white window.
- The spring bed is not a snow bank. The petals grow tufts of grass, one
  every four columns, and only one tuft in three carries flowers, in groves of
  two heads: four shapes and four colours, picked from the tuft's index so the
  mix never repeats in a visible pattern. A continuous drift in green would
  have read as snow with a filter on it.
- The summer is not a seaside. The first plan was a strip of sea and sand with
  waves along the bottom; it was dropped on purpose, and what is left is a
  floor: a ribbon of sand, 5 to 14 points deep (a tenth of the cat), whose only
  job is to plant what stands on it. Do not bring the sea back.
- The beach is `Weather.beach`, a fifth value of the closed set: nothing falls,
  but the effect rides on the same field, panels and clock as the others. Its
  model is `Beach`, not `WeatherField`: the field only holds one, and carries the
  grains it throws up. Everything on it is sized on the cat (`bedsPerCat` beds
  high, without its decoration).
- What stands on the beach is a `BeachItem` of one of twelve kinds: five
  sandcastles (a tower on a hill with a flag, a bucket tower, a keep between
  two towers, terraces, drip spires), a parasol, a deckchair, a surfboard
  planted upright, a beach ball, a pair of seashells, an ice-cream tricycle: a
  freezer box on wheels under a striped canopy with a scalloped edge, a waffle
  cone on top with two scoops, a drop and a cherry, facing either way, and a
  beach hut, the simple kind they have on the Île d'Oléron: white boards with
  four stripes of paint between them, rising to the roof, a white door with its
  hinges and its latch, a gable roof whose bargeboards run down the two slopes,
  white one hut in three and painted in another colour of the palette the rest
  of the time, and a little diamond window in the gable. Nothing else: no porch, no
  skids, no name board. The stripe takes one of the six vivid colours. The
  castles are the beach,
  from 30 % of the cat's height up to all of it, and some carry a plastic
  bucket or shovel; the rest is its company, each with its own proportions (a
  parasol, a surfboard or a tricycle rises over the cat, a beach hut stands a
  head over it and no wider than a changing cabin has to be, shells stay at its
  ankles), and the tricycle comes about one time in eight, and never more than
  one a screen. Items appear one at
  a time on a timer, never under the cat or the pointer and never closer than
  a gap to another, until `Beach.limit` says the screen is full (one per two
  cat heights of width at the reference step, scaled by the step's density);
  `itemCap` guards against a runaway beach.
- There was a cooler too. It went: drawn at the size of a cooler, a box with a
  lid is just a box, and nobody could tell what it was. Anything added to the
  beach has to read at the size of a cat's paw, on a screen that is not Retina:
  check it at real pixels, not only magnified.
- Items follow the spring's rules: one stays until the cat or the pointer
  crosses it, and then it goes, toy and all, in a spray of sand. What does not
  fall where it stands carries a `BeachItem.Motion`: a ball rolls off, turning
  as it covers ground, and bursts as it stops, a parasol, a deckchair and a
  surfboard lift off, turn twice round, drift, and the sand swallows them where
  they land, in a spray of their own, and the ice-cream tricycle drives off at a
  steady pace, upright, handlebars first and never backwards, until it is past
  the edge of the screen. The castles, the shells and the beach huts fall at
  once.
- A desktop switch washes the beach: a wave comes in from one edge or the
  other, at random, and crosses the screen in a second and a half, taking what
  the cat would have taken as it passes, in the same spray, and leaving the sand
  bare behind it. The beach fills again on its own clock. It is a `Beach.Wave`
  (a front, a heading, a pace) and nothing more: how it looks is drawn from how
  far across the screen it has got, by `BeachWave`. It is a breaking wave seen
  from the side, nine tenths of a cat high, which comes in small and barely
  curled, rises and curls its lip over a hollow, and falls into foam towards the
  far edge. It fades in and out, so it never pops. Its front is the foot of the
  wave, the most advanced point of the picture: what the model sweeps there is
  what the water is about to cover. It is drawn over the items on five layers,
  deep water, the body with its edge, the pale crest, the foam (on the lip,
  along the crest, at the foot and in a lace on the sand ahead) and the spray.
  The foam churns a few times a second with the distance run, not with every
  frame, so that a wave crossing in a second and a half shimmers instead of
  strobing. `SnowController` already listens for
  `activeSpaceDidChangeNotification`: `WeatherView.spaceChanged()` sends the wave
  in for the beach.
- When **Show Santa's sleigh** is enabled in Christmas mode, a desktop switch
  sends the sleigh in from one edge or the other at random. It crosses the screen
  in two and a half seconds and clears the bank under its runner as it goes, in
  the same spray of snow as the cat. The setting is on by default. With it off,
  the bank sinks and the flakes shake on a desktop switch, as they do in winter.
  `SnowController` combines `SeasonEffects.sleigh` with `SnowSettings.sleighEnabled`
  to set `WeatherView.sleighOnSpaceChange`. A `Sleigh` stores the front of its
  runner, its heading and pace, and the height of the cat. `SleighArt` draws it
  from those values.
  Two reindeer in harness run ahead of the runner, the lead one with a red
  nose, Santa sits in the sleigh behind it with a sack and a stack of gifts,
  and gold dust hangs in its wake, on one layer per colour: the pale colours
  (white, gold) have an outline layer of their own, stroked under the fill, so
  no outline runs across the joins inside a shape. The runner's tip is the front
  of it all, and what the field sweeps there is what the sleigh is about to
  cover; the reindeer fly a good half a cat above the floor, over a bank that is
  a third of a cat deep at most. The whole of it starts and ends off the screen,
  so nothing pops. The legs gallop, and the dust drifts, with the ground
  covered, a stride every seven cat heights, so that a sleigh crossing in two and
  a half seconds shows a gait and not a flicker. While it is out the bank is
  redrawn on every frame, instead of every quarter of a second, so that the
  edge of the plough keeps up with the runner. A second switch while it is out
  is ignored.
- The crabs are not items. They move, so the beach walks them: out of the sand,
  sideways at their own pace, stopping now and then, turning back at the
  edges, and under the sand again when their time is up. A cat or a pointer
  that reaches one startles it: it runs from it at nearly three times its pace,
  dives once the distance is covered or the screen edge stops it, and throws
  sand where it goes under. They are drawn every frame, apart from the still
  things, which are redrawn when `Beach.version` moves, and on every frame
  while something is in motion.
- The sand a fallen item throws up reuses the puff particles, in three tones of
  sand, and lands in the floor.
- `Weather` is a closed set (none, snow, rain, petals, beach) rather than
  a boolean: rain reuses the snow field, which already integrates real time and
  reads the season, but it never fills the bank. It does reuse the puff
  particles, short-lived and low, for the ploc of a drop on the edge and of the
  pointer on the bottom band.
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
  draws flakes, rain streaks or the beach from the same field.
- `Beach.swift`: the beach as a pure model, tested without a window: when an
  item appears and where, how crabs walk, what the cat and the pointer sweep
  away or send off. `BeachItem.swift` holds the data (an item, its toy, a crab,
  and the motion that carries a ball, a parasol or a crab off) and how the
  dice draw one. `BeachArt.swift` is the drawing, in vector paths and colours,
  and `BeachLayers.swift` the Core Animation layers that show it.
- `Decoration.swift`: what the cat wears, drawn on its own dot grid
  (`SantaHat`, `SkiGear`, `Umbrella`).
- `DesktopPet.swift`: the season's accessory dresses the cat.
- Settings: the snow section became a **Season** section that names today's
  season, its effect and its accessory.

## Next steps, in the order they make sense

1. Turn `SeasonEffects` into a list of independent effects (`SeasonEffect`
   protocol with `apply`, `tick`, `clear`) so a season can compose several:
   snow plus a Santa hat, sea plus sunglasses, zombies plus webs.
2. The straw hat that went with the sunglasses is the one piece of the summer
   left to draw: the sunglasses are on the cat now. The sea is not coming back:
   the beach stays a floor.
3. Each new accessory is one more `CatAccessory` case drawn on the pet's dot
   grid, next to `SantaHat`.
5. A "season" setting may be worth it later: follow the calendar (default),
   force one season, or disable decorations entirely.
