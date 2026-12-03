# Steal a Peptide

A Roblox base-stealing collector game: grab cute bead-creatures ("Peps") off the Ribosome belt, guard
them in your Lab, steal everyone else's, and fold two Peps into a new shape. See `PLAN.md`,
`CLAUDE.md` and `docs/GAME_DESIGN.md`.

## Open it in Roblox Studio

**Option A (no tools needed):**
```bash
powershell -ExecutionPolicy Bypass -File tools/build-place.ps1
```
Then open `build/StealAPeptide.rbxlx` in Studio and press **Play**. The whole world (plaza, Ribosome,
belt, 8 Labs, moats, bridges, Folding Chamber, Rumor Board, traps) builds itself from code when the
server starts. There's nothing to place by hand.

**Option B (Rojo, the plan's workflow):** install Rokit, run `rokit install`, then `rojo serve` and
connect from the Rojo Studio plugin. `default.project.json` maps `src/` the same way as Option A.

**Two-player test:** Studio → Test → Clients and Servers → 2 players → Start.

**DataStores in Studio:** Game Settings → Security → *Enable Studio Access to API Services* (test only).
If it's off, the game still runs but nothing saves, and you get a "Saving is off" toast.

## Controls
| Action | PC | Mobile |
|---|---|---|
| Grab / Buy / Steal / Pick up | `E` on the prompt | tap the prompt |
| Bank | walk onto a free pad in your Lab (or stand inside it for 2.5 s) | same |
| Collect coins | step on the gold plate | same |
| Lock your Lab | 🔒 button (right side) | 🔒 button above the jump button |
| Fold | carry your own Pep onto a Folding Chamber slot (needs 2) | same |
| Tug-of-war | mash `Space` / `E` / the TAP button | tap TAP |
| Name or trade a Pep | click/tap your own Pep on a pad | same |
| Burp the Ribosome | pull the lever next to it | same |

## Code map
```
src/shared/Config/GameConfig.luau   all tuning: rarities, prices, income, recipes, timers, passes
src/shared/Config/AudioConfig.luau  every cue; put uploaded asset ids here
src/shared/Util/PepBuilder.luau     procedural Peps (beads + face + hats + 8 fold shapes)
src/server/init.server.luau         boot order
src/server/Services/*               one service per system (server-authoritative)
src/client/Controllers/*            visuals, feel, UI, onboarding, client-side physics toys
tools/build-place.ps1               src/ -> build/StealAPeptide.rbxlx
```
Kid-sim switch: set the Workspace attribute `SimNoRewards = true` while playtesting. It hides coins,
coin popups and rarity labels so you can judge the bare game (kid-playtest-sim skill).

## Status by phase
| Phase | Status |
|---|---|
| 0 Environment | Rojo project, `rokit.toml`, Selene/StyLua configs. **Not done:** installing Studio/Rojo/Wally/Lune/OBS and the Studio MCP plugin (needs you). |
| 1 Research ingestion | **Not done.** It needs repo cloning and the YouTube study protocol. No video notes were invented. |
| 2 Greybox core loop | **Built:** Config, Ribosome, Plot, Carry, Economy, Steal, Membrane, Data (session-locked). Exploit guards in code (below). |
| 3 Feel pass | **Built:** Grab, Bank and Collect implemented to the GDD feel sheet (`FeelController`, `PepVisualController`). Before/after clips need OBS + you. |
| 4 Art & modeling | **Greybox only:** procedural bead Peps with 8 fold shapes, hats, candy-lab world from parts. No meshes or animations uploaded. Theme-safety check passed (see `docs/COMPLIANCE.md`). |
| 5 Depth systems | **Built:** Folding Chamber + deterministic recipes + duo-only Twin Star, Tug-of-war, plaza and Lab-door traps, Golden Ribosome, Evolve rocket, Foldex, Rumor Board, Pep personality AI. |
| 6 UI | **Built:** 3 always-visible HUD elements, shop, Foldex, settings, Pep menu, tug overlay, arrow onboarding. |
| 7 Audio | **Wired, not produced:** SoundGroups, adaptive music layers, ducking, pitch ladders. Until you upload real audio, built-in Roblox client sounds play as placeholders; music stays silent. |
| 8 Monetization & compliance | **Built:** 3 game passes (ids = 0 → "Coming soon"), receipt idempotency, PolicyService gating, TextService name filtering. Questionnaire draft in `docs/COMPLIANCE.md` for you to review. |
| 9 Analytics | **Built:** custom events `first_grab_seconds`, `steal_attempt`, `steal_success`, `tug_result`, `fold_attempt`, `evolve`, `session_end_reason`. Soft launch is yours. |
| 10 Videos & community | **Not started** (needs footage, accounts and your approval to post). |

## v0.2 additions (Nov 2026)
Cosmic + Secret rarities, 4 mutation coats, server-wide weather, 4 new folds (12 total), antenna
and halo hats, daily Lab Tasks, playtime gifts, friend boost, and a 📋 Tasks & Gifts menu button.
See `docs/GAME_DESIGN.md` systems 9–15. Fixed: `swoosh.wav` failed to load in play clients, so
whooshes now use the built-in `action_falling.mp3`.

## v0.3 additions
Pep Index (56 entries, +5% coins per 8), Candy and Electric coats + Sugar Storm / Thunderstorm,
Bubble Wand (defender toy, coins only), plaza Top Labs board, Steals leaderstat. See
`docs/GAME_DESIGN.md` systems 16–19.

## v0.8 additions
Candy fair props (`art/FairKit.glb` → `ServerStorage.Art.Fair`, asset 85570273923885): a tiered
fountain and two giant cupcakes on the north plaza, gumball machines by the spawn, lantern heads on
every lamp post, bunting along and across the belt, twisted Folding Chamber columns, pendant lamp
shades and scalloped door mats in every Lab. `DecorService` falls back to the old parts if the kit
is missing. The HUD now runs on `UIKit.luau` (3D candy buttons, shadowed panels with a dim
backdrop, icon wells, progress bars, sunburst/sparkle accents) with 12 new rendered icons; sources
are in `art/ui/` and `art/FairKit_and_UI.blend`. Audio is still the built-in placeholders.

The Ribosome is now a wind-up candy creature (`art/RiboKit2.glb` → `ServerStorage.Art.Ribo2`, asset
71046168625666): smooth body, round-eared head, collar, belt, arms, feet, name badge and a spinning
key. The Lab lock bubble is a fluted jelly dome in a rib cage (`art/ShieldKit.glb` →
`ServerStorage.Art.Shield`, asset 122896119008210) that matches the collision box; it springs up on
lock, breathes while locked, and its ribs cycle colours at the Rainbow level. Both fall back to the
old look if their kit is missing.

**v0.9 (12 Nov 2026, synced to Studio and playtested):**
- 23 more rendered icons (`art/ui/icon_*.png`). `UIKit` maps the emoji in `GameConfig` to them, so
  shop, Robux shop, task and admin cards show 3D icons without the config knowing asset ids.
- A candy conveyor for the Pep belt (`art/BeltKit.glb` → `ServerStorage.Art.Belt`, asset
  126658296151401): scrolling chevron tread, licorice rope rails, scalloped aprons, end drums,
  spinning cogs and two arches. `WorldService` keeps the old belt as the fallback.
- `WeatherController.luau`: real skies for weather and events. Clouds, haze and colour grade
  change; rain, snow, sprinkles, embers and coins fall; thunderstorms get lightning bolts, meteor
  showers get meteors, Rainbow Rain gets giant rainbows. Golden Rush, Coin Party, Pep Rain, Lucky
  Belt and Bandit raids each have a look (`AdminService` fires `EventWeather` for the admin ones).
  Falling things are scrolling Beam "curtains" around the camera (`art/fx/tile_*.png`), not
  particles: Roblox throttled the particle version to near-invisible in Studio. Beams need
  `Segments > 1` for their faded ends to work, and pale colours vanish on the pastel world.
  A Beam's texture scrolls from Attachment0 to Attachment1 (Roblox docs).
- Weather and event sounds: looping beds (storm rain, rain, wind, lava rumble) crossfade via
  `SoundController.ambience`, plus thunder, meteor whooshes, geyser bursts, a coin shower and a
  short sting when each look starts. All from Roblox's licensed library (Pro Sound Effects / APM
  Music), logged in `docs/audio-provenance.csv`. The Sounds setting mutes them too.
