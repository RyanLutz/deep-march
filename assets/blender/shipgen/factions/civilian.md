# Civilian faction style (civic shuttle)

## Rules from the user (2026-12-23)
- Build each part from one mesh. Extrude the shapes. Do not add separate shapes on top. (A preference.)
- Every part combination must look designed to go together.
- The secondary colour is continuous from the nose through the hull. Parts do not have to end it the same way, but they must connect it the same way.

## 2026-12-23 (user)
- Tiers differ by wing variations only ("no need for the extra doodads like the window trim and the antenna"). Said for cab C.
- Cab B has no winglets (user 2026-12-23). Its tiers differ by utility detail on the sides.
- Faction look (user 2026-12-24): consumerist, sleek, luxury. Think B-29 glass nose, luxury yacht, Bentley.
- Fighting vehicles (user 2026-12-24): sleek and futuristic like Star Citizen, but low poly. Original designs.

## Mesh technique (user 2026-12-24: "well formed, continuous where possible, low poly meshes per part, and that the parts fit together")
- One closed shell per part (turrets apart). Nozzles, cowls, fins, arms and pods grow out of the body by inset and extrude of its own faces; no tube or box pushed through a wall. A second shell only for a thing that moves or hangs (crane arm, launch boat).
- Edge loops follow the form and are spent where the form changes. No loops along a straight run, no long thin strips, no needle triangles, no quad bent more than 5 cm.
- Sharp edges only where a form really breaks (window rims, chines, joint rims). Other edges are smooth; no sharp edge that ends in the middle of a smooth face.
- Joint faces: every shape of a slot has the same ring of points at its seat, in the same place, with the same colour split. The parent has the matching ring. Side parts have a root collar that lies on the hull side and goes in 5 to 15 cm.
- Check: `mesh_audit.py` (shells, open edges, needles, bent quads, gaps between joined parts) and `wires.py` (picture of the edges) in `assets/blender/shipgen/`.

## Engines (user, 2026-12-26)

- Each faction has 2 or 3 unique engine shapes and ways to arrange them. Not one round nozzle for all. The Sol engine kit is the example of variety.

- Engine colour (user, 2026-12-26): "I usually only paint the engine colors on vertical surfaces with normals facing backward, not the whole inside of the bell." Blue goes only on the flat back face of the throat. Bell walls are not blue.
