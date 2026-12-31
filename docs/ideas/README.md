# Ideas

What the user might want. Nobody builds from these files. Rules: `CLAUDE.md` § Where Things Go.

| Idea | Status | Summary |
|---|---|---|
| [Civic Transit Union](faction-civic-transit-union.md) | in spec | Civilian, neutral; transit and trade, maintains the gates, police and patrols, sleek luxury look |
| [Sol faction](faction-sol.md) | in spec | Sun cult, tough slow ships, heat weapons |
| [Null faction](faction-null.md) | in spec | Rogue AI, nanite swarms, zombie ships, nanite clouds |
| [Pirate presence](pirate-presence.md) | decided | Pirates warp into unsecured systems, with a cap |
| [Player death and respawn](player-death.md) | decided | Respawn at friendly station, insurance, escort retreat |
| [Friendly](friendly.md) | decided | What counts as a friendly station or location |
| [Discovery](discovery.md) | raw | Locations and objects must be discovered |
| [Start systems](multiplayer-start-systems.md) | in spec (search built S8) | Security level, start system found by criteria (single and multiplayer), hard start |
| [Economy](economy.md) | in spec (trade depth: draft) | Credits, cargo (volume + mass), 8 goods, role prices, repair; tick and AI trade are raw |
| [Interactive station map](station-map.md) | raw | Top-down station view on landing, click a module to open its window, people give contracts or crew |
| [On-foot station gameplay](on-foot-station.md) | raw | Walk the station as a person, fight in a hostile takeover; not core now |
| [Follow camera and Tactical lock](camera-follow-and-lock.md) | raw | Pilot follow-behind camera that turns only under thrust; Tactical free camera, double-click lock, orbit |
| [Formations and tactics](formations-and-tactics.md) | raw | Players discover formations and tactics (fights against factions, experience) and use them in battle |
| [Ship destruction and salvage](ship-destruction-salvage.md) | raw | Destruction tiers (25 % lost minimum), cargo pods, husks to tow, reverse engineer or mine |
| [Technology and research](technology-research.md) | raw | Technologies gained by research and by reverse engineering husks |
| [Towing](towing.md) | raw | Ships tow husks to a station; must move by physics |
| [Turrets](turrets.md) | in spec | Built-in turrets that turn and carry their hardpoints (weapons spec §5); faction turret kit not built yet |
| [Weapons and equipment](weapons-and-equipment.md) | raw | Weapon gaps, grapples, tractor beams, jammers, radar, weapon kit and sizes |
| [AI part pipeline](ai-part-pipeline.md) | raw | Image to mesh for ship parts (local and hosted options), agent blocks low-poly parts over the dense mesh |
| [Mining](mining.md) | in spec (Civic MVP) | Each faction mines its own way: drones, harvester + hauler, plasma vaporizing; on-ship processing |
| [Iron Accord](faction-iron-accord.md) | in spec | Brutalist look, cannons, heavy hull, imperial (WWII Germany feel, no atrocities) |
| [Aurelian Empire](faction-aurelian-empire.md) | raw | Imperialistic faction, inspired by Alexander the Great; does not retreat |
| [Aegis of Elysium](faction-aegis-of-elysium.md) | raw | Defends what it has, does not conquer; small, highly trained, effective military |
| [Pirate factions](faction-pirate.md) | raw | Themed clans; Corsair Fleet (ghost galleons, ambush, boarding); Steppe Horde (horn rams, lamellar armour, hit and run); Maelstrom Syndicate (serrated cyber scrap, jamming, breaching); Draugr Raiders (viking longships, ramming); Rust Warlords (spiked war-rigs, plows, salvage) |
| [Axum techno cult](faction-axum.md) | merged into Maelstrom | Crazy techno cult; lasers, fast kinetic missiles, fast fragile agile ships; new name open |
| [Location contents](location-contents.md) | in spec (draft, `system-sites.md`) | Site types, points of interest in each, what spawns around them |
| [Sub-location cruise](sub-location-cruise.md) | in spec (draft); interrupt open | Fast flight between sites inside a location, in this iteration; the interrupt on hostiles or damage is open, settle later |
| [Station construction](station-construction.md) | raw | RTS station building; does one owner per location hold, or can a rival build beside or must it take over |
| [Galaxy population density and reach](galaxy-population-density.md) | in spec (density and reach built S8) | Noise map for population and faction start, centre occluded; only 3 to 6 systems reachable at start |
| [Jump gates](jump-gates.md) | in spec | About 100 gates, a network; access codes found at ancient ruins unlock destinations |
| [Off-screen fleet battles](offscreen-fleet-battles.md) | raw | Late game: order a fleet into a system you are not in, see the wrecks when you return; reuses the derelict war catch-up |
| [System events](system-events.md) | raw | Occurrences in a system: a comet crossing, storms, passing ships, fading signals; not decided |
| [Traffic layers](traffic-layers.md) | in spec (ambient); tracked and story raw | Ambient, tracked and story traffic; trade, military and industry types; convoys are events |
| [Waking an ancient gate](ancient-gate-waking.md) | in spec (basic wake); cost raw | An ancient gate is woken before it opens; may cost something besides a code; for later |
| [Fuel and heat](fuel-and-heat.md) | raw | No fuel yet; heat only on weapons; costs for cruise and jumps are for later |
| [Site visuals](site-visuals.md) | raw | Make the sites and ambience look right now that the data objects exist; needs the native feature audit first |
| [Godot native replacements](godot-native-replacements.md) | raw | Find hand-built things (effects and so on) that Godot has natively; the user saw some neat ones |
| [Engine streamer profile](engine-streamer-profile.md) | raw | Streamer cross-section follows the nozzle outline from the mesh; full ring profile near, flat ribbon far (LOD) |
| [Resource density and asteroids](resource-density-and-asteroids.md) | raw (asteroid generator in spec: `system-asteroids.md`, draft) | Galaxy resource map from noise (like the inverse of population), shared SDF asteroid meshes, richness varies inside a site, strange asteroids in strange systems |
| [Item art](item-art.md) | raw | Cel shaded pictures for goods and modules; outline colour has a meaning, not defined yet |
| [Asteroid and derelict dwellings](asteroid-dwellings.md) | raw | Fly into big asteroids and derelicts with dwellings; skull-island pirate homes (outside hideouts first) |
| [Detection, scanning and evasion](detection-scanning-evasion.md) | raw | Sweeping radar that pings contacts; topics for the whole sensor and stealth suite |
| [Docking bays on ships](carrier-docking.md) | in spec | Small ships dock on carriers at any speed, ride along, repair, refit, some escape if the carrier dies |
| [Mining outposts](mining-outposts.md) | raw | Bored tunnels and rooms by faction; pirates take or reuse other factions' colonies |
| [Combat arenas](combat-arenas.md) | in spec | Test tool: arenas and game modes (death match, asteroid haul, flagship, carrier war), configuration and respawn UI |