- The Bubble Wand is now a star wand (`art/WandKit.glb` → `ServerStorage.Art.Wand`, asset
  87357505307534): gold star frame around a faceted pink gem, feathered wings, a ribbon bow, a
  pink shaft wrapped in a gold spiral, and a gem pommel. `WandService` welds it into the Tool and
  adds a `Tip` attachment at the gem; the old rod-and-ring wand is the fallback. Shots are a
  spinning pink-and-gold DNA helix (`art/HelixKit.glb` → `ReplicatedStorage.Art.Helix`, asset
  74769497875734) with a glitter trail. Firing: the wand winds back and flicks, the star flashes,
  a ring and star burst pop at the tip, and the helix bursts into stars on arrival. Effect
  textures are `art/fx/fx_wand{star,glint,ring,trail}.png`; the shop icon was re-rendered.
  Everything comes from `tools/blender/wand_kit.py`, which runs headless:
  `blender -b --factory-startup -P tools/blender/wand_kit.py -- <this folder> <preview folder>`.
- **Put down:** while carrying a Pep, the PUT DOWN button (next to LOCK; Q on a keyboard, Y on a
  gamepad) puts it down. Your own Pep goes on the free pad nearest you inside your Lab, or hops
  home if you're elsewhere. A Pep you were stealing goes back to its owner. Not allowed while
  frozen (tug-of-war, bubbled). Put-downs don't count as banks for tasks (`CarryService.putDown`).
