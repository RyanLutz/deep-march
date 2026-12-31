using Godot;
using System.Collections.Generic;

namespace DeepMarch;

/// <summary>
/// High-performance projectile pool and hitscan resolver.
/// Manages the `coast` projectiles and the immediate resolution of `instant` ones
/// (system-projectile_data.md §3). It moves shots, finds hits and decides when a trigger fires;
/// DamageResolver runs the results. `thrust` projectiles are Missile bodies (GuidedProjectilePool).
///
/// C# only — this is the sole C# gameplay system per architecture rules.
/// One node per location instance (system-instance_isolation.md §5); talks to its
/// instance's LocationEventBus only and ray-casts in its instance's physics space.
/// </summary>
public partial class ProjectileManager : Node3D
{
	[Export] public int DumbPoolCapacity = 4096;   // P7: 250 ships opening fire at once overflowed 1024
	[Export] public int DebugMeshCount = 128;  // Max simultaneously rendered projectile spheres
	/// XZ distance from the location centre past which projectiles despawn
	/// (radius + lost_margin). 0 = off. Set by LocationInstance.install_services.
	[Export] public float LostRadius = 0f;

	// ── Dumb projectile pool ────────────────────────────────────────────

	private struct DumbProjectile
	{
		public Vector3 Position;
		public Vector3 Velocity;
		public Vector3 StartPosition;   // spawn point on the plane, for the drawn height
		public float MuzzleHeight;      // drawn only: the simulation stays at Y = 0
		public float Age;
		public float Travelled;
		public float HitPoints;       // > 0: can be shot down
		public int ProximityFired;    // bit per proximity trigger
		public int Depth;             // 0 = from a muzzle, +1 per `spawn` result
		public float Scale;           // charge share of the shot, else 1
		public ProjectileDef Def;
		public ulong OwnerEntityId;   // owner ship net_id (EntityRegistry)
		public string OwnerFaction;
		public Godot.Collections.Array<Rid> Exclude;   // owner body, then the bodies it pierced
		public bool Moved;            // false until its first step: nothing to sweep yet
		public bool Active;
	}

	private DumbProjectile[] _dumbPool;
	private float _convergeSlope = 0.035f;   // tan of the pitch a drawn shot falls at (weapons spec §5)
	private int _activeDumbCount;
	private int _busySlot = -1;   // the shot whose trigger runs now: its own blast does not hit it
	private bool _exhaustedWarned;
	private int _reportedCount;   // this pool's share of ProjectileManager.dumb_active_count

	// ── Hitscan queue ───────────────────────────────────────────────────

	private struct HitscanRequest
	{
		public Vector3 Origin;
		public Vector3 Direction;
		public float Range;
		public ProjectileDef Def;
		public ulong OwnerEntityId;   // owner ship net_id (EntityRegistry)
		public Rid OwnerRid;
		public string OwnerFaction;
		public float Scale;           // share of one hit: 1, or the physics tick of a continuous beam
		public int Depth;
		public string HardpointId;
	}

	private readonly List<HitscanRequest> _hitscanQueue = new();

	// ── Projectile data cache ───────────────────────────────────────────

	private enum Condition { Time, Distance, Interval, Proximity, Destroyed }

	private readonly record struct TriggerDef(Condition Condition, float Value, int Index, bool Ends);

	private sealed class ProjectileDef
	{
		public string Id;
		public GodotObject Resource;
		public readonly List<TriggerDef> Triggers = new();
		public readonly Dictionary<string, string> Fates = new();   // surface id -> ProjectileDefinition.fate()
		public bool HasProximity;
		public bool HitsProjectiles;
		public float HitPoints;
		public float HitRadius;
		public Color RimColor;        // `body` slot (EffectsService.body_look); BodyWidth 0 = no body
		public Color CoreColor;
		public float BodyLength;
		public float BodyWidth;
		public float BeamWidth;       // instant: 0 = a line
		public Color TrailColor;      // `trail` slot (EffectsService.trail_look); TrailWidth 0 = no trail
		public float TrailLength;
		public float TrailWidth;
	}

	private readonly Dictionary<string, ProjectileDef> _defs = new();

	// ── Service references ──────────────────────────────────────────────

	private Node _perf;
	private Node _eventBus;
	private Node _contentRegistry;
	private GodotObject _registry;   // EntityRegistry of the instance

	// ── Projectile/tracer visualization ─────────────────────────────────

	private MultiMesh _projectileMultiMesh;
	private MultiMeshInstance3D _multiMeshInstance;
	private MultiMesh _trailMultiMesh;   // one streak behind each drawn shot

	// ── Lifecycle ───────────────────────────────────────────────────────

