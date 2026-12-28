# Cargo Demand
*Tier 2 — System Spec. Status: APPROVED 2026-12-27 (user: "All signatures"). Built 2026-12-27
(`test/BehaviorCheck.tscn`). §5 gives the rules as built.*

Related: `system-ai/system-ship_interactions.md` (the general channel; cargo demand is its first use), `system-trade.md` (§6 flotsam drops and pickup, built), `system-ai/system-ai_commander.md` (doctrines).

## 1. User decision (2026-12-26)
Pirates make a timed demand. The player jettisons the asked cargo in time and they leave, or refuses or waits and
they attack.

## 2. Rules (proposal, approved 2026-12-27)
- Cargo demand is one `Interaction` (data). No faction or cargo id in code. First user: the Corsair Fleet.
- Start: the group detects a player-side ship with cargo of value above a data minimum. The group holds fire and
  closes while the demand runs.
- Message: goods, units, time left, buttons `JETTISON` and `REFUSE`. The most valuable goods are asked first.
- `JETTISON`: the units leave the hold as flotsam (existing drop code). The group collects them and withdraws.
  It does not demand again from that player in that location.
- `REFUSE`, time out, a shot by the player side, or a warp charge: the group attacks.
- Dropping less than asked does not count.
- AI traders answer too: they give in when the group is stronger than the trader side by a data factor.

## 3. Data (as built 2026-12-27)
Cargo demand is the interaction `content/interactions/cargo_demand/interaction.tres` of the general channel
(`system-ai/system-ship_interactions.md`). This spec names only its data and outcomes:
- `title` "%s DEMANDS CARGO", `timeout_sec` 20.
- Terms `TermsCargoShare`, `share` 0.5: goods worth half the hold value, highest unit price first, whole units.
  No cargo: `no_terms`, no message.
- Choices: `pay` "JETTISON" (result `paid`, outcome `OutcomeJettison`, `fail_result` `refused`: dropping less
  than asked does not count); `refuse` "REFUSE" (result `refused`).
- `remember_result` `paid`: no second demand from that player in that location.
- AI rule `AIRuleStrength`, `ratio` 2, `side_radius_m` 2000: an AI trader pays when the group is twice as strong
  as the trader side.
- Jettison (`request_jettison` [I], TradeEncounters): the units leave the hold as `cargo_drop` flotsam
  `jettison_offset_m` behind the ship (`EconomyConfig`). An AI trade ship with no hold drops its cargo drop.
- Commander side (`system-ai_commander.md` §12): order `interact` (`cargo_demand`), condition `interaction`
  (results), condition `target cargo` (`min_value` 500 CR). Doctrine `collects_loot`: the group's ships pick up
  loot flotsam.

**(proposal)** items (wait for user approval):
- The dropping ship does not pick its own jettisoned flotsam up again (`look.dropped_by`).
- AI cargo value: its hold, else `demand_ai_cargo_value` (`EconomyConfig`) when it is a trade ship with a cargo
  drop.
- Loot pickup by AI: ships of a group whose doctrine has `collects_loot` take flotsam loot within `pickup_range`
  into their hold, with the player pickup code.

Nothing is saved.

## 4. Check
`BehaviorCheck -- --only demand` (headless): demand only with cargo; jettison drops the units, the dropper does
not take them back; refuse, time out, shot and warp end it; another player and a bad shape cannot answer; AI
traders both ways. `-- --only corsair`: the whole Corsair shakedown.
