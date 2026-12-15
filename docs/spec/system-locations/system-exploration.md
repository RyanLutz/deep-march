# Exploration Locations
*Tier 3 — Starter spec for the sites system. Status: starter, written 2026-12-15. Not built. Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Whole locations that exist to be found: natural wonder, strange planet or moon, rogue body, spatial rift. One location kind per wonder (`system-sites.md` §5.1).

## Decided

- Landing gives points and shows a special marker afterwards.
- A strange planet or rogue body spawns its location: the body is a planet type the system generator places, and its type names the location kind (`system-sites.md` rule 12). A natural wonder or spatial rift is placed by chance, with no body.
- Contents: one landmark site, a few natural sites, no population-driven sites.
- A double star view is not discoverable: double stars exist in every background.

## Placeholder first

Each kind has one landmark prop (a named mesh) and a landing reward flag.

## Open (to flesh out)

- Experience design (points, what they unlock).
- The wonders: art, background, events.
- Planet types: `strange`, `rogue`, their generator weights.