	public override void _Ready()
	{
		_perf = GetNode("/root/PerformanceMonitor");
		_eventBus = LocationEventBusScript.Call("of", this).AsGodotObject() as Node;
		_contentRegistry = GetNode("/root/ContentRegistry");
		_registry = EntityRegistryScript.Call("of", this).AsGodotObject();

		_dumbPool = new DumbProjectile[DumbPoolCapacity];

		var balance = GD.Load<Resource>("res://core/resources/default_balance.tres");
		float pitch = (float)balance.Get("muzzle_converge_pitch_degrees");
		_convergeSlope = Mathf.Tan(Mathf.DegToRad(Mathf.Max(pitch, 0.1f)));

		_eventBus.Connect("request_spawn_dumb",
			new Callable(this, MethodName.OnRequestSpawnDumb));
		_eventBus.Connect("request_fire_hitscan",
			new Callable(this, MethodName.OnRequestFireHitscan));

		_setup_projectile_visuals();

		GD.Print($"[ProjectileManager] Ready — dumb pool: {DumbPoolCapacity}, render: {DebugMeshCount}");
	}

	private void _setup_projectile_visuals()
	{
		// Pooled projectile spheres (ballistic, dumb rocket)
		_multiMeshInstance = new MultiMeshInstance3D();
		_multiMeshInstance.Name = "ProjectileMeshes";
		_multiMeshInstance.CastShadow = GeometryInstance3D.ShadowCastingSetting.Off;
		AddChild(_multiMeshInstance);

		_projectileMultiMesh = new MultiMesh();
		_projectileMultiMesh.TransformFormat = MultiMesh.TransformFormatEnum.Transform3D;
		_projectileMultiMesh.UseColors = true;   // rim_color of the body
		_projectileMultiMesh.UseCustomData = true;   // core_color of the body
		_projectileMultiMesh.Mesh = _create_projectile_mesh();
		_projectileMultiMesh.InstanceCount = DebugMeshCount;
		_multiMeshInstance.Multimesh = _projectileMultiMesh;

		_trailMultiMesh = new MultiMesh();
		_trailMultiMesh.TransformFormat = MultiMesh.TransformFormatEnum.Transform3D;
		_trailMultiMesh.UseColors = true;
		_trailMultiMesh.Mesh = _create_trail_mesh();
		_trailMultiMesh.InstanceCount = DebugMeshCount;
		AddChild(new MultiMeshInstance3D
		{
			Name = "ProjectileTrails",
			CastShadow = GeometryInstance3D.ShadowCastingSetting.Off,
			Multimesh = _trailMultiMesh,
		});

		for (int i = 0; i < DebugMeshCount; i++)
		{
			_projectileMultiMesh.SetInstanceTransform(i, Hidden);
			_trailMultiMesh.SetInstanceTransform(i, Hidden);
		}
	}

	private static readonly Transform3D Hidden = new(Basis.Identity.Scaled(Vector3.Zero), Vector3.Zero);

