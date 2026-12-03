# Steal a Peptide — Game Design Document v0.1

## One-line pitch
Grab adorable peptide creatures off a giant Ribosome belt, guard them in your Lab, steal everyone
else's — and **fold** two Peps together to discover something nobody's seen.

## Why this theme can work (and the trap to avoid)
A peptide really is a short chain of amino acids, and chains really do fold into shapes. That gives
the game a mechanic its genre lacks (**Folding**) and an honest "learn something" hook for parents
and teachers. The trap: anything that reads as gym/injectable peptides (vials, syringes, "gains")
breaks Roblox Community Standards and locks out younger players. Peps are **creatures**, not drugs.

### Visual language
- A Pep = 2–10 glossy beads (each bead = one amino acid, color-coded) with a face on the lead bead.
- Longer chains = rarer. Rare Peps glow, wear accessories, and **fold** into creature shapes
  (dragon, jellyfish, robot, crown-snake).
- World: bright candy-lab. Lab benches, bubble tanks, a "Ribosome" machine with a mouth that spits
  Peps onto the belt. No needles, no pills, no medicine-style labels.

## Core loop at four time scales
| Scale | Loop |
|---|---|
| 30 s | See Pep on belt → grab (or steal) → run → drop on your Lab pad → coins start ticking |
| 5 min | Fill pads → upgrade Membrane (shield) → raid a richer Lab → defend yours |
| Session | Get a Rare+ → attempt a Fold → reveal new creature → show friends |
| Multi-day | Evolve (rebirth) for permanent multiplier + new Lab theme; complete the Foldex |

## Systems
1. **Ribosome Belt** – spawns Peps every few seconds; tiers Common→Uncommon→Rare→Epic→Legendary→
   Mythic. Server-wide **Golden Ribosome** events: 15 s siren warning, everyone rushes the belt.
2. **Lab (base)** – 8 → 24 pads. Each Pep generates coins/sec by rarity. Collect plate at the door.
3. **Membrane** – your shield bubble. Lock closes it for 60 s, then 30 s cooldown. Upgrades extend.
4. **Stealing** – enter an unlocked Lab, grab a Pep (it rides on your head and wiggles), carry it
   home. Carrying = 15% slower. If the owner tags you → **Tug-of-war** (mash/tap) decides who keeps it.
   A stolen Pep is safe once it touches your pad.
5. **Folding** – put two Peps in the Folding Chamber; 3-second fold show; result is a longer chain
   with a new shape. Many recipes are deterministic so kids can share them at school (that's the
   point). Folding is never paid-random.
6. **Traps (toys, not weapons)** – bounce pads, slide-slime floor, confetti cannon knockback, sticky gel.
7. **Evolve (rebirth)** – reset coins & Peps, keep Foldex; Lab gets a new theme + permanent multiplier.
8. **Foldex** – collection book with silhouettes for undiscovered folds and a plaza Rumor Board.
9. **Top tiers (v0.2)** – Cosmic and Secret above Mythic. Their belt spawn is a server-wide
   big-screen call-out ("🚨 A COSMIC PEP IS ON THE BELT!"). Cosmic is also reachable by folding two
   Mythics (knowledge beats luck); folding never makes a Secret.
10. **Mutation coats (v0.2)** – Frosty ×1.5, Lava ×2, Rainbow ×3, Galaxy ×4 income, visible at a
    glance (tint, material, particles; Rainbow shimmers). Sources are all free: small belt chance,
    weather, playtime gifts. The stronger coat survives a fold. Never sold.
11. **Weather (v0.2)** – every 5–8 min, 60 s of Snow Day / Lava Splash / Rainbow Rain / Meteor
    Shower: sky tint + falling particles for everyone, ~45% of belt spawns wear that coat, and Peps
    on pads can catch it. Shared "everyone ran at once" moment; never stacks on a Golden rush.
12. **Daily Lab Tasks (v0.2)** – the same 3 tasks for everyone each day (deterministic from the
    date) so kids compare them at school. Coins only, no streaks, no "you'll lose it" copy.
13. **Playtime gifts (v0.2)** – 1/4/8/15/25/40 min of real play this session open gifts (coins, or
    a free coated Pep). Session-length lever used by most top Roblox games; free, nothing for sale.
14. **Friend boost (v0.2)** – +10% coins per Roblox friend in the server (max +30%). Directly feeds
    the "intentional co-play days" discovery signal.
15. **4 new folds (v0.2)** – Spiral Snail, Flutter Wing, Bead Octo, Saucer Pep (12 Foldex entries),
    plus antenna and halo hats.
