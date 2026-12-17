# Jump gates and ancient gates

Status: in spec (`docs/spec/system-locations/system-sites_gate.md`, built S9 2026-12-15).

- Two kinds of gate (user, 2026-12-15). **Jump gates** are common and in use; people are around them (`jump_gate` kind). **Ancient gates** are rare and undiscovered, with no people around; they hide mysteries and jump the player far across the galaxy (`ancient_gate` kind). Everything below is about ancient gates unless it says otherwise.
- About 100 ancient gates in the whole galaxy. An ancient gate is a very rare location kind, placed by a galaxy-level pass.
- Gates cross vast stretches of the galaxy that the normal jump range cannot. This is a gameplay element, and it is why reach at the start is small ([galaxy population density and reach](galaxy-population-density.md)).
- Gates are a network, not pairs (user). A gate can lead to several other gates.
- Access codes (user, like No Man's Sky): a found gate cannot be used at first. The player must find ancient ruins, which give the code to unlock another gate. Ancient ruins are a site ([location contents](location-contents.md)).

- A code unlocks one destination gate for good (user, decided).
- When the player activates a gate, they see a list of the codes they have discovered, and pick a destination.
- Visiting a gate gives the player that gate's code.
- Each ancient ruin points to one gate, fixed by the generator (the same ruin always gives the same code; user, decided).
- The code alone is enough to travel to a gate; the player need not have visited it (user, decided). The player never types a code: a found code just appears in the list.

- Common jump gates (user, decided): they come in pairs (each gate has one partner; about 1 000 pairs), unlike ancient gates, which are a network.
- Common jump gates (user, decided): a faster, cheaper jump that goes a little further than the normal jump radius. About 2 000 in the galaxy for now (user, 2026-12-15; first said 800, raised so the rarity differs from the 100 ancient gates, but not so high that every other system has one).
- Ancient ruins are a rare site in normal locations, away from civilized factions: local population 0.1 or less, or lawlessness 0.5 or more (user, decided).
- Ancient ruins may do other things too, for example when the player already knows a gate (user, to talk about later).

## Questions (Claude)

## Ancient gate codes as coordinates (user, 2026-12-17)
- A code is the destination's coordinates in an unknown character system. Players can learn to read it by studying it. For now decoding is left to the players. It may expand later: for example an in-game decoding knowledge that grows with ruins and monuments (Claude's suggestion, not decided).

## Gate toll (user, 2026-12-17)
- Low priority: a faction receives the toll. Today it is a credit sink.
- Later: the toll is the distance cost with the faction standing factored in. Today it is distance only.