- **The Bead Bandit is now a hooded candy rogue** (`art/BanditKit.glb` →
  `ReplicatedStorage.Art.Bandit`, asset 90705022632899). Built from the user's character sheet
  without the dagger and potion bottle (theme rules): a magenta hood with a yellow roll and gold
  stars, a face mask, pink hair with a braid and bow, a capelet with a gem brooch, a belted corset,
  a layered skirt, a coin pouch, long gloves, lace-up boots, and a long star cape with gem pendants.
  Source: `tools/blender/bandit_kit.py`. The server only walks an invisible `Root`; each client
  dresses and animates her in `BanditController` (sneak, grab, run with the Pep on her head, flail,
  bubbled wriggle, coin-flip idle, dizzy spin when caught). If the kit is missing, the old bead
  Bandit comes back. Studio check: a `PreviewSpeed` attribute (studs/s) on a `BeadBandit` model
  makes her animate walking on the spot, which is handy for screenshots of each pose.
- **Lunette the Trinket Merchant** and her market stall on the east plaza (`GameConfig.Merchant`:
  position, facing, name, lines). The stall (`art/StallKit.glb` → `ServerStorage.Art.Stall`,
  asset 84911095605474) has a striped awning with tassels, a sign, swaying lanterns, a spinning
  orrery, shelves of crystals and books, a treasure chest, coin stacks, a butterfly dome and a
  plush bunny. Lunette (`art/MerchantKit.glb` → `ReplicatedStorage.Art.Merchant`, asset
  74275496574443) is built from the user's sheet without the potions (theme rules); she holds a
  gem instead. `MerchantService` builds the stall and an invisible collider with a Talk prompt;
  `MerchantController` (using the new `KitRig` module) dresses and animates her: idle sway and
  blinking, watching the nearest player, waving when someone walks up, gestures (presenting her
  wares, admiring her gem, giggling, swaying), and a curtsy plus a speech bubble on Talk.
  Source: `tools/blender/merchant_kit.py` with shared helpers in `tools/blender/kitlib.py`.

**v0.10 (13 Nov 2026): Lunette's Thrift Boutique.**
- Lunette's prompt is now "Thrift Shop": she curtsies, says her line and you warp (pink sparkle
  veil) into her boutique, which floats out of sight at `GameConfig.Thrift.origin`. The arched door
  inside warps you back to her stall. Carrying a Pep? She asks you to put it down first.