16. **Pep Index (v0.3)** – every rarity × coat ever owned (8 × 7 = 56), shown as a grid in the
    Foldex panel. Every 8 entries = +5% coins forever (max +35%). Kept through Evolve. Makes coats
    and weather worth chasing, gives collectors a long goal (the genre's "index" retention hook).
17. **Candy ×1.25 and Electric ×2.5 coats (v0.3)** with Sugar Storm and Thunderstorm weather
    (Thunderstorm flashes soft lightning; off with Reduce motion). 6 coats, 6 weathers.
18. **Bubble Wand (v0.3)** – 2,000 coins, kept forever. Tap to send a bubble; it freezes the nearest
    *thief carrying someone else's Pep* in a 16° aim cone (60 studs) for 2 s, then 6 s immunity,
    8 s cooldown. Can't affect anyone who isn't stealing, so no griefing. Fixes the kid-sim "getting
    robbed = nothing to do": defenders (and their friends) can stop a getaway and start a tug.
20. **Buddy Pep (v0.4)** – Pep menu → ⭐ Buddy: a 60%-size look-alike floats behind you everywhere
    (every client draws it). The real Pep stays on its pad and can still be stolen; the buddy
    vanishes while it's away. Pet-followers are a top Roblox pattern; here it shows off rare Peps.
21. **Titles (v0.4)** – earned title over your head (Pep Rookie → Sneaky → … → Master Thief),
    from stats only, never sold. Toast when a new one is earned mid-session.
22. **Candy Tower (v0.4)** – 18-step spiral obby around a candy-cane pole in the east plaza. The
    bell on top pays 5 min of income (min 500) once per day, plus a server call-out; after that
    it just rings. New daily-task option "Ring the Candy Tower bell".
24. **2nd story (v0.5)** – free once you've earned 75,000 coins lifetime (kept through Evolve).
    Stairs up the left wall, a roof deck with rails and 12 more pads (25–36); banking only uses
    pads on the floor you're standing on. It drops into place with a build animation + call-out.
25. **Lab defenses (v0.5, coins)** – Alarm (5K): siren + "X is in your Lab!". Bubble Turrets
    (25K, 150K): each bubbles one intruder every 6 s (1.5 s freeze, 5 s immunity). Raids get
    harder, never impossible; the Lock bubble remains the only "nobody gets in" button.
26. **Admin events (v0.5)** – ⚡ panel for the owner/admins: Golden Ribosome now, Lucky Belt
    (×10 luck, 2 min), Coin Party (×2 coins for everyone, 5 min), Pep Rain (25 lucky Peps), any
    weather, or a coat storm on every pad. Server-validated, announced on the big screen.
27. **Detail + animation pass (v0.5)** – DecorService (plaza + Lab dressing, theme-colored) and
    AnimController (lever, plate, pad rings, dome, bell, turrets, floor drop, Ribosome breathing,
    character cheer/point/dance emotes from the built-in Animate script).
28. **Bead Bandit (v0.6)** – PvE raid every 2.5–5 min so a 1-player server still gets chases.
    It walks from the plaza into an UNLOCKED Lab, grabs a ground-floor Pep and runs (12 studs/s,
    slower than players). Touch it to catch it: Pep goes home + 2 min of income (min 300) to the
    catcher. Touch it before it grabs = "scared off" for a third. Lock while it's coming = BONK.
    Turrets and the Bubble Wand freeze it. If it escapes, the Pep still hops home (no loss).
29. **Feeding (v0.6)** – Pep menu → 🍬 Feed: Lv1→Lv5, +25% income per level, cost = belt price ×
    0.6 × level. Coin sink + attachment to one favourite Pep. Folding makes a fresh Lv1.
30. **Daily visits (v0.6)** – one gift per day played (coins scaling up, day 7 = free coated Pep).
    The 7-day cycle never resets when you miss days — no streak guilt.
31. **All-time board (v0.6)** – plaza board of lifetime coins earned (OrderedDataStore, live game
    only; Studio without API access shows a placeholder).
32. **Hat Wardrobe (v0.7)** – 8 hats bought once with coins (300–9,000), worn on any of your Peps
    via Pep menu → 🎩 (cycles: none → born hat → owned hats). New hats: Snow Beanie, Propeller Cap,
    Headphones. Crown/halo aren't sold (rare-born flex); a Crown Snake keeps its crown.
33. **Codes (v0.7)** – Settings → 🎟️. One use per player, case-insensitive, optional expiry.
    Starter codes: PEPLAUNCH, BUBBLES, FOLDME (edit `GameConfig.Codes`). Post them on the game
    page / community; the game shows no links.
34. **Group bonus (v0.7)** – +10% coins for members of `GameConfig.Group.id` (0 = off, hidden).
23. **💎 Robux Shop (v0.4)** – see docs/COMPLIANCE.md for the catalog, what was left out and why.
19. **Top Labs board + Steals leaderstat (v0.3)** – plaza board ranks this server's Labs by
    coins/s and shows steal counts. Tells everyone whose Lab is worth raiding; status for the top.

## Monetization (ethical, policy-compliant)
- Cosmetics: Lab themes, Pep hats, trails, emotes.
- Convenience that doesn't decide fights: extra pads, auto-collect, VIP tag.
- **Private servers** (cheap) — directly feeds Roblox's "intentional co-play days" signal.
- Avoid: paid random eggs (if ever added: show odds + honor ArePaidRandomItemsRestricted), paid
  speed boosts that make stealing unbeatable, countdown-timer pressure offers.

## The 3 most common actions (full game-feel polish — see game-feel-polish skill)
1. **Grab** a Pep (belt or someone's Lab) — every ~20–40 s.
2. **Bank** a Pep (drop it on your pad) — the payoff of every run.
3. **Collect** coins (step on collect plate) — constant.

**Grab**
- Anticipation 80 ms: Pep squashes (scale Y 0.8), eyes widen.
- Action: hops to your head on an arc (0.18 s, ease-out-back), stretched to Y 1.2 mid-air.
- Follow-through: lands, squashes 0.85, settles with two spring wobbles.
- Hitstop: ~50 ms freeze of the Pep only (never freeze the player's control).
- Sound: rising 3-note "boop-bip-BEEP" (ascending pitch = upward motion, the Mario jump rule),
  pitch randomized ±1 semitone; rarer Peps = brighter timbre.
- Visual: 6 sparkles, 0.05 s white flash, +2° FOV pulse for 0.1 s.
- Steal variant: cartoon "!" over the victim's Lab + a distinct alarm sting.

**Bank**
- Pep arcs head → pad, lands with a big squash + dust ring.
- Pad lights up; coin-rate text pops in at 140% and eases to 100%.
- Sound: soft "thunk" + a chord in the music's current key (SFX complement the music).
- Stolen Pep: "heist complete" stinger + confetti. Victim hears a gentle "aww", never a harsh fail.

**Collect**
- Coins fly from pads to the HUD along curves, staggered 30 ms apart.
- Each coin "ting" climbs in pitch through the burst (combo ladder).
- Counter rolls up rather than jumping; HUD coin icon squashes on each arrival.
- Big collects (>10× usual): 0.1 s hitstop on the counter + gold screen-edge glow.

---

## Simulation 1 — "Play it as an 8-year-old with every reward removed"
Method: strip coins, XP, badges, counters, rarity labels and the Foldex; narrate 10 minutes of an
8-year-old playing; rate each moment FUN / NEUTRAL / BORED / CONFUSED.

| Moment | Rating | Why | Fix |
|---|---|---|---|
| Watching the Ribosome spit Peps | NEUTRAL | Cool once, nothing to *do* | Peps look at you, wave, hop toward the nearest player; a lever makes the machine burp |
| Grabbing a Pep | FUN (with polish) | Physical, wiggly, cute | Keep; feel pass above |
| Running with a Pep on your head | FUN | Silly and visible | Pep bounces each step, squeaks on jumps, clings when you turn fast |
| Standing in your Lab | BORED | Nothing happens without counters | Idle Peps play, nap, dance to the music; kids can poke/pet them |
| Pressing Lock | CONFUSED | Abstract without the timer | Bubble visibly inflates; intruders bounce off it |
| Getting robbed | BORED→ANGRY | Nothing to do about it | Chase + Tug-of-war; the stolen Pep calls your name |
| Folding | FUN | Transformation is inherently fun | Make the 3 s fold a show: chain whips, curls, pops |
| Traps | FUN | Physical comedy | Bouncier; slime makes you slide, not just slow |
| Evolve screen | CONFUSED | A menu, not play | Lab lifts off like a rocket and lands as a new theme |

**Verdict:** the chase and the creatures carry the game; menus and waiting do not. Priority order:
(1) Pep personality, (2) carry physics, (3) Tug-of-war, (4) physical traps, (5) fold show.

## Simulation 2 — "Two best friends, then school the next day"
Sam (8) and Leo (9) play 40 minutes on a private server. At lunch the next day, what comes up?

**Talked about — keep and amplify**
- "I stole your Mythic and you chased me off the bridge" — chase with a near-miss ending.
- Tug-of-war comebacks — "I was losing and then I mashed SO fast."
- First Fold reveal — "Mine turned into a dragon thing!" → kids trade recipes.
- Golden Ribosome rush — "Everyone ran at once and I got it."

**Forgotten — upgrade until worth retelling**
| Moment | Why forgotten | Upgrade |
|---|---|---|
| Buying from the belt | A transaction, no story | Rare spawns get a plaza big-screen call-out with the grabber's name |
| Collecting coins | Identical every time | Every ~5th collect, a pad Pep does a celebration dance as "Pep of the Day" |
| Upgrading the Membrane | A number goes up | Bubble visibly changes: jelly spikes, googly eyes, a guard Pep that yells "NOPE" |
| Evolving | A menu | Server-visible Lab rocket launch and landing |
| Placing traps | Invisible until triggered | 2 s picture-in-picture replay when your trap catches someone |
| Logging in on day 2 | Nothing new | Peps run to the door "missing you"; one has a small new accessory to show off |

**Talkability rule:** a moment is retellable if it has (a) another person in it, (b) a surprise or
reversal, and (c) a visible, nameable result. Upgrade every forgettable moment until all three hold.

## Retention targets
- First Grab within 20 s of spawning (first-play bounce is a top discovery signal).
- D1 ≥ 12% (platform median ~10%), D7 ≥ 2.5%.
- Co-play: private servers, friend-join prompts, duo-only Fold recipes.

> Both simulations above were run against this design doc. They must be re-run against the real
> build using the kid-playtest-sim and playground-recall-sim skills — design-time sims miss bugs,
> pacing, and anything that only shows up in motion.
