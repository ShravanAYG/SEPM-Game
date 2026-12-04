# Dry Fruit Ninja — Development Phases

This document breaks down the implementation of [GAME_PLAN.md](GAME_PLAN.md) into concrete, verifiable development phases starting from the current codebase (`ed6d425`).

---

## Current Starting Point (`HEAD: ed6d425`)

What is already working in the repository today:
- [project.godot](project.godot) — Godot 4.7 (`Forward Plus`, `Jolt Physics`), main scene [node_3d.tscn](node_3d.tscn).
- [node_3d.tscn](node_3d.tscn) — Contains:
  - Leveled `3×3` concrete floor (`floor`–`floor9` from [floor_concrete/scene.gltf](floor_concrete/scene.gltf)) with a single `WorldBoundaryShape3D` at `y = -2.82`.
  - `mallet` (`RigidBody3D` from [scene.gltf](scene.gltf) at `nodes/root_scale = 0.01`) with handle/head `CollisionShape3D`s and a `Hitbox` (`Area3D`).
  - `peanut` template (`RigidBody3D` from [peanut/scene.gltf](peanut/scene.gltf)) with `bounce = 0.45` (`PhysicsMaterial_peanut`).
  - `HUD` (`CanvasLayer`) with `ScoreLabel` and `HintLabel`.
- [hammer_controller.gd](hammer_controller.gd) — Fixed-pivot Spacebar swing (`KEY_SPACE`) that detects unscored `RigidBody3D`s in `Hitbox`, applies impulse, and increments `score`.
- [peanut_spawner.gd](peanut_spawner.gd) — Spawns `peanut` duplicates every `0.22 s` from a single top-left offset onto the original peanut's floor spot.

---

## Phase 1 — Lighting, Mouse 3D Aiming & Click-to-Smash

**Goal**: Make the scene clearly lit and replace the stationary Spacebar hammer with smooth 3D mouse aiming and Left-Click smashing.

### Files to Modify / Create
- Modify: [node_3d.tscn](node_3d.tscn)
- Modify: [hammer_controller.gd](hammer_controller.gd)

### Tasks
1. **Fix Scene Lighting**:
   - Add a `DirectionalLight3D` (angled top-front-left with soft shadows) and a `WorldEnvironment` (procedural sky + balanced ambient light) to [node_3d.tscn](node_3d.tscn) so the mallet, peanuts, and future dry fruits render with full textures instead of dark silhouettes.
   - Adjust or increase `AreaLight3D` `area_range` if kept as a fill light.
2. **Mouse Cursor 3D Raycast Tracking**:
   - Define an angled 3D strike plane in front of `Camera3D` (passing through the target play zone around `(0, -1.5, 1.0)` facing the camera).
   - In `_physics_process`, project the mouse cursor using `camera.project_ray_origin(mouse_pos)` and `camera.project_ray_normal(mouse_pos)` to find the 3D hover target, clamped within arena bounds.
   - Smoothly move the tool's pivot/aim position toward the projected cursor point while preserving the swing animation around the pivot.
3. **Left-Click Strike Input**:
   - Trigger `trigger_swing()` on `InputEventMouseButton` (`MOUSE_BUTTON_LEFT`, pressed, non-echo), optionally keeping `KEY_SPACE` as a secondary binding.
   - Update `HUD/HintLabel` text to `"Move Mouse & Left-Click to Smash!"`.

### Exit Criteria
- Running [node_3d.tscn](node_3d.tscn) shows lit wooden mallet and textured peanuts.
- Moving the mouse moves the hammer smoothly across the strike zone; left-clicking swings down at the cursor position and scores `+1` when hitting a peanut.

---

## Phase 2 — Omnidirectional Launching & Hit Feedback ("Juice")

**Goal**: Launch dry fruits from all directions across the camera view and make every smash feel responsive and rewarding.

### Files to Modify / Create
- Modify: [peanut_spawner.gd](peanut_spawner.gd) (or rename/refactor to `scripts/fruit_spawner.gd`)
- Modify: [node_3d.tscn](node_3d.tscn)
- Create: `scripts/floating_popup.gd`, `scenes/vfx/crack_particles.tscn`

