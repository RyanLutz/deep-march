# Economy

Status: decided (first pass, user 2026-12-11) for credits, cargo, prices, repair. Raw for the economy tick and AI trade. Not built. Next step: economy spec.

## Decided (user, 2026-12-11)

- **Currency:** one currency, credits, for now. Build it so it can scale later (more wallet kinds, for example per organisation or per faction).
- **Cargo:** ships have a cargo hold. Each good has volume and mass. Volume is the limit of the hold. Mass slows the ship.
- **Goods:** 8 goods at the start, a simple list. The user will get images for them.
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