- Pep accessories: 10 kinds (scarf, bandana, bow tie, lace collar, flower lei, pearls, cape, star
  shades, heart glasses, round specs) in 24 colourways across three tiers (Pre-loved / Rare find /
  Vintage ✦), all coins, all cosmetic, prices always shown (`GameConfig.Thrift.items`).
- Each player gets their own rack: 12 one-of-a-kind finds rolled from what they don't own yet.
  What you buy leaves the rack; fresh finds arrive every 8 minutes (the chalkboard counts down).
- Hangers live on the client (`ThriftController`): moving the cursor across a rack brushes the
  clothes (the hovered one lifts, swings out and twirls, neighbours sway), a tooltip shows the
  name and price, and a click or tap opens a card with a spinning 3D preview on a Pep and a Buy
  button. Bought items twirl up in sparkles and disappear; restocks drop in and bounce.
- Accessories are their own slot, so a Pep wears a hat AND an accessory: Pep menu → Style cycles
  what you own (`SetAcc`, saved as `PepData.acc`; owned list in `PlayerData.accs`).
- Art: `art/ThriftAccKit.glb` → `ReplicatedStorage.Art.Thrift` (asset 72473928429535; worn pieces
  `<Kind>_*`, hanger displays `D<Kind>_*`, `Hanger_*`), `art/ThriftShopKit.glb` →
  `ServerStorage.Art.ThriftShop` (asset 119813793960201: racks, counter with register, shelves,
  standing mirror, fitting room, Pep mannequins, bargain bin, lamps, plants, door, sign, easel,
  rug, windows, pouf), Style icon `art/ui/icon_style.png` (asset 121017235245008). Source:
  `tools/blender/thrift_kit.py`.
- Studio hook (server): `DebugThrift = "enter"` / `"leave"` / `"restock"`.

## Rendered icons for the last emoji
17 UI icons that were still plain emoji are now Blender renders (`art/ui/icon_*.png`, mapped in
`UIKit`'s emoji table): task and gift cards (egg = free Pep gift, glove = Grab, mask = Steal,
rope = tug-of-war, whose task icon is now 🔗 instead of 💪), coats (frost, lava, galaxy) in the Pep
Index header and found cells, and fold shapes (cloud, crab, jellyfish, robot, dragon, crown, snail,
butterfly, octopus, ufo) as a badge on discovered Fold Book cards. Source: `tools/blender/icon_kit.py`
(`blender -b --factory-startup -P tools/blender/icon_kit.py -- <this folder> <preview folder> [names]`),
models saved in `art/IconKit.blend`.

## Candy prompts, hotbar and the last default UI
Roblox's grey default UI is gone; everything uses six more `icon_kit.py` renders (stall, caravan,
tag, unlock, keycap, pepfish; `UIKit.ART`).
- **Interaction prompts** (`PromptController`): every ProximityPrompt is set to `Style = Custom` on the
  client. A jelly pill pops in over the part: a candy keycap shows the key (E/F, the gamepad button,
  or 👆 on touch), with the action and object beside it. Holding fills the keycap pink. Tapping or
  clicking the pill itself also holds it.
- **Hotbar** (`HotbarController`): replaces the CoreGui backpack. Jelly slots along the bottom
  centre show a rendered icon, a number key and a name (Wand, Rod). The tool in your hand glows
  pink. Press 1–9 or click/tap a slot to take a tool out or put it away.
- **Icon buttons**: these emoji buttons now use icons instead: Home, Rods, Go fishing, My stall,
  Ride, Sell, and the Pep menu's lock (padlock open/shut).
- **Reel game**: the water track and catch zone are jelly pills. The hooked Pep is a bead-fish token
  tinted by rarity (gold if golden). Progress uses the jelly progress bar.
- **Stall price tags**: candy pill with a rarity-coloured rim, a coin icon and the price, with the
  rarity under it.
- Studio's `screen_capture` doesn't draw `AlwaysOnTop` billboards, so prompts and price tags look
  missing in captures. Set `AlwaysOnTop = false` on one to check how it looks.