### Tasks
1. **Omnidirectional Ballistic Spawner**:
   - Replace the single `spawn_offset` in [peanut_spawner.gd](peanut_spawner.gd) with randomized perimeter spawn zones around the camera frustum (left, right, top-left, top-right, overhead, and back-left/right).
   - Compute parabolic launch velocities toward randomized target points inside the central arena strike zone (`x ∈ [-2.5, 2.5]`, `y ∈ [-2.0, 0.5]`, `z ∈ [0.0, 2.5]`).
   - Add wave/difficulty ramp (gradually shortening `spawn_interval` and occasionally spawning 2–3 fruit volleys).
2. **Combo Multiplier**:
   - Track consecutive hits within a rolling combo window (e.g., `1.5 s` or multi-hits in a single swing) and display `Combo xN` on the HUD.
3. **Visual & Tactile Feedback**:
   - Spawn `GPUParticles3D` shell fragments at the impact point on hit.
   - Add subtle `Camera3D` micro-shake decaying smoothly after each strike/impact.
   - Project 3D hit positions to screen space (`Camera3D.unproject_position`) to show floating `+Points` popups.

### Exit Criteria
- Peanuts arc across the arena from all directions rather than one stream.
- Strikes spawn shell particle bursts, camera micro-shake, combo counters, and floating score popups.

---

## Phase 3 — Multi-Hit Dry Fruits & "Kernel Blast" Twist

**Goal**: Introduce harder dry-fruit tiers, shell crack states, and the **Beeja Blast** chain-reaction + spice mechanics.

### Files to Create / Modify
- Create: `scripts/dry_fruit_data.gd` (`Resource`), `scripts/dry_fruit.gd` (`RigidBody3D`), `scenes/dry_fruit.tscn`
- Create: `resources/dry_fruits/*.tres` (`peanut.tres`, `almond.tres`, `walnut.tres`, `coconut.tres`, `chili_bomb.tres`, `golden_cardamom.tres`)
- Create: `scripts/kernel_projectile.gd`, `scenes/kernel_projectile.tscn`
- Modify: `scripts/fruit_spawner.gd`, [hammer_controller.gd](hammer_controller.gd)

### Tasks
1. **`DryFruitData` & Multi-Hit `DryFruit` Class**:
   - Parameterize `max_hp`, `points_reward`, `mass`, `bounce`, `scale`, `mesh`, and `kernel_burst_count`.
   - Implement `take_damage(amount: int, hit_dir: Vector3)`:
     - Non-lethal hits decrement `hp`, flash/wobble the mesh, swap to a cracked visual state (material/overlay or scale pulse), and apply knockback.
     - Lethal hits (`hp <= 0`) shatter the dry fruit, award points (scaled by combo & floor buffs), and spawn **Kernel Blast** projectiles.
2. **Dry Fruit Asset Roster**:
   - Configure **Peanut** (`1 HP`, `10 pts`, `0` burst), **Almond/Pistachio** (`3 HP`, `30 pts`, `1` kernel), **Walnut** (`6 HP`, `75 pts`, `3` kernels), and **Coconut/Macadamia** (`12 HP`, `200 pts`, `4–5` kernels).
3. **Kernel Blast Chain Reactions**:
   - When a medium/hard nut shatters, spawn high-speed `KernelProjectile` bodies radiating outward toward nearby airborne `DryFruit` nodes (or along random spread vectors).
   - Kernel collisions deal damage to other dry fruits and count as **Chain Hits** with bonus points.
4. **Chili Bombs & Golden Cardamom ("Masala Fever")**:
   - **Chili Bomb**: Direct tool hits reset combo and briefly stun/recoil the tool; indirect **Kernel Blast** hits detonate it cleanly for `+50` bonus points.
   - **Golden Cardamom Pod**: Cracking it activates **Masala Fever** (`5 s` of `Engine.time_scale = 0.55` slow-motion + accelerated nut volleys + golden HUD vignette).

### Exit Criteria
- Soft peanuts break in 1 hit while harder nuts visibly survive weak hits until their HP reaches 0.
- Shattering tough nuts fires pressurized kernels that crack neighboring nuts and detonate Chili Bombs cleanly.

---

## Phase 4 — Tool Progression & Point Redemption Shop

**Goal**: Implement the **Iron Rod → Mallet → Electric Saw** progression system powered by spending earned points.

