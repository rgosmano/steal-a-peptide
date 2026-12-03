# Phase 2 kid playtest sim (rewards stripped)

> **Grounding:** Studio MCP was NOT connected. This sim was run against the implemented code (what
> each service and controller actually does), not a live playtest. Re-run with `SimNoRewards = true`
> in a real Studio session before trusting it.

Persona: Mia, 8, tablet, skips text, bored after ~20 s of nothing.

| Moment | Rating | Why (kid terms) | Fix (mechanic, not reward) | Status |
|---|---|---|---|---|
| Spawn next to the belt, a glowing arrow points at a Pep | FUN | "There's a guy waving at me!" | Belt Peps hop, wave and look at the nearest player | Built |
| First grab | FUN | It hops onto her head with a boop-bip-BEEP and wobbles | Feel sheet from the GDD (arc, squash, hitstop on the Pep only) | Built |
| Running home with it | FUN | It bounces with every step, leans when she turns, squeaks when she jumps | Carry physics in `PepVisualController` | Built |
| Finding her Lab | CONFUSED → NEUTRAL | 8 Labs look the same | Arrow + "🏠 Take it home!" while carrying; Lab sign shows her name | Built. Still worth adding a big flag/colour per Lab in Phase 4. |
| Dropping it on a pad | FUN | Big squash, dust ring, pad flashes | Bank feel pass | Built |
| Standing in the Lab | BORED → NEUTRAL | Without counters nothing happens | Idle Peps bounce, nap, dance to the beat, wave; tap one and it hops + squeaks | Built |
| Gold plate | NEUTRAL | Coins are hidden in this sim, so it's just a plate | Plate is Neon and close to the door; real fun comes from Pep of the Day dances | Built |
| Pressing Lock | CONFUSED → FUN | Abstract without a timer | Bubble visibly inflates (elastic); intruders bounce off with a boing | Built |
| Getting robbed | ANGRY → FUN | "He took Bubbles!" | Stolen Pep cries "HELP MIA!!" over the thief; catch them → Tug-of-war | Built |
| Picking up her own Pep in the Lab | CONFUSED | It won't go back down until she walks out | Deliberate (stops it snapping back on the way to the Chamber). Consider a "put back" tap. | Open |

**Top 3 fixes (frequency × badness), all implemented in this build:**
1. Pep personality on pads + poke reactions (the Lab was the most-visited dead zone).
2. Carry physics (bounce, cling, squeak). Every run home now has comedy.
3. Visible Lock bubble + bounce-off, so the lock is something you can see and feel.

**Verdict:** the core verb (grab → run → bank) reads as FUN without rewards. Re-run live.