## v0.7 additions
Hat Wardrobe (8 coin hats, 3 new models), redeemable codes (Settings → 🎟️; starter codes
PEPLAUNCH / BUBBLES / FOLDME in `GameConfig.Codes`), Roblox group bonus (set `GameConfig.Group.id`).

Note on the Studio test hooks: set the Workspace attributes on the **server** (Studio command bar
while viewing the Server, or the Properties panel in Server view). Setting them from the client
does nothing, by design.

## v0.6 additions
Bead Bandit PvE raids, Pep feeding (Lv1–5), 7-day visit gifts that never reset, all-time global
leaderboard. Studio hook: `DebugBandit = true` sends a Bandit now (also in the ⚡ admin panel).

## v0.5 additions
2nd story (free at 75K lifetime coins, +12 pads), Lab Alarm + Bubble Turrets (coins), admin
events panel (⚡, owner/admins only — add more admins in `GameConfig.Admins.userIds`), a decor
pass (DecorService) and an animation pass (AnimController). See GAME_DESIGN systems 24–27.

## v0.4 additions
Buddy Pep, earned titles, Candy Tower obby, and a 💎 Robux Shop (6 passes + 3 coin packs, all
"Soon" until ids are filled in — setup steps in `docs/COMPLIANCE.md`).

**Studio-only test hooks** (ignored in live servers): set a Workspace attribute while playtesting.
`DebugGrantPass = "DoubleCoins"` (any pass key) grants a pass for that session.
`DebugWeather = "rainbow"` (candy/frost/lava/electric/rainbow/galaxy) starts weather now;
`DebugCoatPads = "galaxy"` coats every Pep on a pad right away; `DebugGiveCoins = 5000` gives every
player that many coins.

## Exploit checklist (what the server enforces)
- **Spam remotes:** every client→server remote has a token-bucket rate limit and type/length checks.
- **Teleport-grab:** grabs require a live character within 10 (+2.5 latency) studs. Steals also require
  standing inside the victim's Lab. Banking a stolen Pep is refused if you got home faster than the
  fastest legal speed allows.
- **Grab while locked:** refused on the server even if a client gets through the bubble. Non-owners
  inside a locked Lab are pushed out to the bridge 5×/s. The bubble physically blocks via collision
  groups; only the owner's group passes.
- **Rejoin dupes:** session-locked saves. A second server waits for the lock and never writes over a
  lock it doesn't own. Stolen Peps go back to their owner before the thief's data is saved.
- **Currency:** coins only change on the server. Purchases re-check the price server-side.
- **Tasks & gifts:** `ClaimTask` / `ClaimGift` are rate-limited, index-checked, and re-verify
  progress / elapsed server time; double claims and early claims are refused (tested in Studio).
- **Bubble Wand:** `WandFire` only carries an aim point. The server checks ownership, that the wand
  is equipped, an 8 s cooldown, range, aim cone, and that the target is carrying someone else's
  Pep; targets get 6 s immunity afterwards.

## Known gaps / next steps
- Run the real 2-player test and the `kid-playtest-sim` / `playground-recall-sim` passes against the
  live build (the reports in `docs/sims/` were simulated from the code and say so).
- Trap "picture-in-picture replay" from the recall sim is not built yet. The owner gets a toast and
  a floating "Got <name>!" instead.
- After you pick up your own Pep inside your Lab, you have to step outside once before it will
  bank again. That's deliberate, so it doesn't snap straight back while you're heading to the
  Folding Chamber.
- Lint: `selene src` → 0 errors / 0 warnings. Format: `stylua src`. Type-check:
  `rojo sourcemap default.project.json -o sourcemap.json` then
  `luau-lsp analyze --definitions=.luau-types/globalTypes.d.luau --sourcemap=sourcemap.json src`.
  The ~100 remaining strict-mode reports were reviewed. They are inference noise (attribute reads
  typed `unknown`, tuple-style tables), not runtime bugs. Nothing has been run in Studio yet.

