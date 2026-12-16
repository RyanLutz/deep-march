extends Node

## Windowed view of site entities (system-sites.md §6.1, S12) for screenshots. Finds one site of each
## entity type in the first `systems` systems, builds its location (site_objects only, no ships) and
## looks down at the site's first body from `min_height` (rings: `height_factor` x outer radius), `hold_sec` per site, then quits.
## No ship moves. Logs [SiteEntitiesView] lines.
## Godot --path . res://test/SiteEntitiesView.tscn

@export var systems: int = 40
@export var hold_sec: float = 8.0
@export var height_factor: float = 2.5
@export var min_height: float = 45.0


func _ready() -> void:
	Session.discovery.set_process(false)
	var picks: Dictionary = {}   # site id → [def, index]
	var sampled := 0
	for star: SFStarRecord in StarField.get_destinations():
		if sampled >= systems:
			break
		sampled += 1
		for def: LocationDefinition in LocationDirectory.get_system(star.system_id):
			for i in def.sites.size():
				var id := String(def.sites[i].site_id)
				var sd: SiteDefinition = ContentRegistry.sites.get(id)
				if sd != null and sd.params.has("entity") and not picks.has(id):
					picks[id] = [def, i]
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-60, 30, 0)
	for id in picks:
		var def: LocationDefinition = picks[id][0]
		var i: int = picks[id][1]
		var inst := LocationInstance.create(self, def, LocationDirectory.config())
		LocationSpawner.run(inst, LocationSpawner.site_objects_of(def), RandomNumberGenerator.new(), null, 1000, 0)
		get_viewport().world_3d = inst.viewport.world_3d
		var ent: Dictionary = ContentRegistry.sites[id].params.entity
		var p: Vector3 = def.sites[i].position
		var cam := Camera3D.new()   # in the root viewport, which draws the instance world
		cam.far = 50000.0
		add_child(cam)
		# Close view of the site's first body; the scatter is sparse (km), bodies are metres.
		for b: Node in inst.registry.query(&"asteroid"):
			if b is SiteBody and (b as SiteBody).look.get("site_key") == SiteGenerator.site_key(def.id, i):
				p = (b as SiteBody).position
				break
		var h := maxf(min_height, float(ent.get("outer_m", 0.0)) * height_factor)
		cam.look_at_from_position(p + Vector3(0, h, h * 0.6), p)
		cam.current = true
		inst.add_child(light.duplicate())
		print("[SiteEntitiesView] %s: %s site %d at %s, %d bodies" % [id, def.id, i, p,
			inst.registry.query(&"asteroid").size()])
		await get_tree().create_timer(hold_sec).timeout
		cam.queue_free()
		# Instances stay: freeing the world the root viewport just left crashes the renderer
		# (LocationManager._show keeps the boot world for the same reason).
	print("[SiteEntitiesView] done")
	get_tree().quit()
