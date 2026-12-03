# Research synthesis (Nov 2026)

## 1. Claude Code ↔ Roblox Studio tooling
| Option | What it is | Recommendation |
|---|---|---|
| **Roblox official plugin** `Roblox/roblox-studio-agent-plugin` | Connects Claude Code to Studio's *built-in* MCP server. Install via `/plugin` → "Roblox Studio". Runs locally (not from claude.ai web). | **Primary.** Official, maintained. |
| Studio built-in MCP tools | execute_luau, script read/write, start_stop_play, console_output, screen_capture, input simulation, generate_mesh, generate_material, generate_procedural_model, insert_from_creator_store, playtest_subagent | Use these for building, modeling, and automated playtests |
| `Roblox/studio-rust-mcp-server` | Older standalone reference server | Fallback only |
| `hope1026/weppy-roblox-mcp` | Third-party MCP + plugin with bidirectional project sync, terrain, lighting | Optional extra |
| `boshyxd/robloxstudio-mcp` | Popular third-party MCP | **Archived** by its author — don't depend on it |

## 2. Skill / knowledge repos worth studying
| Repo | Why study it |
|---|---|
| `SyphoDev-yt/roblox-ai-skills` | Claude Code skills for code (Rojo+Knit), UI from JSON spec, maps that prove playability, 3D models via Blender, VFX/SFX/animation, and a build orchestrator. Best "full pipeline" reference. |
| `brockmartin/roblox-game-skill` | One large skill with 16 reference files (Luau, architecture, monetization, security, performance) + genre templates. Good to mine for references/. |
| `AshExplained` roblox-studio-workflow | 34 skills across ideation → live ops; good checklists for publishing & QA. |
| `christopher-buss/skills` | roblox-ts, ECS (jecs), Jest-style TDD for Roblox. Use if you want tests. |
| `dig1t/skills` | Luau best practices, Rojo Pro workflow. |
| `stackfox-labs/luau-skills` | Pure-Luau language skill (truthiness, types). |
| Roblox Creator Docs (create.roblox.com/docs) | Ground truth for discovery signals, monetization policy, maturity questionnaire. |

Process for Claude Code: clone each, read every SKILL.md + references, extract only what's
*specific and actionable* into `.claude/skills/roblox-game-design/references/`, cite the source repo.
Don't install overlapping skills wholesale — conflicting instructions degrade output.

## 3. Video study protocol (the "top 20 per topic" step)
I could not watch YouTube in this research pass; I identified the channels and talks and wrote the
protocol so Claude Code (or you) can run it. Per topic, pick 20 videos sorted by views from the last
24 months, pull transcripts (YouTube's transcript panel or a transcript tool), and summarize each into:
claim → evidence shown → applies-to-Steal-a-Peptide? (Y/N + how). Keep only techniques that ≥3
independent videos agree on, or that come with real metrics.

Topics in order: Roblox dev → game design → retention → gameplay loops → UI → monetization →
what makes games fun → synthesis. Seed sources:
- Roblox dev: TheDevKing, AlvinBlox, GnomeCode, PeasFactory, official Roblox channel (RDC talks).
- Design/business/retention: BrawlDev (Roblox design, monetization, analytics), Roblox "Level Up"
  roundtables (e.g. KreekCraft × Wonder Works on designing for YouTube engagement).
- Game feel/fun: Masahiro Sakurai's "Creating Games" channel (hitstop, hit marks, effects),
  GDC "Juice It or Lose It", Game Maker's Toolkit.
- Platform competitors: breakdowns of Steal a Brainrot (genre leader, 25M CCU peak).

## 4. Key findings
**Discovery algorithm (June 2026 update).** Roblox's Recommended-For-You now uses a 28-day
retention window. "Most important" signals: play-through rate, first-play bounce rate, play days per
user. "Important": intentional co-play days (playing with friends via join/invite/private server),
qualified play sessions, spend days, Robux spent. Implication: design for **returning with friends**.

**Benchmarks (GameAnalytics 2026).** Median D1 10.3%, D7 1.6%, D30 0.5%; even p99 D1 is ~22%.
Longer sessions correlate with better retention. The August 2026 discovery update rewards games
that are strong in *both* retention and monetization.

**Genre (Steal a Brainrot).** Loop = buy from conveyor → income → steal/defend → rebirth; works
because it's capture-the-flag with real people, low punishment, readable goofy characters, fast
load on low-end phones. Weaknesses critics name: shallow long-term depth and pay-to-win items.
Our differentiators: Folding (depth + shareable recipes), Tug-of-war (comeback agency), no P2W.

**Monetization policy.** Paid random items (eggs, spins, luck boosts, pity systems) must disclose
all outcomes and odds, and must be blocked where `ArePaidRandomItemsRestricted` is true. Roblox is
under advocacy-group scrutiny on youth spending (May 2026) — conservative design is also good PR.

**Content maturity.** Only Minimal/Mild games are eligible for Roblox's youngest account tiers.
Community Standards prohibit illegal/regulated drugs, misuse of prescription/OTC drugs, and drug
paraphernalia → the Pep-creature framing is mandatory, not cosmetic.

**Off-platform links.** Social links (incl. Discord) only on the experience page / community, only
visible to 13+ age-checked users. In-game you may say "Join our Community Server — link on the
game's page"; you may not show the link or handle.

**Game feel (Nintendo).** Sakurai treats hitstop as a tunable craft (he's published 8 techniques)
and audits visuals and SFX per move. Kondo/Miyamoto: "sound effects you can feel"; ascending pitch
for upward motion; SFX designed to fit with the music, not fight it; coin sound is nearly all attack
(instantly readable). General: sync sound, VFX and shake on the same frame; add juice after the
mechanic works; then reduce.

**Audio licensing.** Suno Pro/Premier grant commercial use (video games explicitly listed); free
tier is non-commercial. ElevenLabs SFX: commercial on paid plans. Roblox audio upload requires an
ID-verified uploader who accepted the Audio Upload License Agreement. Keep a provenance log.

**Short-form video.** TikTok permits multiple accounts for distinct authentic channels but bans
using accounts to manipulate engagement; realistic AI content must be labeled, and TikTok is
testing account-level detection of AI-spam accounts. "Day X of building my Roblox game" devlogs and
gameplay clips outperform polished trailers. Warning from the field: a TikTok spike with weak D1
retention can hurt discovery for weeks — ship the loop before the marketing push.
