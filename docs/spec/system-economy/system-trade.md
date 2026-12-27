# Trade depth: price differences, shortages, contracts, risk, black market

**Status: T1 to T5 built 2026-12-24 (user: "build them all"); first values, not tuned by play. Extends `system-economy.md`.**
Idea: `docs/ideas/economy.md`.

## 1. Decisions (user, 2026-12-24)

| # | Decision |
|---|---|
| 1 | The first build has timed shortages, pirate risk, a black market and delivery contracts. |
| 2 | A player sees the last known prices of visited stations. Higher faction standing may give news and tips. Later progress may reveal stock at more places. |
| 3 | Good routes are both inside a system (small, safe) and between systems (big, risky). |
| 4 | AI traders that move real goods come later. Background trade stays. |

Sections 2 to 7 are Claude's design; the user asked for all of it to be built. §10 says how the build differs.

## 2. Price differences (T1)

Background trade moves every market toward its reference stock, so prices end near the base price.

- A role economy entry gets `rest: float` (default 1.0). Background trade moves stock toward `target × rest`.
- A producer rests high (mining ore 1.8: cheap). A consumer rests low (outpost rations 0.4: dear).
- A system also gets one seeded factor per good, so two mining systems differ.
- Test: the best one-hold route inside a system earns about 2,000 credits per hour; between systems about 3 times that.

## 3. Price memory (T1)

- The server keeps, per player and station, the rows of the last visit and their time.
- The system map and station list show them with their age.
- Saved state: player record (`system-saving.md` §3, add the row when built).

## 4. Timed shortages (T2)

- At a tick, a market may start a shortage of one good that it uses: seeded by station and tick number.
- While it runs: the sell price is multiplied by `shortage_factor` (2.0) and the demand is `shortage_units`.
- It ends when the units are delivered or after `shortage_ticks` (3 ticks, 30 minutes).
- A player sees it when docked there. News from standing comes later.

## 5. Delivery contracts (T3)

- A station offers up to 3 contracts: good, units, destination, reward, time limit.
- Accept loads the cargo into the flown ship; the player pays a deposit of the cargo value.
- Delivery pays the reward and returns the deposit. Late or lost cargo loses the deposit.
- Contract cargo cannot be sold.
- This is the first `quest` faucet (`system-economy.md` §6.3). The reward scales with distance and risk.

## 6. Pirate risk (T4)

- Each player ship has a cargo value: units × base price.
- In a system with low security, a high value raises the chance and size of a pirate arrival (`docs/ideas/pirate-presence.md`, with its cap).
- Destroyed ships drop part of the cargo as flotsam that can be picked up.
- **Needs first:** a security value per system (today it is not defined) and cargo pickup.

## 7. Black market (T5)

- Goods get `illegal: bool`. Only pirate stations buy and sell them, at a high margin.
- A patrol at a gate or checkpoint can scan a ship. Illegal cargo found: the cargo is taken and a fine is paid.
- A hold module can hide part of the cargo from a scan.
- **Needs first:** faction patrol behaviour; faction standing for any lasting penalty.

## 8. Phases

| Phase | Content | Needs |
|---|---|---|
| T1 | Price differences and price memory | nothing new |
| T2 | Timed shortages | T1 |
| T3 | Delivery contracts | T1 |
| T4 | Pirate risk | security value, cargo pods |
| T5 | Black market | patrol scan |

Faction standing and news are a separate spec.

## 9. Open

- Contracts: can escorts carry contract cargo?
- Shortages: can all players see and fill the same one (proposal: yes, first delivery counts)?
- Pirates: may they demand cargo instead of attack? Decided 2026-12-26: yes, see `system-cargo_demand.md` (draft).
- Black market: which goods are illegal, and for which factions?

## 10. As built (2026-12-24)

- Code: `gameplay/economy/TradeLife.gd` (resting stock, shortages, contracts), `gameplay/world/TradeEncounters.gd` (pirates, drops, pickup, scan), `EconomyService`, `DockingService`, `MarketTab`. All values are in `EconomyConfig`. Check: `test/TradeLifeCheck.tscn`.
- Price memory is shown in the MARKET tab, **PRICES** view. Not yet on the system map.
- A shortage doubles the sell price and pays it for up to `shortage_units`. All players share it.
- Contracts go to hub and outpost stations of this system and of up to 2 near systems. Only the flown ship accepts. The reward is paid on top of the returned deposit (reason `quest`).
- Security per system is not used: danger = 1 in pirate space, else 1 - population density.
- A scan needs a military patrol within 500 m for 4 s. The smuggler hold counts only on the flown ship.
- Pirate stations trade as `black_market` (market service added by code). New goods: `combat_stims`, `black_arms`. New module: `smuggler_hold`.
- Not built: news from faction standing, revealing stock at far places, real AI traders.
- Known: a removed drop stays visible on a remote client until it leaves the location.
