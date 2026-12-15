# Location contents

Status: raw. Started 2026-12-15. See also [pirate presence](pirate-presence.md), [discovery](discovery.md), [economy](economy.md).

What kinds of location exist, which sites are in them, and what spawns around them.

## Words (user, 2026-12-15, decided)

- **Location**: a clickable place on the system map. It is one data type (`LocationDefinition`).
- **Location kind**: the template of a location (belt, planet orbit, wreck field, and so on).
- **Site**: a thing inside a location. A station, a derelict, a very large asteroid and a prop are all sites. A prop is a small, simple site.
- The old words "site" (for a location) and "point of interest" are retired. The old `site` location kind and the "Site Plane" words in the system camera spec (Site Plane, Site Band, Free Site) need a new name when the spec is written. Not in spec yet.

## Location kinds

Exist today: arrival, planet orbit, moon orbit, station, belt. The old `site` kind generates nothing; it is only a kind for hand-authored locations.

Proposed by Claude, liked by the user, not decided:

- Deep space location (user, 2026-12-15): at least one per system, population 0, still has things to see; always a valid arrival.
- Arrival is not a kind: it is a flag on one location, picked by seed from the non-hostile ones.
- Wreck or derelict field
- Pirate hideout
- Mining outpost: a site, not a location kind (user, 2026-12-15)
- Jump gate (user, 2026-12-15): the common gate in use. Ancient gate: a very rare kind, about 100 in the whole galaxy, no people. It is a gameplay element: it lets the player cross vast stretches of the galaxy that jumps cannot reach. It is not a small-chance site in many kinds.

Exploration locations (user; one kind per wonder; a strange planet or rogue body in the system spawns its location, the location never spawns the body): a whole location with its own background, not a prop. Landing in one gives points. After landing, it shows a special marker. Candidates (Claude and user, not decided): natural wonder (ring system, aurora), strange planet or moon, rogue body, spatial rift. A double star view is not a discoverable object: double stars exist and are part of every background.

## Sites

### Stations

- A station is a site inside a location, not a location kind. It shares its location with other things (asteroids, wrecks, traffic). Today's `station` kind makes one location per station; this would replace it.
- Rule (user, decided, for system generation only; construction is open, see [station construction](station-construction.md)): one clear owner per location. A location has at most one large station (the hub). It may also have outposts and smaller stations.
- Travel between sites must be quick, so trading between two stations is not tedious. The player moves between sites inside a location by cruise (user, decided): faster flight, not a warp. See [sub-location cruise](sub-location-cruise.md).
- Sizes follow the core in the stations spec: outpost core, station core, citadel core (`system-stations.md`, capacity). Only the station core is built.
- Special markets (user, idea): a black market in a pirate location, and an exotic market station. Link to the [economy](economy.md) idea.

### Natural and wreck sites

User and Claude, not decided:

- Asteroid cluster
- Derelict
- Debris field
- Very large asteroid: a unique asteroid type where a drilling or extraction station can be placed
- Beacon
- Gate
- Mining rig

### More sites (user wants all of Claude's list)

- Ice or gas pocket (fuel harvest)
- Smuggler cache (found by scanning)
- Cargo drop or pod cluster (loot of destroyed ships, see [salvage](ship-destruction-salvage.md))
- Patrol checkpoint (small armed platform of a faction)
- Research probe or relay
- Minefield
- Dead ship graveyard (large derelict cluster)
- Radiation or ion storm zone (overlaps [nebula](../spec/system-nebula/system-nebula.md))
- Traffic path (user): a route that ships fly along, so the player sees ships moving. How paths are placed is open.

### Props

- Exploration props (user): some have no use except experience for finding them. Ancient ruin or monument. Dead probe with a log.
- Satellite relay or dead satellite (orbits a planet location). User: also a derelict satellite and a working satellite
- Floating cargo container
- Escape pod (survivor, rescue contact or body)
- Shrine or memorial buoy (faction marker)
- Crashed ship on an asteroid (not on a moon: moons are backdrop and too far to see; user, 2026-12-15)
- Comet or ice chunk (harvest)
- Salvage claim marker (faction or player beacon on a wreck)
- Derelict asteroid base: a dead base inside a very large asteroid (user, 2026-12-15)
- Decoy or ambush bait (fake distress signal; ties to pirates)

## Discovery (user, 2026-12-15, decided)

- All sites, stations included, are hidden until the player finds them.
- The exception: sites of an allied faction are visible.
- Open: how a site is found (scan, approach, both). Link: [discovery](discovery.md).
- Open, user wants to talk about it later: the number of stations per system.

## Start systems (user, 2026-12-15, decided)

- Start systems are always populated. The 2 to 5 percent rule applies to other systems.
- The game finds a start system by searching with criteria, for single and multiplayer. See [start systems](multiplayer-start-systems.md).

## Pirates in the first spec (user, 2026-12-15, decided)

- One placeholder raider ship plus a pirate hideout location. More roles come later with the Corsair kit ([pirate faction](faction-pirate.md)).

## Weighting (user, 2026-12-15)

The chance of each site depends on the location kind and on system stats.

## Population

- Space is vast and sparse. Only about 2 to 5 percent of systems are populated.
- The game can change that. The player can build stations in a system and populate it. The rest is left to explore.
- System inputs to the weighting: star type, belt density, nebula strength. A star that is too strong or too large lowers population and station count. A weak star does the same.
- Planet count does not change site spawning. Planet type does, for planet locations: a terrestrial planet has a higher chance of a station.

## Spawns

- What spawns around a location (traffic, patrols, pirate raids) depends on the location.
- The location kind and the owning faction both decide it.
- Open: the exact table of kind, owner and spawns.

## Questions and suggestions (Claude)

Still open before a spec:

- Weights live in `.tres` files per location kind (content pattern). User agreed for system generation (2026-12-15).