	/// A flat 1 x 1 quad from the shot (z = 0) to the tail (z = 1), which fades to nothing.
	private static Mesh _create_trail_mesh()
	{
		var arrays = new Godot.Collections.Array();
		arrays.Resize((int)Mesh.ArrayType.Max);
		arrays[(int)Mesh.ArrayType.Vertex] = new Vector3[] { new(-0.5f, 0f, 0f), new(0.5f, 0f, 0f), new(0.5f, 0f, 1f), new(-0.5f, 0f, 1f) };
		var clear = new Color(1f, 1f, 1f, 0f);
		arrays[(int)Mesh.ArrayType.Color] = new Color[] { Colors.White, Colors.White, clear, clear };
		arrays[(int)Mesh.ArrayType.Index] = new int[] { 0, 1, 2, 0, 2, 3 };
		var mesh = new ArrayMesh();
		mesh.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, arrays);
		mesh.SurfaceSetMaterial(0, new StandardMaterial3D
		{
			ShadingMode = BaseMaterial3D.ShadingModeEnum.Unshaded,
			Transparency = BaseMaterial3D.TransparencyEnum.Alpha,
			BlendMode = BaseMaterial3D.BlendModeEnum.Add,
			CullMode = BaseMaterial3D.CullModeEnum.Disabled,
			VertexColorUseAsAlbedo = true,
			VertexColorIsSrgb = true,
		});
		return mesh;
	}

	private Mesh _create_projectile_mesh()
	{
		var sphere = new SphereMesh();
		sphere.Radius = 0.5f;   // 1 m across: width and length of the body scale it
		sphere.Height = 1f;
		sphere.RadialSegments = 16;
		sphere.Rings = 8;

		sphere.Material = new ShaderMaterial { Shader = GD.Load<Shader>("res://assets/shaders/projectile_body.gdshader") };
		return sphere;
	}



	public override void _PhysicsProcess(double delta)
	{
		float dt = (float)delta;

		// Dumb pool update
		_perf.Call("begin", "ProjectileManager.dumb_update");
		UpdateDumbPool(dt);
		_perf.Call("end", "ProjectileManager.dumb_update");

		// Hitscan resolution
		ProcessHitscanQueue();

		// Collision checks (sweep raycasts for dumb projectiles)
		_perf.Call("begin", "ProjectileManager.collision_checks");
		ProcessDumbCollisions();
		_perf.Call("end", "ProjectileManager.collision_checks");

		// Report active count (summed over instances, N-07)
		_perf.Call("add_count", "ProjectileManager.dumb_active_count", _activeDumbCount - _reportedCount);
		_reportedCount = _activeDumbCount;

		UpdateProjectileVisuals();
	}

	public override void _ExitTree()
	{
		_perf?.Call("add_count", "ProjectileManager.dumb_active_count", -_reportedCount);
		_reportedCount = 0;
	}

	// ── Projectile/tracer visualization ────────────────────────────────

	private void UpdateProjectileVisuals()
	{
		int meshIndex = 0;
		for (int i = 0; i < _dumbPool.Length && meshIndex < DebugMeshCount; i++)
		{
			ref var proj = ref _dumbPool[i];
			if (!proj.Active)
				continue;

			// Drawn height falls in a line from the muzzle to the plane (visual only).
			float drawn = 0f;
			if (proj.MuzzleHeight != 0f)
			{
				float travelled = proj.Position.DistanceTo(proj.StartPosition);
				drawn = proj.MuzzleHeight - Mathf.Sign(proj.MuzzleHeight) * travelled * _convergeSlope;
				if (drawn * proj.MuzzleHeight < 0f) drawn = 0f;
			}
			var pos = new Vector3(proj.Position.X, 0.5f + drawn, proj.Position.Z);
			var back = proj.Velocity.LengthSquared() > 0.0001f ? -proj.Velocity.Normalized() : Vector3.Back;
			var width = proj.Def.BodyWidth;
			var transform = width <= 0f || proj.Def.BodyLength <= 0f ? Hidden
				: new Transform3D(new Basis(Vector3.Up.Cross(back) * width, Vector3.Up * width, back * proj.Def.BodyLength), pos);
			_projectileMultiMesh.SetInstanceTransform(meshIndex, transform);
			_projectileMultiMesh.SetInstanceColor(meshIndex, proj.Def.RimColor);
			_projectileMultiMesh.SetInstanceCustomData(meshIndex, proj.Def.CoreColor);
			_trailMultiMesh.SetInstanceTransform(meshIndex, TrailTransform(proj, pos));
			_trailMultiMesh.SetInstanceColor(meshIndex, proj.Def.TrailColor);
			meshIndex++;
		}

		for (int i = meshIndex; i < DebugMeshCount; i++)
		{
			_projectileMultiMesh.SetInstanceTransform(i, Hidden);
			_trailMultiMesh.SetInstanceTransform(i, Hidden);
		}
	}

	/// The streak: never longer than the flight so far (system-effects.md §6).
	private static Transform3D TrailTransform(in DumbProjectile proj, Vector3 pos)
	{
		float speed = proj.Velocity.Length();
		float length = Mathf.Min(proj.Travelled, proj.Def.TrailLength);
		if (proj.Def.TrailWidth <= 0f || length < 0.01f)
			return Hidden;
		var back = -proj.Velocity / speed;
		return new Transform3D(new Basis(Vector3.Up.Cross(back) * proj.Def.TrailWidth, Vector3.Up, back * length), pos);
	}

	// ── Dumb pool update ────────────────────────────────────────────────

	private void UpdateDumbPool(float delta)
	{
		int activeCount = 0;

		for (int i = 0; i < _dumbPool.Length; i++)
		{
			ref var proj = ref _dumbPool[i];
			if (!proj.Active)
				continue;

			proj.Age += delta;
			if (!RunTriggers(i, delta))
				continue;

			proj.Moved = true;
			proj.Position += proj.Velocity * delta;
			proj.Position = new Vector3(proj.Position.X, 0f, proj.Position.Z);
			if (LostRadius > 0f && proj.Position.LengthSquared() > LostRadius * LostRadius)
			{
				proj.Active = false;
				continue;
			}
			activeCount++;
		}

		_activeDumbCount = activeCount;
	}

	/// Time, distance and interval triggers that became true in this step, then proximity.
	/// False when one of them ended the shot.
	private bool RunTriggers(int slot, float delta)
	{
		ref var proj = ref _dumbPool[slot];
		float step = proj.Velocity.Length() * delta;
		proj.Travelled += step;
		foreach (var t in proj.Def.Triggers)
		{
			bool now = t.Condition switch
			{
				Condition.Time => proj.Age - delta < t.Value && proj.Age >= t.Value,
				Condition.Distance => proj.Travelled - step < t.Value && proj.Travelled >= t.Value,
				Condition.Interval => t.Value > 0f
					&& Mathf.Floor(proj.Age / t.Value) > Mathf.Floor((proj.Age - delta) / t.Value),
				_ => false,
			};
			if (now && !Fire(slot, t, null))
				return false;
		}
		return true;
	}

	/// Runs one trigger of a shot. False when it ended the shot (its slot may already hold a new one).
	private bool Fire(int slot, TriggerDef t, Node target)
	{
		var shot = _dumbPool[slot];
		if (t.Ends)
			_dumbPool[slot].Active = false;   // first, so its own blast and children do not meet it
		int busy = _busySlot;
		_busySlot = t.Ends ? -1 : slot;
		_eventBus.EmitSignal("projectile_triggered", shot.Position, shot.Def.Id, t.Index,
			(long)shot.OwnerEntityId, target, shot.Velocity, shot.Depth, (double)shot.Scale);
		_busySlot = busy;
		return !t.Ends && _dumbPool[slot].Active;
	}

	// ── Dumb collision checks ───────────────────────────────────────────

	private void ProcessDumbCollisions()
	{
		var spaceState = GetWorld3D()?.DirectSpaceState;
		if (spaceState == null)
			return;

		for (int i = 0; i < _dumbPool.Length; i++)
		{
			ref var proj = ref _dumbPool[i];
			if (!proj.Active || !proj.Moved)
				continue;

			// Sweep raycast: from where the projectile was to where it is now
			var prevPos = proj.Position - proj.Velocity * (float)GetPhysicsProcessDeltaTime();
			prevPos = new Vector3(prevPos.X, 0f, prevPos.Z);

			// Skip zero-length rays (stationary projectile, shouldn't happen)
			if (prevPos.DistanceSquaredTo(proj.Position) >= 0.0001f && !Sweep(spaceState, i, prevPos))
				continue;
			if (proj.Def.HasProximity)
				CheckProximity(spaceState, i, prevPos);
		}
	}

	/// Hits between `prevPos` and the shot. False when the shot ended or turned.
	private bool Sweep(PhysicsDirectSpaceState3D space, int slot, Vector3 prevPos)
	{
		ref var proj = ref _dumbPool[slot];
		for (int n = 0; n < MaxPierce; n++)
		{
			var query = PhysicsRayQueryParameters3D.Create(prevPos, proj.Position);
			query.Exclude = proj.Exclude;
			var result = space.IntersectRay(query);
			bool hit = result.ContainsKey("collider");
			var hitPos = hit ? result["position"].AsVector3() : proj.Position;
			hitPos = new Vector3(hitPos.X, 0f, hitPos.Z);

			// A projectile in the way comes first.
			if (proj.Def.HitsProjectiles && HitProjectile(prevPos, hitPos, true, (long)proj.OwnerEntityId,
					proj.OwnerFaction, proj.Def.Id, proj.Scale, slot, out var meet))
			{
				bool goesOn = Fate(proj.Def, "projectile") == "pierce";
				Impact(slot, null, meet, -proj.Velocity.Normalized(), !goesOn);
				if (!goesOn || !_dumbPool[slot].Active)
					return false;
			}
			if (!hit)
				return true;

			var collider = result["collider"].AsGodotObject() as Node;
			var normal = result["normal"].AsVector3();
			string fate = collider == null ? "end" : Fate(proj.Def, SurfaceScript.Call("of", collider).AsString());
			var shot = proj;
			Impact(slot, collider, hitPos, normal, fate != "pierce");
			if (fate == "pierce")
			{
				if (!_dumbPool[slot].Active)
					return false;
				proj.Exclude.Add(result["rid"].AsRid());
				continue;
			}
			_activeDumbCount--;
			if (fate == "reflect")
				Reflect(shot, hitPos, normal);
			return false;
		}
		return true;
	}

	private const int MaxPierce = 8;   // bodies one shot passes in one physics step

	/// Reports the hit; DamageResolver does all damage math and results.
	private void Impact(int slot, Node target, Vector3 hitPos, Vector3 normal, bool ends)
	{
		var shot = _dumbPool[slot];
		if (ends)
			_dumbPool[slot].Active = false;
		int busy = _busySlot;
		_busySlot = ends ? -1 : slot;
		_eventBus.EmitSignal("projectile_impact", hitPos, shot.Def.Id, (long)shot.OwnerEntityId, target,
			normal, shot.Velocity, (double)shot.Scale, shot.Depth);
		_busySlot = busy;
	}

	/// `reflect`: the shot ended at the surface; a new one leaves it at the mirrored angle and keeps the age.
	private void Reflect(DumbProjectile shot, Vector3 at, Vector3 normal)
	{
		var n = new Vector3(normal.X, 0f, normal.Z);
		n = n.LengthSquared() < 0.0001f ? -shot.Velocity.Normalized() : n.Normalized();
		if (n.Dot(shot.Velocity) > 0f)
			n = -n;
		int slot = Spawn(at + n * 0.05f, shot.Velocity.Bounce(n), shot.Depth, shot.Def, (long)shot.OwnerEntityId, shot.Scale);
		if (slot < 0)
			return;
		_dumbPool[slot].Age = shot.Age;
		_dumbPool[slot].Travelled = shot.Travelled;
		_dumbPool[slot].HitPoints = shot.HitPoints;
		_dumbPool[slot].ProximityFired = shot.ProximityFired;
	}

	/// `proximity`: a ship of another faction, or a projectile when `hits_projectiles`, within the distance.
	private void CheckProximity(PhysicsDirectSpaceState3D space, int slot, Vector3 prevPos)
	{
		foreach (var t in _dumbPool[slot].Def.Triggers)
		{
			ref var proj = ref _dumbPool[slot];
			if (t.Condition != Condition.Proximity || (proj.ProximityFired & (1 << t.Index)) != 0)
				continue;
			var near = NearShip(space, proj.Position, t.Value, proj.OwnerFaction, proj.Exclude);
			if (near == null && !(proj.Def.HitsProjectiles && FindProjectile(prevPos, proj.Position, true,
					(long)proj.OwnerEntityId, proj.OwnerFaction, t.Value, slot, out _, out _, out _)))
				continue;
			proj.ProximityFired |= 1 << t.Index;
			if (!Fire(slot, t, near))
				return;
		}
	}

	/// The first ship of another faction whose hull is within `radius` metres of `at`, or null.
	private Node NearShip(PhysicsDirectSpaceState3D space, Vector3 at, float radius, string faction,
		Godot.Collections.Array<Rid> exclude)
	{
		_nearShape.Radius = radius;
		var query = new PhysicsShapeQueryParameters3D { Shape = _nearShape, Exclude = exclude };
		query.Transform = new Transform3D(Basis.Identity, at);
		foreach (var r in space.IntersectShape(query))
		{
			if (r["collider"].AsGodotObject() is Node n && n.IsInGroup("ships")
					&& n.Get("faction").AsString() != faction)
				return n;
		}
		return null;
	}

	private readonly SphereShape3D _nearShape = new();

	/// `explode`: every body in the radius, each one time (DamageResolver).
	public Godot.Collections.Array<Node3D> BodiesNear(Vector3 center, float radius, int max)
	{
		var found = new Godot.Collections.Array<Node3D>();
		_nearShape.Radius = radius;
		var query = new PhysicsShapeQueryParameters3D { Shape = _nearShape, Transform = new Transform3D(Basis.Identity, center) };
		foreach (var r in GetWorld3D().DirectSpaceState.IntersectShape(query, max))
			if (r["collider"].AsGodotObject() is Node3D n && !found.Contains(n))
				found.Add(n);
		return found;
	}

	/// For the arc pool: every body, not in `exclude`, that a line of `radius` metres half width through `points` touches,
	/// each one time: [body, rid, point on the line nearest its centre].
	public Godot.Collections.Array BodiesOnLine(Vector3[] points, float radius, Godot.Collections.Array<Rid> exclude)
	{
		var found = new Godot.Collections.Array();
		var seen = new Godot.Collections.Array<Rid>(exclude);
		var space = GetWorld3D().DirectSpaceState;
		var box = new Aabb(points[0], Vector3.Zero);
		foreach (var p in points)
			box = box.Expand(p);
		_nearShape.Radius = box.Size.Length() * 0.5f + radius;   // most ticks nothing is near: one query
		var near = new PhysicsShapeQueryParameters3D { Shape = _nearShape, Exclude = seen, Transform = new Transform3D(Basis.Identity, box.GetCenter()) };
		if (space.IntersectShape(near, 1).Count == 0)
			return found;
		for (int i = 0; i + 1 < points.Length; i++)
		{
			var along = points[i + 1] - points[i];
			float length = along.Length();
			_lineShape.Radius = radius;
			_lineShape.Height = length + radius * 2f;
			var y = length > 0.001f ? along / length : Vector3.Right;
			var query = new PhysicsShapeQueryParameters3D { Shape = _lineShape, Exclude = seen,
				Transform = new Transform3D(new Basis(y.Cross(Vector3.Up), y, Vector3.Up).Orthonormalized(), points[i] + along * 0.5f) };
			foreach (var r in space.IntersectShape(query))
			{
				var rid = r["rid"].AsRid();
				if (seen.Contains(rid) || r["collider"].AsGodotObject() is not Node3D body)
					continue;
				seen.Add(rid);
				found.Add(new Godot.Collections.Array { body, rid,
					Geometry3D.GetClosestPointToSegment(body.GlobalPosition * new Vector3(1f, 0f, 1f), points[i], points[i + 1]) });
			}
		}
		return found;
	}

	private readonly CapsuleShape3D _lineShape = new();

	/// For the missile pool: NearShip around a missile.
	public Node ShipNearMissile(Vector3 at, float radius, string faction, Rid launcher) =>
		NearShip(GetWorld3D().DirectSpaceState, at, radius, faction,
			launcher.IsValid ? new Godot.Collections.Array<Rid> { launcher } : new Godot.Collections.Array<Rid>());

	// ── Projectiles as targets (system-projectile_data.md §6) ───────────

	/// The nearest shootable projectile of another owner and faction that the segment meets within `reach`
	/// metres plus its hit radius. `moving`: both moved in this step (else a beam along the segment).
	private bool FindProjectile(Vector3 from, Vector3 to, bool moving, long ownerId, string faction, float reach,
		int skip, out int slot, out Node missile, out Vector3 at)
	{
		slot = -1;
		missile = null;
		at = to;
		float best = float.MaxValue;
		float dt = moving ? (float)GetPhysicsProcessDeltaTime() : 0f;
		for (int i = 0; i < _dumbPool.Length; i++)
		{
			ref var p = ref _dumbPool[i];
			if (!p.Active || p.HitPoints <= 0f || i == skip || (long)p.OwnerEntityId == ownerId
					|| (faction != "" && p.OwnerFaction == faction))
				continue;
			float k = Meets(from, to, p.Position, p.Velocity * dt, reach + p.Def.HitRadius);
			if (k < best) { best = k; slot = i; }
		}
		foreach (var v in Missiles())
		{
			if (v.AsGodotObject() is not RigidBody3D m || m.IsQueuedForDeletion() || !m.IsInsideTree()
					|| m.Get("hit_points").AsSingle() <= 0f || m.Get("owner_id").AsInt64() == ownerId
					|| (faction != "" && m.Get("faction").AsString() == faction))
				continue;
			var def = GetDef(m.Get("projectile_id").AsString());
			float k = Meets(from, to, m.GlobalPosition, m.LinearVelocity * dt, reach + def.HitRadius);
			if (k < best) { best = k; slot = -1; missile = m; }
		}
		if (best == float.MaxValue)
			return false;
		at = from.Lerp(to, best);
		return true;
	}

	/// Share (0..1) of the segment where it is nearest to a target that moved by `move` to `pos`,
	/// or MaxValue when it stays farther than `radius`.
	private static float Meets(Vector3 from, Vector3 to, Vector3 pos, Vector3 move, float radius)
	{
		var a = from - (pos - move);
		var d = (to - from) - move;
		float k = d.LengthSquared() < 1e-6f ? 0f : Mathf.Clamp(-a.Dot(d) / d.LengthSquared(), 0f, 1f);
		return (a + d * k).LengthSquared() <= radius * radius ? k : float.MaxValue;
	}

	private Godot.Collections.Array Missiles() =>
		_registry == null ? new Godot.Collections.Array() : _registry.Call("query", "missile").AsGodotArray();

	/// Damages the first projectile on the segment with the attacker's impact damage on `projectile`.
	private bool HitProjectile(Vector3 from, Vector3 to, bool moving, long ownerId, string faction,
		string attackerId, float scale, int skip, out Vector3 at)
	{
		if (!FindProjectile(from, to, moving, ownerId, faction, GetDef(attackerId).HitRadius, skip,
				out int slot, out Node missile, out at))
			return false;
		var attacker = GetDef(attackerId).Resource;
		if (missile != null)
			missile.Call("hit", attacker, scale);
		else
			Hurt(slot, DamageScript.Call("projectile_damage", attacker, _dumbPool[slot].Def.Resource).AsSingle() * scale);
		return true;
	}

	/// For the missile pool: null or the meeting point.
	public Variant MissileHitsProjectile(Vector3 from, Vector3 to, long ownerId, string faction, string attackerId, float scale) =>
		HitProjectile(from, to, true, ownerId, faction, attackerId, scale, -1, out var at) ? at : default(Variant);

	/// For the missile pool: a shootable projectile within `radius` of the segment.
	public bool ProjectileNear(Vector3 from, Vector3 to, long ownerId, string faction, float radius) =>
		FindProjectile(from, to, true, ownerId, faction, radius, -1, out _, out _, out _);

	/// `explode`: every projectile in the radius takes the damage (DamageResolver).
	public void BlastProjectiles(Vector3 center, float radius, float amount, string damageType)
	{
		for (int i = 0; i < _dumbPool.Length; i++)
		{
			ref var p = ref _dumbPool[i];
			if (p.Active && p.HitPoints > 0f && i != _busySlot
					&& p.Position.DistanceTo(center) <= radius + p.Def.HitRadius)
				Hurt(i, amount * DamageScript.Call("projectile_multiplier", p.Def.Resource, damageType).AsSingle());
		}
		foreach (var v in Missiles())
			if (v.AsGodotObject() is Node3D m && m.IsInsideTree() && m.GlobalPosition.DistanceTo(center) <= radius)
				m.Call("blast", amount, damageType);
	}

	private void Hurt(int slot, float amount)
	{
		ref var p = ref _dumbPool[slot];
		p.HitPoints -= amount;
		if (p.HitPoints > 0f)
			return;
		p.Active = false;
		foreach (var t in p.Def.Triggers)
			if (t.Condition == Condition.Destroyed)
				Fire(slot, t with { Ends = true }, null);
	}

	// ── Hitscan resolution ──────────────────────────────────────────────

	private void ProcessHitscanQueue()
	{
		if (_hitscanQueue.Count == 0)
			return;

		var spaceState = GetWorld3D()?.DirectSpaceState;
		if (spaceState == null)
		{
			_hitscanQueue.Clear();
			return;
		}

		// A result can queue a new beam (a spawned instant projectile): it resolves in this pass too.
		for (int q = 0; q < _hitscanQueue.Count; q++)
		{
			var req = _hitscanQueue[q];
			var endPoint = req.Origin + req.Direction * req.Range;
			endPoint = new Vector3(endPoint.X, 0f, endPoint.Z);

			var exclude = new Godot.Collections.Array<Rid>();
			if (req.OwnerRid.IsValid)
				exclude.Add(req.OwnerRid);

			var beamEnd = endPoint;
			bool hit = false;
			for (int n = 0; n < MaxPierce; n++)
			{
				var result = BeamHit(spaceState, req, endPoint, exclude);
				bool body = result.ContainsKey("collider");
				var hitPos = body ? result["position"].AsVector3() : endPoint;
				hitPos = new Vector3(hitPos.X, 0f, hitPos.Z);
				if (req.Def.HitsProjectiles && HitProjectile(req.Origin, hitPos, false, (long)req.OwnerEntityId,
						req.OwnerFaction, req.Def.Id, req.Scale, -1, out var meet))
				{
					hit = true;
					EmitBeamImpact(req, null, meet, -req.Direction);
					if (Fate(req.Def, "projectile") != "pierce")
					{
						beamEnd = meet;
						break;
					}
				}
				if (!body)
					break;
				hit = true;
				var collider = result["collider"].AsGodotObject() as Node;
				string fate = collider == null ? "end" : Fate(req.Def, SurfaceScript.Call("of", collider).AsString());
				if (collider != null)
					EmitBeamImpact(req, collider, hitPos, result["normal"].AsVector3());
				if (fate != "pierce")
				{
					// A wide beam can touch beside its line: the drawn end stays on the line.
					beamEnd = req.Origin + req.Direction * (hitPos - req.Origin).Dot(req.Direction);
					break;
				}
				exclude.Add(result["rid"].AsRid());
			}

			// Notify WeaponComponent of actual hitscan endpoint so beam visual can clamp correctly
			_eventBus.EmitSignal("hitscan_resolved",
				req.Origin, beamEnd, hit,
				req.Def.Id, (long)req.OwnerEntityId, req.HardpointId, (double)req.Scale);
		}

		_hitscanQueue.Clear();
	}

	/// The first body on the beam as a ray result {position, normal, collider, rid}, or empty. `beam_width`: a sphere cast.
	private Godot.Collections.Dictionary BeamHit(PhysicsDirectSpaceState3D space, HitscanRequest req, Vector3 end,
		Godot.Collections.Array<Rid> exclude)
	{
		float radius = req.Def.BeamWidth * 0.5f;
		if (radius <= 0f)
		{
			var ray = PhysicsRayQueryParameters3D.Create(req.Origin, end);
			ray.Exclude = exclude;
			return space.IntersectRay(ray);
		}
		_nearShape.Radius = radius;
		var query = new PhysicsShapeQueryParameters3D { Shape = _nearShape, Exclude = exclude,
			Transform = new Transform3D(Basis.Identity, req.Origin), Motion = req.Direction * Mathf.Max(req.Range - radius, 0f) };
		var cast = space.CastMotion(query);
		if (cast.Length < 2 || cast[1] >= 1f)
			return new Godot.Collections.Dictionary();
		query.Transform = new Transform3D(Basis.Identity, req.Origin + query.Motion * cast[1]);
		var rest = space.GetRestInfo(query);
		if (!rest.ContainsKey("rid"))
			return new Godot.Collections.Dictionary();
		return new Godot.Collections.Dictionary { ["position"] = rest["point"], ["normal"] = rest["normal"],
			["rid"] = rest["rid"], ["collider"] = InstanceFromId(rest["collider_id"].AsUInt64()) };
	}

	private void EmitBeamImpact(HitscanRequest req, Node target, Vector3 at, Vector3 normal) =>
		_eventBus.EmitSignal("projectile_impact", at, req.Def.Id, (long)req.OwnerEntityId, target,
			normal, req.Direction, (double)req.Scale, req.Depth);

	// ── Signal handlers ─────────────────────────────────────────────────

	private void OnRequestSpawnDumb(Vector3 position, Vector3 velocity,
		int depth, string projectileId, long ownerId, double scale)
	{
		var def = GetDef(projectileId);
		if (def != null)
			Spawn(position, velocity, depth, def, ownerId, (float)scale);
	}

	/// Puts a new shot in a free slot. Returns the slot, or -1.
	private int Spawn(Vector3 position, Vector3 velocity, int depth, ProjectileDef def, long ownerId, float scale)
	{
		// Find an inactive slot
		for (int i = 0; i < _dumbPool.Length; i++)
		{
			if (_dumbPool[i].Active || i == _busySlot)
				continue;

			ref var proj = ref _dumbPool[i];
			proj.Position = new Vector3(position.X, 0f, position.Z);
			proj.StartPosition = proj.Position;
			proj.MuzzleHeight = position.Y;
			proj.Velocity = new Vector3(velocity.X, 0f, velocity.Z);
			proj.Age = 0f;
			proj.Travelled = 0f;
			proj.Moved = false;
			proj.HitPoints = def.HitPoints;
			proj.ProximityFired = 0;
			proj.Depth = depth;
			proj.Scale = scale;
			proj.Def = def;
			proj.OwnerEntityId = (ulong)ownerId;
			var owner = ResolveOwner(ownerId);
			proj.OwnerFaction = owner?.Get("faction").AsString() ?? "";
			proj.Exclude = new Godot.Collections.Array<Rid>();
			if (owner != null)
				proj.Exclude.Add(owner.GetRid());
			proj.Active = true;
			_activeDumbCount++;
			return i;
		}

		if (!_exhaustedWarned)   // once per instance: per-drop warnings cost more than the drop (P7)
			GD.PushWarning("[ProjectileManager] Dumb pool exhausted — projectiles dropped");
		_exhaustedWarned = true;
		return -1;
	}

	private void OnRequestFireHitscan(Vector3 origin, Vector3 direction,
		double rangeVal, string projectileId, long ownerId, string hardpointId, double scale, int depth)
	{
		var def = GetDef(projectileId);
		if (def == null)
			return;
		var owner = ResolveOwner(ownerId);
		_hitscanQueue.Add(new HitscanRequest
		{
			Origin = new Vector3(origin.X, 0f, origin.Z),
			Direction = new Vector3(direction.X, 0f, direction.Z).Normalized(),
			Range = (float)rangeVal,
			Def = def,
			OwnerEntityId = (ulong)ownerId,
			OwnerRid = owner?.GetRid() ?? new Rid(),
			OwnerFaction = owner?.Get("faction").AsString() ?? "",
			HardpointId = hardpointId,
			Scale = (float)scale,
			Depth = depth
		});
	}

	// ── Owner lookup ────────────────────────────────────────────────────

	private static readonly GDScript EntityRegistryScript =
		GD.Load<GDScript>("res://gameplay/world/EntityRegistry.gd");
	private static readonly GDScript LocationEventBusScript =
		GD.Load<GDScript>("res://gameplay/world/LocationEventBus.gd");

	private static readonly GDScript SurfaceScript =
		GD.Load<GDScript>("res://core/resources/SurfaceData.gd");
	private static readonly GDScript DamageScript =
		GD.Load<GDScript>("res://gameplay/weapons/DamageResolver.gd");

	/// Resolves an owner net_id to its body once, at spawn
	/// (system-instance_isolation.md §4; replaces InstanceFromId).
	private PhysicsBody3D ResolveOwner(long ownerNetId) =>
		ownerNetId <= 0 ? null : _registry?.Call("get_entity", ownerNetId).AsGodotObject() as PhysicsBody3D;

	// ── Projectile data cache ───────────────────────────────────────────

	private string Fate(ProjectileDef def, string surface)
	{
		if (!def.Fates.TryGetValue(surface, out var fate))
			def.Fates[surface] = fate = def.Resource.Call("fate", surface).AsString();
		return fate;
	}

	/// Null for an unknown id. The resource's `changed` signal (the weapon lab) empties the cache; shots in
	/// flight keep the data they started with.
	private ProjectileDef GetDef(string id)
	{
		if (_defs.TryGetValue(id, out var def))
			return def;
		var res = _contentRegistry.Call("get_projectile", id).AsGodotObject() as Resource;
		if (res == null)
		{
			GD.PushError($"[ProjectileManager] Unknown projectile '{id}'");
			return null;
		}
		def = new ProjectileDef
		{
			Id = id,
			Resource = res,
			HitsProjectiles = res.Get("hits_projectiles").AsBool(),
			HitPoints = res.Get("hit_points").AsSingle(),
			HitRadius = res.Get("hit_radius").AsSingle(),
			BeamWidth = res.Get("beam_width").AsSingle(),
		};
		if (res.Get("movement").AsString() == "coast")
		{
			var effects = GetNode("/root/EffectsService");
			var look = effects.Call("body_look", res.Get("body")).AsGodotDictionary();
			if (look.Count > 0)
			{
				def.RimColor = look["rim_color"].AsColor();
				def.CoreColor = look["core_color"].AsColor();
				def.BodyLength = look["length"].AsSingle();
				def.BodyWidth = look["width"].AsSingle();
			}
			look = effects.Call("trail_look", res.Get("trail")).AsGodotDictionary();
			if (look.Count > 0)
			{
				def.TrailColor = look["color"].AsColor();
				def.TrailLength = look["length"].AsSingle();
				def.TrailWidth = look["width"].AsSingle();
			}
		}
		var triggers = res.Get("triggers").AsGodotArray();
		for (int i = 0; i < triggers.Count; i++)
		{
			var t = triggers[i].AsGodotObject();
			if (!System.Enum.TryParse<Condition>(t.Get("condition").AsString(), true, out var condition))
				continue;   // impact: found by Sweep
			def.Triggers.Add(new TriggerDef(condition, t.Get("value").AsSingle(), i,
				t.Call("has_result", "end").AsBool()));
			def.HasProximity |= condition == Condition.Proximity;
		}
		var changed = new Callable(this, MethodName.ClearDefs);
		if (!res.IsConnected(Resource.SignalName.Changed, changed))
			res.Connect(Resource.SignalName.Changed, changed);
		return _defs[id] = def;
	}

	private void ClearDefs() => _defs.Clear();
}
