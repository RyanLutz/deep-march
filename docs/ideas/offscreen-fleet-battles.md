# Off-screen fleet battles

Status: raw (user, 2026-12-16). A late-game idea. Not for now.

## User's idea
- In galaxy mode, not in tactical mode, the player orders a whole fleet into a system where the player is not present.
- The player comes back later and sees the result: destruction, wrecks, maybe the player's own ship damaged.
- It is not a live AI war. The result is shown when the player returns.

## Links
- `system-sites_derelict.md` already uses a cheap catch-up for the war around the player: wrecks are added to a location by a war rate when the player returns, with no fight simulated. This idea could reuse that: a fleet order sets a high war rate for a time, and the result is the wrecks and losses that the catch-up adds.
- `system-saving.md` §3 holds saved world state.

## Open (Claude's questions)
- How are the fleet's losses and the enemy's losses decided without a fight: a formula from fleet strength, a seeded roll, or a short hidden simulation?
- What does the player see: only wrecks, a report, or both?