## Pep Battle Arena
The Warlock's stand on the west plaza (mirror of Lunette's) warps you to the Pep Battle Arena, a
floating star-court far above the map (`Config.Arena.origin`). Two podiums face each other on the
compass star: use one ("Battle!") and your highest-income Pep fights for you (an on-screen copy:
nobody can lose a Pep). When both podiums are taken the battle starts; alone, you can "Fight the
Warlock" (his galaxy crown-snake taps at 5–7 per second). The fight is a 10-second tap race counted
on the server (`BattleTap`, capped at 14/s): each tap pushes the bar; reach the end for a knockout,
otherwise the leader wins at the bell. Winners earn `Config.Battle.rewardSeconds` of income (half
against the Warlock), losers a fifth of that; `stats.battleWins` counts wins. The "Home" arch at
the entrance takes you back.
- Server: `ArenaService` (arena, stand, both Warlocks, warping), `BattleService` (podiums, race, rewards).
- Client: `WarlockController` (dresses and animates him with KitRig, spins the halos), `BattleController`
  (tap bar, TAP button, Pep fight animations, fight camera, warp veil).
- Art: `art/ArenaKit.glb` → `ServerStorage.Art.Arena` (asset 108735287741148), `art/WarlockStandKit.glb`
  → `ServerStorage.Art.WarlockStand` (asset 128033462462459), `art/WarlockKit.glb` →
  `ReplicatedStorage.Art.Warlock` (asset 133429807863457). Sources: `tools/blender/arena_kit.py`,
  `tools/blender/warlock_kit.py` (headless, previews like the other kits).
- Studio hook (server): `DebugArena = "enter"` / `"leave"`.

## Lab stories and the Lab Lift
Every Lab has a **Lab Lift** (a glowing pad and console in the front-right corner of each story). Its
menu rides you between the stories that Lab has built; in your own Lab it also builds the next one:
the **Roof Deck** (💰40K, pads 25–36, the old free 2nd floor; saves that had it keep it) and then the
**Sky Loft** (💰400K, pads 37–48, a deck on candy pillars up inside the bubble, reached by lift only).
Anyone can ride the lift, thieves included: the loft is not a vault.
- Server: `PlotService.buyFloor / ride / liftNear / applyFloor` (and the `LabLift` remote), geometry in
  `WorldService.buildPlot` (`floorParts`, `lifts`, `liftConsoles`). Config: `GameConfig.Floors`, `Lift`.
- Client: `LabLiftController` (menu + ride shimmer); the 🏪 shop cards point to the lift.

## Professor Posy's Capsule Lab (gacha)
Professor Posy, the Capsule Scientist, has a stand on the east plaza (84, 0, 26). Her Capsule Reactor
sells capsules that hatch a brand-new Pep onto a free pad in your Lab: Bubble (💰2.5K), Star (💰30K),
Nova (💰300K) and the Robux **Prism Capsule**. Every tier shows its exact odds, the special-coat and
golden chances, and a pity counter (a guaranteed rarity after N misses). A full Lab is refused before
anything is spent. Theme-safe: she holds a crystal and a notebook, with no flasks or vials.
- Opening: the camera swings to the machine, Posy zaps it, the crank spins and the capsules churn; a
  capsule pops out of the chute, bounces into the tray, floats up and shakes while its glow teases the
  rarity colour, then cracks open (flash, shockwave ring, hex burst, flare, confetti) and the Pep spins
  in on god rays with a rarity banner. Tap / Space skips.
- Paid random item rules: the Prism Capsule is hidden in the shop and refused by the server wherever
  `PolicyService` restricts paid random items (or the policy is unknown). A bought capsule is banked in the
  save first (`gacha.bank`), so a full Lab never loses it ("Open saved" in the shop).
- **To sell it:** create a Developer Product (suggested 99 Robux) and put its id in
  `GameConfig.Monetization.Capsules.PrismCapsule.id`. Until then the button says "Soon".
- Server: `GachaService` (stand, Posy's collider + prompt, rolls, pity, banking, `Gacha` remote,
  Studio hook `workspace:SetAttribute("DebugGacha", "<tier>" | "bank")`); receipts in `MonetizationService`.
