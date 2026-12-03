# Steal a Peptide — Claude Code project instructions

You are building **Steal a Peptide**, a Roblox base-stealing collector game, in Roblox Studio via the
official Roblox Studio MCP server. Read `PLAN.md` first; it is the source of truth for phase order.

## Non-negotiables (read before every phase)
1. **Theme safety.** Peptides are cute *creatures made of amino-acid beads* ("Peps"). NEVER depict
   syringes, vials, pills, injections, "gains", supplements, bodybuilding drugs, or intoxication.
   Roblox Community Standards prohibit drug paraphernalia and misuse of prescription/OTC drugs, and the
   game must stay eligible for Minimal/Mild content maturity (required for younger-player audiences).
2. **Server authority.** All currency, ownership, steals and purchases are decided on the server.
   Clients only send intent through RemoteEvents; validate every remote (rate limit, distance, ownership).
3. **Monetization honesty.** No paid random items unless odds are shown and
   `PolicyService:GetPolicyInfoForPlayerAsync().ArePaidRandomItemsRestricted` is respected.
   No fake timers, no guilt prompts, no "you'll lose this forever" pressure aimed at kids.
4. **No off-platform links in-game.** Discord/social links live ONLY in the experience page Social Links.
   In-game text may say "Join our Community Server — link on the game's page."
5. **Fun before rewards.** Run the `kid-playtest-sim` skill at the end of every gameplay phase.
6. **Feel before features.** The 3 core actions (Grab, Bank, Collect) get `game-feel-polish` treatment
   before any new system is added.

## Skills in this repo (`.claude/skills/`)
| Skill | Use when |
|---|---|
| roblox-game-design | Designing/revising any loop, economy, UI, retention or monetization system |
| kid-playtest-sim | End of each gameplay phase; any "is this fun?" question |
| playground-recall-sim | After a playable build; decides which moments to upgrade |
| game-feel-polish | Any player action that should feel satisfying |
| roblox-audio | Music, SFX, adaptive audio, Roblox upload/licensing |
| roblox-shorts-factory | Recording footage, editing vertical videos, captions, AI voice, posting plan |
| roblox-community-launch | Discord server, game page, launch sequencing |

## Tooling
- Roblox Studio MCP (official): `/plugin` → install **Roblox Studio**, then in Studio
  `… → Manage MCP Servers → Enable Studio as MCP server`. Tools include execute_luau, script read/write,
  start_stop_play, console_output, screen_capture, input simulation, generate_mesh / generate_material /
  generate_procedural_model, insert_from_creator_store, and a playtest subagent.
- Code lives in `src/` and syncs via Rojo. Lint with Selene, format with StyLua.
- Luau style: `--!strict`, typed modules, one service per file under `src/server/Services`.

## Definition of done for any feature
Works in a 2-player local server test, no console errors, remotes validated, feel pass done,
kid-sim pass done, and it's mobile-tappable (min 44px touch targets, thumb zones respected).

<!-- code-review-graph MCP tools -->
## MCP Tools: code-review-graph

**This project has a knowledge graph. Start with the code-review-graph
MCP tools to narrow scope, then read the source.** The graph is cheaper than scanning files and
gives you structural context (callers, dependents, test coverage) that file search cannot.

### When to use graph tools FIRST

- **Exploring code**: `semantic_search_nodes_tool(include_source=True, expand_neighbors=True)`
- **Understanding impact**: `get_impact_radius_tool` instead of manually tracing imports
- **Code review**: `detect_changes_tool` + `get_review_context_tool` instead of reading entire files
- **Finding relationships**: `query_graph_tool` with callers_of/callees_of/imports_of/tests_for
- **Architecture questions**: `get_architecture_overview_tool` + `list_communities_tool`

### Verify in the source

- Answer from `include_source=True, expand_neighbors=True`; read a file only if truncated.
- Do not change code from graph output alone: for any non-trivial change,
  read the implementation and the relevant tests before concluding.
- Verify the exact source when touching behavior, database logic, migrations, retries, fallbacks,
  recovery, or compatibility code.
- When the graph and the source disagree, the source wins. The graph may be stale.
- An empty graph result can mean "not indexed" or "not statically visible", not "does not exist".

### Key Tools

| Tool | Use when |
| ------ | ---------- |
| `detect_changes_tool` | Reviewing code changes — gives risk-scored analysis |
| `get_review_context_tool` | Need source snippets for review — token-efficient |
| `get_impact_radius_tool` | Understanding blast radius of a change |
| `get_affected_flows_tool` | Finding which execution paths are impacted |
| `query_graph_tool` | Tracing callers, callees, imports, tests, dependencies |
| `semantic_search_nodes_tool` | Finding functions/classes by name or keyword |
| `get_architecture_overview_tool` | Understanding high-level codebase structure |
| `refactor_tool` | Planning renames, finding dead code |

### Workflow

1. The graph auto-updates on file changes (via hooks).
2. Use `detect_changes_tool` for code review.
3. Use `get_affected_flows_tool` to understand impact.
4. Use `query_graph_tool` pattern="tests_for" to check coverage.
<!-- /code-review-graph MCP tools -->
