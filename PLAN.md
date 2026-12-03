# Steal a Peptide — Build Plan for Claude Code

Read `CLAUDE.md` (rules), `docs/GAME_DESIGN.md` (what), `docs/RESEARCH.md` (why), and
`docs/MARKETING.md` (launch). Work phase by phase; each phase ends with its exit check.
Ask the user before: publishing the game, uploading assets to Roblox, spending money/credits,
creating accounts, or posting anything publicly.

## Phase 0 — Environment (½ day)
1. Install: Roblox Studio (latest), Rojo, Wally, Selene, StyLua, Lune, Python 3.11+, ffmpeg, OBS Studio.
2. Install the official Roblox Studio plugin in Claude Code (`/plugin` → Roblox Studio); in Studio
   enable "Studio as MCP server". Verify with `/mcp` and a `start_stop_play` round trip.
3. `rojo init`; folders: `src/server/Services`, `src/client/Controllers`, `src/shared/{Config,Types,Util}`.
4. Enable Experience Settings → Security → Studio API access for DataStores (testing only).
**Exit:** an empty place syncs from Rojo, a "hello" server script prints via console_output.

## Phase 1 — Research ingestion (1 day)
1. Clone repos in `docs/RESEARCH.md §2`; extract actionable rules into
   `.claude/skills/roblox-game-design/references/` with source citations.
2. Run the video study protocol (§3) for each topic; write `docs/video-notes/<topic>.md`
   and a final `docs/video-notes/SYNTHESIS.md` with the techniques that survived.
3. Update the roblox-game-design skill with anything new. Flag disagreements with GAME_DESIGN.md
   to the user instead of silently changing the design.
**Exit:** synthesis doc exists and every kept technique names ≥3 sources or a metric.

## Phase 2 — Greybox core loop (2–3 days)
Build, in order, with placeholder parts:
1. `ConfigService` — rarity table, spawn rates, income, prices (one ModuleScript, typed).
2. `RibosomeService` — belt spawns Peps (Model + attributes: id, rarity, chainLength, ownerId).
3. `PlotService` — assigns each player a Lab + 8 pads on join; releases on leave.
4. `CarryService` — grab/drop with server-side validation (distance ≤ 10 studs, rate limit, ownership).
5. `EconomyService` — income tick (1 s), collect plate, purchase from belt.
6. `StealService` — enter unlocked Lab, grab, carry slow, deposit transfers ownership.
7. `MembraneService` — lock/unlock with cooldown; blocks entry physically, not just logically.
8. `DataService` — ProfileStore-style session locking; save coins, Peps, Foldex, evolve count.
**Exit:** 2-player local test: buy → bank → earn → steal → bank works; exploit checklist passes
(spam remotes, teleport-grab, grab while locked, rejoin dupes).
**Then run `kid-playtest-sim`** and log results in `docs/sims/phase2-kid.md`.

## Phase 3 — Feel pass on the 3 core actions (2 days)
Apply `game-feel-polish` to Grab, Bank, Collect exactly as specified in GAME_DESIGN.md.
Build `src/client/Controllers/FeelController.luau` (tween springs, squash/stretch, hitstop-on-model,
FOV pulse, particle bursts, pitch-randomized SFX). Record before/after clips (needed for video #13).
**Exit:** side-by-side clip reviewed; every effect is on the same frame as its sound.

## Phase 4 — Art & modeling (3–4 days)
1. Pep kit: one bead MeshPart (generate_mesh or Blender), faces as Decals/SurfaceGui, 20 bead colors.
   Peps are assembled procedurally from chainLength + color sequence → hundreds of variants for free.
2. Fold shapes: 8 hero folds (dragon, jellyfish, robot, crown-snake, star, crab, cloud, rocket) —
   generate_procedural_model / generate_mesh first, Blender clean-up if needed. Keep tris < 2k each.
3. World: plaza, Ribosome machine (hero asset), 8 Lab plots, bridges, traps. Low-poly candy-lab style.
4. Animations: Pep idle set (bounce, nap, dance, wave, cry), carry wiggle, fold sequence.
5. Run `theme-safety check`: no vials/syringes/pills/medical crosses anywhere (see CLAUDE.md rule 1).
**Exit:** loads in < 10 s on a low-end phone profile (Studio device emulator), ≤ 60 FPS dips logged.

## Phase 5 — Depth systems (3–4 days)
Folding Chamber + recipes, Tug-of-war, traps, Golden Ribosome events, Evolve with rocket sequence,
Foldex + Rumor Board, Pep personality AI (look-at, wave, react, idle play).
**Exit:** `kid-playtest-sim` again → `docs/sims/phase5-kid.md`; then **`playground-recall-sim`** →
`docs/sims/phase5-recall.md`; implement every "forgotten" upgrade it lists; re-run until each
forgettable moment passes the talkability rule.

## Phase 6 — UI (2 days)
Mobile-first HUD: coin counter (top center), Lock button (right thumb), Foldex (left), shop (left).
Use the roblox-game-design UI rules: ≤ 3 HUD elements always visible, icons + numbers (8-year-olds
skim, don't read), every button has press/hover/release states with sound.
**Exit:** playable one-handed on a phone; first Grab within 20 s for a brand-new player.

## Phase 7 — Audio (1–2 days)
Run the `roblox-audio` skill for every cue in `docs/MARKETING.md` (music + SFX list). Adaptive chase
layer. Log provenance in `docs/audio-provenance.csv`. Ask the user before uploads (requires their
ID-verified account).
**Exit:** every action from Phase 3 has its sound; music ducks under big stingers.

## Phase 8 — Monetization & compliance (1 day)
Game passes and dev products per GAME_DESIGN.md. Implement PolicyService checks. Draft the
Maturity & Compliance Questionnaire answers for the user to submit. Add text filtering on any
player-entered text (Pep names) via TextService.
**Exit:** user reviews prices and questionnaire; no paid-random mechanics exist (or they comply).

## Phase 9 — Analytics & soft launch (ongoing)
Custom events: first_grab_seconds, steal_attempt, steal_success, tug_result, fold_attempt,
evolve, session_end_reason. Private soft launch to friends → fix → public unlisted test →
watch first-play bounce, D1, play days/user, co-play days. Iterate before marketing.

## Phase 10 — Video factory & community (parallel from Phase 5)
Run `roblox-shorts-factory` to produce the 20 videos in `docs/MARKETING.md` and
`roblox-community-launch` to set up the Discord. Devlog videos (#3, #7, #10, #13, #17) can start
as soon as Phase 2 ships. Do NOT push the official account hard until D1 ≥ 10% in soft launch.