- Client: `GachaController` (Posy's KitRig animation, the stand's moving parts, shop panel, reveal).
- Art (`tools/blender/scientist_kit.py`): `art/ScientistKit.glb` → `ReplicatedStorage.Art.Scientist`
  (asset 99417175967431), `art/CapsuleLabKit.glb` → `ServerStorage.Art.CapsuleLab` (asset 76485319866452),
  `art/CapsuleKit.glb` → `ReplicatedStorage.Art.Capsule` (asset 107920683197928), capsule icons
  `art/ui/capsule_*.png` and opening textures `art/fx/fx_gacha*.png` (ids in `GameConfig.Gacha`).

## Simulator bonuses (Lucky Wheel, gumball machines, boosts)
Added after researching the top Roblox simulators (Pet Simulator 99, Bee Swarm Simulator, Grow a
Garden, Mining Simulator). The game already had their core loop pieces (daily login gifts, playtime
gifts, daily tasks, a collection Index, rebirth via Evolve, capsules with a hatch reveal, a pet that
follows you, codes, leaderboards); these fill the gaps. All free, never sold.
- **Lucky Wheel** (west plaza, (-84, 0, 28)): one free spin a day plus bonus spins (the new 60-minute
  playtime gift). The server picks the prize from the weights in `GameConfig.Bonus.wheel.prizes` (the
  wheel's menu shows each prize's odds) and every client sees the same spin: eased-out turn, the
  pointer flapping on each peg with a tick, 24 chase-light bulbs, confetti on the win. Capsule prizes
  become free capsules at Professor Posy's stand ("FREE ×n" on her capsule cards).
- **Gumball machines** (the two by the spawn): a free gumball every 2 hours each, like Bee Swarm's and
  Mining Simulator's timed dispensers. The crank spins, the beads churn and a gumball hops out to you
  and pops (coins, 30% chance of a 5-minute Sugar Rush). A sign over each shows "FREE GUMBALL!" or the
  refill timer.
- **Boosts**: Sugar Rush (x2 coins) and Coin Magnet (coins collect themselves), shown as timer chips
  under the coin bar. Saved, and they only count down while you're in the game.
- Server: `BonusService` (wheel stand + spin, dispensers, boosts, Studio hook
  `workspace:SetAttribute("DebugBonus", "spin" | "sugar" | "magnet" | "gumball")`). Client: `BonusController`.
- Art (`tools/blender/wheel_kit.py`): `art/WheelKit.glb` → `ReplicatedStorage.Art.Wheel` (asset
  78524273402386; stand, wheel, pointer, gumball), icons `art/ui/bonus_*.png` (ids in `GameConfig.Bonus`).
- Lighting: the plaza was blowing out to white; `WorldService.setupLighting` now uses Brightness 1.5,
  exposure -0.35, softer ambient and haze.

## Finn the Pinktide Fisherman and the Pinktide Pond
Finn's Bait & Tackle stand sits on the south-west plaza (-86, 0, -32), with his four rods on the rack.
His prompt opens the rod shop and "Go fishing!", which warps you to the Pinktide Pond: a floating island
at (800, 2000, 0) with a cherry tree, two waterfalls, a dock, lily pads and Pep silhouettes swimming
under the water (one leaps out every few seconds). "🏠 Home", or the flower gate, takes you back.
- **Rods** (`GameConfig.Fishing.rods`): Twig (free), Starlight Ribbon (💰25K), Riverbloom (💰250K),
  Crimson Reaver (💰2.5M). Better rods bite sooner, give a wider catch zone and faster reel, roll better
  rarities, and add more special-coat / golden chances. The shop shows each rod's exact odds.
- **Fishing**: tap the water to cast (the arm whips, the bobber arcs out on its line). The server picks
  the bite time and what bit. On a bite: a "!" and a splash, then the reel game. Hold to push the green
  zone, keep the Pep inside it to fill the bar; rarer Peps dart harder. A win makes the Pep burst out of
  the water, arc over your head and spin on god rays, with a rarity banner, confetti (Epic+) and a
  fanfare. It goes to a free pad in your Lab, or is sold for coins if the Lab is full. Others nearby
  see your cast, bite, catch or "it got away". New daily task: "Catch 3 Peps".
