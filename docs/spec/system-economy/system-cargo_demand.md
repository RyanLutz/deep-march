# Cargo Demand
*Tier 2 — System Spec. Status: DRAFT 2026-12-26, not approved, not built.*

Related: `system-trade.md` (§6 flotsam drops and pickup, built), `system-ai/system-ai_commander.md` (doctrines).

## 1. User decision (2026-12-26)
Pirates make a timed demand. The player jettisons the asked cargo in time and they leave, or refuses or waits and
they attack.

## 2. Rules (proposal)
- A doctrine has `demands_cargo` with `share`, `timeout_sec`. No faction id in code. First user: the Corsair Fleet.
- Start: the group detects a player-side ship with cargo of value above a data minimum. The group holds fire and
  closes while the demand runs.
- Message: goods, units, time left, buttons `JETTISON` and `REFUSE`. The most valuable goods are asked first.
- `JETTISON`: the units leave the hold as flotsam (existing drop code). The group collects them and withdraws.
  It does not demand again from that player in that location.
- `REFUSE`, time out, a shot by the player side, or a warp charge: the group attacks.
- Dropping less than asked does not count.
- AI traders answer too: they give in when the group is stronger than the trader side by a data factor.

## 3. Data and signals
Doctrine fields; `LocationEventBus` signals `cargo_demanded`, `cargo_demand_resolved`; request
`answer_cargo_demand` with an ownership check. Nothing is saved.

## 4. Check
Headless: demand starts only with cargo; jettison drops the units and the group leaves; refuse and time out start
the attack; another player cannot answer.
