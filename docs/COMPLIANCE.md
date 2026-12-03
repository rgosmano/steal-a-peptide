# Compliance draft (Phase 8) — for the owner to review and submit

Nothing here has been submitted. The Maturity & Compliance Questionnaire must be filled in by the
experience owner on the Creator Dashboard.

## Theme-safety check (CLAUDE.md rule 1)
Searched every asset the code builds: Peps are glossy beads with eyes, cheeks and a mouth. Hats are
party hat, bow, top hat, flower and crown. The world is candy-lab (bubble tanks, bead pool, Ribosome
with googly eyes). **No** vials, syringes, pills, injections, medical crosses, "gains", supplements or
intoxication anywhere in code, UI copy or SFX names. Keep this true when Phase 4 meshes replace the parts.

## Questionnaire — suggested answers (verify against the live form)
| Topic | Suggested answer | Why |
|---|---|---|
| Violence | None / unrealistic, non-violent | Stealing is tag-style capture; tug-of-war is a tapping minigame; traps bounce/slide, no damage or blood |
| Blood / gore | None | — |
| Crude humor | Mild at most | The Ribosome "burps" |
| Fear | None | — |
| Romance | None | — |
| Alcohol / drugs / tobacco | **None** | Peps are creatures; no drug references or paraphernalia |
| Gambling / simulated gambling | **None** | No paid random items, no spins, no loot boxes; belt spawns are free to watch and Peps are bought at a shown price |
| Paid random items | **None** | `HasPaidRandomItems = false`; `PolicyService` gating is implemented anyway |
| Free-form user-created text | Yes, filtered | Pep names go through `TextService:FilterStringAsync` + `GetNonChatStringForBroadcastAsync` |
| Social hangout / voice | Standard Roblox chat only | — |
| External links | None in-game | Only the line "Join our Community Server — link on the game's page.", shown only when PolicyService allows Discord references |

Expected maturity label: **Minimal**, at most **Mild** if "burp" counts as crude humour.

## Monetization review (owner to approve prices)
All of these appear in the in-game 💎 Robux Shop (left menu). Each shows "Soon" until its id is
filled in `GameConfig.Monetization`; once it has an id, the shop shows the live Roblox price.

| Config key | Item | Type | Suggested price | What it does |
|---|---|---|---|---|
| `GamePasses.DoubleCoins` | 2× Coins | Game pass | 199 R$ | Doubles Pep income. Genre's #1 seller (Steal a Brainrot sells 2x Money). Progression speed, not fight power |
| `GamePasses.ExtraPads` | +8 Lab Pads | Game pass | 99 R$ | Convenience; doesn't decide fights |
| `GamePasses.AutoCollect` | Auto-Collect | Game pass | 149 R$ | Convenience |
| `GamePasses.VIP` | VIP | Game pass | 199 R$ | Gold tag + ⭐ on the Top Labs board. Cosmetic only |
| `GamePasses.RainbowTrail` | Rainbow Trail | Game pass | 99 R$ | Cosmetic trail (impulse-price item) |
| `GamePasses.GoldBubble` | Golden Bubble | Game pass | 149 R$ | Gold lock bubble. Cosmetic only, same lock time |
| `Products.CoinsSmall` | Coin Pouch | Developer product | 49 R$ | 15 min of your income (min 1,000). Amount shown before buying |
| `Products.CoinsMedium` | Coin Bag | Developer product | 129 R$ | 45 min of income (min 5,000) |
| `Products.CoinsLarge` | Coin Chest | Developer product | 349 R$ | 3 h of income (min 25,000) |
| — | Private servers | Experience setting | 25 R$/month | Feeds intentional co-play days |

Researched but NOT sold, on purpose (CLAUDE.md rules 2–3, GAME_DESIGN monetization):
- Admin commands (genre sells these at ~4,999 R$): lets payers grief other kids.
- Weapon-style gear, e.g. laser guns and ban hammers (~999–1,499 R$): decides fights.
- Lucky blocks, luck boosts, eggs, paid weather or Golden-rush triggers: paid random outcomes.
- Speed coils / steal protection / longer locks: decide chases and steals.
- Countdown or "limited time" offers.

### How to turn them on
1. Creator Dashboard → your experience → Monetization → **Passes**: create the 6 passes.
   **Developer Products**: create the 3 coin packs.
2. Copy each id into the matching `id = 0` in `src/shared/Config/GameConfig.luau` (`Monetization`).
3. Rebuild/sync. The Studio test switch `DebugGrantPass = "DoubleCoins"` (Workspace attribute)
   grants a pass for that session only, for testing without buying.
Receipts are idempotent: each `PurchaseId` is recorded in the player's save, so a coin pack is
never granted twice.

Not sold on purpose: speed boosts, steal protection, luck boosts, eggs/spins, countdown offers.

v0.2 systems are all free: mutation coats, weather, playtime gifts (some give a random free Pep —
free random rewards are not "paid random items"), daily tasks (coins), friend boost. Gift timers
are real elapsed play time; task copy has no streak or loss pressure.

v0.3: the Bubble Wand is coin-only (never Robux) and a bubble/freeze toy, not a weapon — no
damage, only works on players actively stealing. Pep Index bonuses are earned, not sold.
Violence answer stays "None / unrealistic, non-violent".
Copy rules followed: no fake timers, no "last chance", no confirm-shaming (Evolve's "Not yet" button).

To enable: create the passes on the Creator Dashboard, paste their ids into
`GameConfig.Monetization.GamePasses`, rebuild.

## Policy checklist
- [x] No drug / paraphernalia content
- [x] No paid random items (and gating exists if ever added)
- [x] No simulated gambling
- [x] Player text filtered
- [x] No social handles or links in-experience
- [ ] Asset provenance: placeholder sounds are built-in Roblox client sounds. Log real audio in `docs/audio-provenance.csv` when added
- [x] All remotes validated server-side (rate, distance, ownership, type)