### Files to Create / Modify
- Create: `scripts/game_manager.gd` (Autoload)
- Create: `scripts/tool_data.gd` (`Resource`), `resources/tools/*.tres` (`iron_rod.tres`, `mallet.tres`, `electric_saw.tres`)
- Create: `scenes/tools/iron_rod.tscn`, `scenes/tools/mallet.tscn`, `scenes/tools/electric_saw.tscn`
- Create: `ui/shop_menu.tscn`, `scripts/shop_menu.gd`
- Refactor: [hammer_controller.gd](hammer_controller.gd) → `scripts/tool_controller.gd`

### Tasks
1. **Persistent Economy (`GameManager`)**:
   - Track `points_balance` (spendable currency), `best_score`, `unlocked_tools` (starting with `["iron_rod"]`), and `equipped_tool`.
   - Save/load state to `user://save.cfg` using `ConfigFile`.
2. **Three-Tier Tool System (`ToolController`)**:
   - **Iron Rod (`0 pts`)**: `1` damage/hit, narrow `0.35 m` hitbox, fast jab/whack animation.
   - **Mallet (`250 pts`)**: Existing [scene.gltf](scene.gltf) asset, `3` damage/hit, wide `0.95 m` hitbox, strong AoE knockback.
   - **Electric Saw (`1,000 pts`)**: Spinning blade animation + continuous damage ticks (`5` damage/tick on cooldown) while holding Left Mouse Button and sweeping across nuts.
3. **Shop / Armory UI**:
   - Add a `Shop` button (and `Tab` shortcut) on the HUD that pauses spawning (`get_tree().paused = true` or spawner pause) and opens `shop_menu.tscn`.
   - Display each tool's cost, damage/range stats, `Redeem` button (enabled when `points_balance >= cost`), and `Equip` button once unlocked.

### Exit Criteria
- New players begin with the **Iron Rod** and must tap multiple times to crack medium/hard nuts.
- Accumulating `250` and `1,000` points lets players redeem and equip the **Mallet** and **Electric Saw**, persisting across restarts.

---

## Phase 5 — Switchable Floor Scenes, Surface Modifiers & Final Polish

**Goal**: Make floor scenes swappable at runtime with unique gameplay physics, and polish audio/menus for a complete playable loop.

### Files to Create / Modify
- Create: `scripts/floor_data.gd` (`Resource`), `scripts/floor_manager.gd`
- Create: `scenes/floors/floor_concrete.tscn`, `scenes/floors/floor_tawa.tscn`, `scenes/floors/floor_jaggery.tscn`, `scenes/floors/floor_thali.tscn`
- Create: `resources/floors/*.tres`
- Modify: `ui/shop_menu.tscn` (add **Arenas / Floors** tab), [node_3d.tscn](node_3d.tscn) / `scenes/main.tscn`

### Tasks
1. **Modular Floor Extraction (`FloorManager`)**:
   - Move the leveled `3×3` `floor_concrete` tiles from [node_3d.tscn](node_3d.tscn) into `scenes/floors/floor_concrete.tscn`.
   - Replace static floor children in the main scene with a `FloorAnchor` managed by `FloorManager` that swaps floor scenes cleanly at runtime.
2. **Distinct Floor Scenes & Physics Rules**:
   - **Concrete Courtyard** *(Default, `0 pts`)*: Standard `0.45` bounce.
   - **Sizzling Cast-Iron Tawa** *(Unlockable/Selectable)*: Nuts contacting the floor get tagged `roasted = true` (glow/steam) for `2.0 s` granting **2× points**, plus a small upward thermal pop.
   - **Sticky Jaggery / Wood Board**: High friction, `0.10` bounce — slows landed nuts down for easy multi-hit cracking.
   - **Brass Festival Thali**: High `0.85` bounce + metallic ring SFX, launching landed nuts back into the air.
3. **Audio & Game Loop Polish**:
   - Add `AudioStreamPlayer` sound effects for tool swings, electric saw hum, nut cracks/shatters, Kernel Blasts, floor bounces, and shop purchases.
   - Add a lightweight Start / Pause overlay and Reset Save option for testing progression cleanly.
   - Verify full gameplay loop via Godot headless + `xvfb-run` render checks with zero RID/ObjectDB leaks.

### Exit Criteria
- Players can switch floor scenes from the Shop/Customization UI without restarting, observing both visual theme changes and distinct surface physics/scoring modifiers.
- Full loop (aim → crack → chain-blast → redeem points → upgrade Rod → Mallet → Electric Saw → switch floors) runs cleanly with zero engine errors.
