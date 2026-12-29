# Ship Interactions
*Tier 2 — System Spec. Status: APPROVED 2026-12-27 (user: "a ship sends a message with choices, a time limit and
results, all from data. Cargo demand would be the first one, and surrender, tribute and trade offers could
follow."). Built 2026-12-27 (`test/BehaviorCheck.tscn -- --only demand`).*

Related: `system-ai_commander.md` §12 (order `interact`, condition `interaction`), `system-economy/system-cargo_demand.md`
(first use), `system-game_event_bus/SIGNAL_CATALOG.md`.

## 1. Purpose
One general channel for a message from one ship group to one target ship: a text, terms, choices, a time limit
and results. Each kind of interaction is data. The channel has no cargo, faction or interaction id in code.
First use: cargo demand. Later uses (not built): surrender, tribute, trade offer, patrol "submit to scan".

## 2. Data: `Interaction` (`content/interactions/<id>/interaction.tres`)
| Field | Meaning |
|---|---|
| `title` | Message title; `%s` is the sender faction name |
| `timeout_sec` | Time to answer; then the result is `timeout` |
| `terms` | `InteractionTerms` sub-resource: makes the terms for one target (a Dictionary) and the lines the panel shows. Empty terms: result `no_terms`, no message |
| `choices` | `InteractionChoice` list: `id`, `label`, `result`, `outcome` (`InteractionOutcome`, may be empty), `fail_result` (the result when the outcome cannot be done) |
| `ai_rule` | `InteractionAIRule`: picks a choice id for an AI target at once |
| `remember_result` | When set, a player who got this result keeps it for this interaction in this location: a new request resolves at once with it, no message |

Terms, outcome and AI rule are small script resources, one per kind of effect. A new interaction that needs only
existing ones is a new `.tres` and no code.

## 3. Server (`InteractionService`, one per location instance)
- `request_interaction(group_id, sender_ids, target_id, faction, interaction_id)` [I] from a commander (or any
  server system). One open interaction per target; a second request for the same target is ignored.
- AI target (no player record): `ai_rule` picks a choice; the outcome runs; resolved at once.
- Player target: `interaction_offered(ship, group_id, faction, interaction_id, terms, timeout_sec)` [I+M owner].
- `request_answer_interaction(ship_id, choice_id)` [G→I]: `RequestRouter` checks the shape (int, StringName/String)
  and that the sender owns the ship. The choice's outcome runs; it returns false when it cannot be done
  (result `fail_result`).
- Generic ends: `timeout`, `shot` (a ship of the target's side hits a sender ship), `warp` (the target starts a
  warp charge), `lost` (the target leaves or dies; nobody is told).
- `interaction_resolved(ship, group_id, interaction_id, result)` [I+M owner].
- Saved state: none (open interactions end with the instance).

## 4. Client (`ui/pilot/InteractionPanel.gd`)
Top centre of the Pilot HUD: title, the terms lines, the seconds left, one button per choice (UITokens styles,
no focus). A button sends `request_answer_interaction`. `interaction_resolved` closes it with a toast; the toast
text is the choice result text from `UITokens.INTERACTION_RESULT` (generic results) or the choice label.

## 5. Built resources (2026-12-27)
| Kind | Resource | Does |
|---|---|---|
| Terms | `TermsCargoShare` (`share`) | Goods worth `share` × hold value, highest unit price first, whole units; lines "units  GOOD" |
| Outcome | `OutcomeJettison` | Needs every asked unit in the hold; emits `request_jettison(ship_id, goods)` [I] (TradeEncounters drops them as flotsam behind the ship). AI trade ship without a hold: its cargo drop |
| AI rule | `AIRuleStrength` (`ratio`, `side_radius_m`, `yes`, `no`) | `yes` when the senders' hull + shield ≥ `ratio` × the target side's (same faction within `side_radius_m`), else `no` |
| Terms | `TermsBoarding` (2026-12-28) | The boarded ship's surrender: survivors, cargo, prize crew needed, which of take cargo / take crew / capture can be done (system-crew_and_boarding.md §4) |
| Outcome | `OutcomeBoarding` (`action`) | Emits `request_boarding_outcome(ship_id, action)` [I] to BoardingService when the terms allow the action |
| AI rule | `AIRuleBoarding` (`order`, `choice_id`) | The first action in `order` the terms allow, else `choice_id` (leave) |

Signatures (2026-12-28): `InteractionTerms.make(target, senders)` and `InteractionAIRule.pick(bus, senders,
target, terms)`; the senders are built first, so terms and AI rules can read them.

## 6. Systems protocol answers (CLAUDE.md, 2026-12-27)
- More like this later: yes (surrender, tribute, trade offers). So this is a general channel.
- Similar systems checked: the patrol scan (`TradeEncounters`, system-trade.md) has no choice and no answer; it
  stays as it is **(proposal)**; a later "submit to scan / run" interaction can replace its notice with an
  `Interaction` and an outcome `seize`. Station contracts (TradeLife) are board offers at a station, not
  ship-to-ship messages: not folded in. Trade notices (`trade_notice`) stay one-line toasts.

## 7. Check
`BehaviorCheck -- --only demand`: no terms, player offer and terms, wrong owner and bad shape refused, choice with
outcome, fail result, each generic end, remembered result, AI rule both ways.
