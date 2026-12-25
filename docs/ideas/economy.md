# Economy

Status: in spec (credits, cargo, goods, prices, market tick, repair: `docs/spec/system-economy/system-economy.md`, 2026-12-11). Trade depth is in spec (draft): `docs/spec/system-economy/system-trade.md`. Raw: the economy job that moves goods between stations, AI trade.

## Decided (user, 2026-12-11)

- **Currency:** one currency, credits, for now. Build it so it can scale later (more wallet kinds, for example per organisation or per faction).
- **Cargo:** ships have a cargo hold. Each good has volume and mass. Volume is the limit of the hold. Mass slows the ship.
- **Goods:** 8 goods at the start, one specific item each (user, 2026-12-11): iron ore, water ice, steel ingots, circuit boards, medical kits, missile warheads, ration packs, scrap metal. The user will get images for them.
- **Prices:** a base price per good, changed by the station role. Buy and sell have a spread.
- **Repair:** yes, now. **Fuel:** no. Maybe warp fuel later, maybe not.
- **Starting credits:** 2,000 for now. This depends on what things cost; check it when prices exist.
- **Multiplayer:** the economy must stay current in a multiplayer world. The user's thought: a server job every 10 minutes updates the economy.

## Raw (not decided)

- **Economy tick:** the 10 minute job. What it changes (stock, prices, production, consumption) is open.
- **AI large scale moves:** AI traders and fleets that move goods across many systems. Talk about it later. It matters for how the economy shifts.
- **Research:** interesting economies in games and in multiplayer games. Study how they stay stable with many players (sinks and sources, shared markets, price drift, exploits).

## Agent suggestions (not decided)

- Goods list, one line each. Raw: ore, volatiles. Processed: metals. Made: components, medicine, ordnance. Consumer: rations. Other: salvage (the station spec already has `salvage_yield`). Dense valuable goods (components, medicine) and bulky cheap goods (ore, volatiles) make volume and mass matter.
- Role links: mining makes ore and volatiles; manufacturing turns metals into components; outposts need rations and medicine; garrisons need ordnance; trade hubs buy and sell all goods with a small spread.
- A ship's mass is `base_stats.mass`. Cargo mass adds to it, so the physics-only rule is not affected (no motion write).
- Keep stock static between ticks at first. The tick can move stock and prices later.

## Research (agent, 2026-12-11)

Sources are mostly forum posts and secondary articles; no official design documents were found. Treat as hints.

- **Sources and sinks:** currency enters from faucets (quest rewards, sales to NPCs) and leaves through sinks (repair, fees, taxes). Percentage sinks (spread, tax) keep working as players get rich; fixed sinks stop mattering. Trading between players only moves currency. (Engadget "EVE Evolved: ISK sinks and faucets"; Medium "Designing Game Economies")
- **Arbitrage:** if a station sells at a fixed price and another buys at a fixed higher price, a trade loop creates credits without limit. X4 prices move with stock, and the price rises after each purchase; players complain when prices ignore stock. (Egosoft forum threads)
- **Tick:** Elite Dangerous runs a daily tick in two steps (production and delivery, then consumption and export). Its main trouble was timing consistency, not the idea. (Frontier forums)
- **Hold limit:** a hard cargo cap that refuses a purchase over capacity is common and simple.

Effects on the decisions above (agent suggestions, not decided):
- Static stock between ticks (earlier suggestion) leaves an infinite trade loop. Price should follow stock from the first version: each buy lowers stock and raises the price, each sale does the reverse, and the tick moves stock back toward a role target.
- Spread and fees are a percentage. Repair cost scales with damage and ship value. Quest rewards are the main faucet and need a cap.
- Station stock and prices cannot live in the location instance (an instance sleeps and is freed). They need server state keyed by station key.

## Make trade exciting (user asked 2026-12-24; the suggestion is Claude's, the user wants it saved and built)

- Each route is a choice between profit and risk (Claude).
- A station has a shortage for a limited time and pays more (Claude).
- Pirates hunt ships that carry valuable cargo (Claude).
- Stations need clearer price differences first (Claude, from a test: the trade hub showed almost no supply or demand).