- Server: `FishingService` (stand, Finn's collider + prompt, the pond and its invisible colliders,
  warp, the rod Tool, cast / bite / reel checks, the `Fishing` remote). Studio hook:
  `workspace:SetAttribute("DebugPond", "enter" | "leave" | "<rod id>")`.
- Client: `FishingController` (Finn's KitRig animation, the wind-chime, shop, pond life, line and
  bobber, arm motion, the reel game, catch / lost effects, pond HUD).
- Art: `tools/blender/rod_kit.py` → `art/RodKit.glb` → `ReplicatedStorage.Art.Rods` (+ icons
  `art/ui/rod_*.png`); `tools/blender/fisher_kit.py` → `art/FisherKit.glb` → `ReplicatedStorage.Art.Fisher`
  and `art/FisherStandKit.glb` → `ServerStorage.Art.FisherStand`; `tools/blender/pond_kit.py` →
  `art/PondKit.glb` → `ServerStorage.Art.Pond` (+ `art/fx/fx_pond*.png`; ids in `GameConfig.Fishing.fx`).

## Lirien the Traveling Merchant and the Starlight Trading Hub
Lirien's caravan is parked on the east plaza (86, 0, -34). Her prompt opens a little travel dialog; riding
with her plays a caravan cutscene (wheels turning, ponies trotting, Lirien at the reins, tap to skip) down
the causeway, through the grand gate and into the caravan bay of the Starlight Trading Hub, a floating
trading city at (-900, 2000, 0): walls and watchtowers, the domed Grand Trading Hall, a turning crystal
monument over a tiered fountain, a glass arcade, an inn, a trade office, warehouses, gardens, lanterns
and bunting. "🏠 Home" (or Lirien in the bay) rides you back.
- **Selling**: 12 stalls ring the fountain. Walk up to a free one and claim it; your stall menu lists your
  Peps with a price box each (type 500, 25k, 1.5m...). Up to 4 Peps go on sale at once. A Pep on sale
  leaves its pad (a turning statue of it sits on the cushion with a price tag); it stays yours, earns
  nothing while on show and can't be stolen. "Take back" sends it home; "Close my stall" sends them all
  home. If you leave the server, your Peps on sale simply leave with you (saved like any other Pep).
- **Buying**: someone else's stall shows its Peps, rarity, income and price; tap Buy twice to confirm, or
  hold F at the cushion. The Pep hops onto a free pad in your Lab; the seller gets the price minus the
  5% hub fee wherever they are, and both players are saved right away. The server checks distance,
  coins, Lab space and that the price hasn't changed.
- **Trade lock**: the 🔒 button in the Pep menu. A locked Pep can't be put on sale, and the Pep menu's
  "Trade" (sell for coins) refuses it too. A listed Pep has to come off sale before it can be locked.
- Server: `MarketService` (both caravans and Lirien colliders, the hub and its colliders, stalls, the
  `Market` remote, Studio hook `workspace:SetAttribute("DebugHub", "enter" | "leave")`); listed Peps use
  the `PepService` state "Listed". Client: `MarketController`; the lock button lives in `UIController`.
- Art: `tools/blender/lirien_kit.py` → `art/TraderKit.glb` → `ReplicatedStorage.Art.Trader` (asset
  110811799878301) and `art/CaravanKit.glb` → `ReplicatedStorage.Art.Caravan` (133310783896004);
  `tools/blender/hub_kit.py` → `art/HubKit.glb` → `ServerStorage.Art.Hub` (86744206447658) and
  `art/MarketStallKit.glb` → `ServerStorage.Art.MarketStall` (137530007113813). Hub collision boxes are
  exported unrotated as `Col<N>r<degrees>_Box`.

## Assets

Blender sources, GLB exports and rendered icons (rt/) are not included in this repository. Roblox asset IDs in the notes above refer to uploads on the author's account.
