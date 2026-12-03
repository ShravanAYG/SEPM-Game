# Beeja Blaster — Game Plan

## 1. Concept Overview

**Beeja Blaster** is a 3D arcade smashing game inspired by *Fruit Ninja*, themed around **dry fruits and nuts**. Dry fruits launch into the arena from all directions in parabolic arcs; the player tracks them across the screen with their **mouse cursor** and **clicks** to strike and crack them open for points.

- **Risk & Reward**: Softer nuts crack in a single hit, while tougher hard-shelled nuts require multiple hits (or stronger tools) and grant significantly more points.
- **Tool Progression**: Players redeem earned points to unlock and equip stronger tools — progressing from an **Iron Rod** → **Mallet** → **Electric Saw**.
- **Custom Arenas**: Players can switch between multiple **floor scenes** (starting with the concrete floor) to customize their arena.

---

## 1.5 Special Twist & Theme: "Pressurized Seeds" (*The Beeja Blast*)

To live up to the name **Beeja Blaster** (*"Beeja"* = seed/nut) and set the game apart from a standard *Fruit Ninja* clone, the dry fruits are **hyper-pressurized, spice-charged seeds** with three interlocking twists:

1. **Kernel Blast Chain Reactions**:
   - Cracking a hard-shelled dry fruit doesn't just vanish — **its pressurized inner kernels rocket outward** as high-speed projectiles (and a small shockwave).
   - Flying kernels collide with nearby airborne dry fruits, triggering **ricochet chain-reaction cracks** across the arena! Harder nuts (Walnut, Coconut) burst into more kernels, turning tough shells into tactical "cluster bombs" worth targeting in the middle of a wave.
2. **Physics-Interactive Floors (Arenas Change Gameplay)**:
   - Switching floor scenes isn't just cosmetic — each surface alters **bounce, friction, and flavor modifiers** (e.g., a **Sizzling Cast-Iron Tawa** roasts landed nuts for a **2× Roasted Bonus** before popping them back up, while a **Sticky Jaggery Slab** pins fast nuts down for easier multi-hit cracking).
3. **Spice Hazards & "Masala Fever" Slow-Mo**:
   - **Dried Chili / Peppercorn Bombs**: Occasionally mixed into volleys; hitting one directly resets your combo and knocks your tool back — *unless* you detonate it indirectly using a flying **Kernel Blast** ricochet for bonus points!
   - **Golden Saffron / Cardamom Pod**: Cracking this rare glowing pod triggers **Masala Fever** (5 seconds of golden slow-motion `time_scale`, heightened bounce, and rapid nut rain for huge chain combos).

---

## 2. Current Project Baseline

Built in **Godot 4.7** (`Forward Plus` renderer, `Jolt Physics`):

- [project.godot](project.godot) — Project configuration (`Beeja Blaseter`, main scene `node_3d.tscn`, Jolt Physics).
- [node_3d.tscn](node_3d.tscn) — Main 3D scene containing:
  - Leveled `3×3` tiled `floor_concrete` arena (`floor`–`floor9`) with `WorldBoundaryShape3D` floor collision.
  - `mallet` (`RigidBody3D` from [scene.gltf](scene.gltf)) controlled via [hammer_controller.gd](hammer_controller.gd) and `Hitbox` (`Area3D`).
  - `peanut` template (`RigidBody3D` from [peanut/scene.gltf](peanut/scene.gltf)) with `bounce = 0.45`.
  - `HUD` (`CanvasLayer` with `ScoreLabel` and `HintLabel`).
- [peanut_spawner.gd](peanut_spawner.gd) — Spawns `peanut` instances in a stream onto a target spot.
- [hammer_controller.gd](hammer_controller.gd) — Kinematic swing + `Hitbox` collision scoring.

> **Immediate baseline observation**: Current renders use only a single distant `AreaLight3D` (`y = 8.56`, default range `5.0` m), causing the mallet and peanuts to appear as dark silhouettes. Adding a `DirectionalLight3D` and `WorldEnvironment` (procedural sky + ambient lighting) should be part of Phase 1 polish.

---

## 3. Core Gameplay Systems

### 3.1 Mouse-Driven Aiming & Click-to-Strike
Replace the fixed-pivot Spacebar swing with direct 3D mouse control:
- **Cursor Tracking**: Cast a ray from `Camera3D` through `get_viewport().get_mouse_position()` onto an angled 3D **strike plane** (or arena depth surface) in front of the camera so the active tool smoothly tracks the cursor (`lerp` / `slerp` for weight).
- **Click Action**:
  - **Left Click (`MOUSE_BUTTON_LEFT`)**: Triggers a fast strike/swing at the cursor's 3D world position.
  - **Hold Left Click (Electric Saw tier)**: Keeps the saw blade spinning continuously for rapid multi-tick slicing/cracking as you sweep the mouse across incoming dry fruits.
- **Strike Feedback ("Game Feel")**:
  - Shell-crack particles / nut fragment bursts on hit and shatter.
  - Micro camera shake scaled to tool impact power.
  - Floating `+10` / `CRACK!` 3D-to-2D HUD popups at the hit position.
  - **Combo Bonus**: Cracking multiple dry fruits within a short window (or in one swing) awards a multiplier (`x2`, `x3`, ...).

### 3.2 Omnidirectional Dry-Fruit Spawning
Evolve [peanut_spawner.gd](peanut_spawner.gd) into a full multi-directional launcher:
- **Spawn Zones**: Emit from **all directions** around the arena perimeter — left, right, top-left, top-right, overhead, and front/back corners — targeting randomized points inside the central camera strike zone.
- **Ballistic Arcs**: Compute initial velocities dynamically from each spawn point to a randomized target apex/landing point in the play area, with random spin and slight bounce variation.
- **Pacing & Escalation**:
  - Start with gentle 1–2 fruit arcs (`Peanut` heavy).
  - Ramp spawn frequency, simultaneous launches ("volleys"), and tougher nut probability as score/time increases.
  - Auto-cleanup of off-screen or settled fragments beyond `max_active_fruits` / lifetime timer.

### 3.3 Dry Fruit Tiers & Durability
Create a shared `DryFruit` (`RigidBody3D`) script driven by a `DryFruitData` (`Resource`) so new dry fruits can be added declaratively:

| Tier | Dry Fruit | HP (Hits / Damage) | Points | Behavior & Visuals |
| :--- | :--- | :---: | :---: | :--- |
| **1 (Soft)** | **Peanut** *(existing)* | 1 | 10 | Light, bouncy (`bounce = 0.45`), shatters on a single tap. |
| **2 (Medium)** | **Pistachio / Almond** | 3 | 30 | First hit shows shell cracks + knocks back; breaks on 3 damage, blasts 1 kernel. |
| **3 (Hard)** | **Walnut / Hazelnut** | 6 | 75 | Heavy shell; emits chips until cracked, then blasts 2–3 high-speed kernels into nearby nuts. |
| **4 (Armored)** | **Coconut / Macadamia** | 12 | 200 | High durability & mass; triggers a wide Kernel Blast shockwave (4+ kernels) for huge chain combos. |
| **Special (Hazard)** | **Chili / Pepper Bomb** | 1 | -combo / +50 indirect | Direct click triggers a smokey fizzle & breaks combo; indirect Kernel Blast detonation awards +50 bonus. |
| **Special (Bonus)** | **Golden Cardamom Pod** | 1 | 150 + Fever | Rare golden drop; cracking it activates **Masala Fever** (5 s slow-motion + dense nut rain). |

- **Crack Feedback**: Each non-lethal hit reduces `hp`, flashes/shakes the nut, swaps or overlays a cracked-shell material stage, and deflects the nut physically so the player has to track and finish it off (or cleave through it with a stronger tool).

---

## 4. Tool Progression & Point Redemption

Points act as both **score** and **redeemable currency** (`points_balance` saved persistently, plus `lifetime_score` for high-score tracking):

| Order | Tool | Cost (Points) | Damage / Hit | Hitbox Radius | Attack Feel |
| :---: | :--- | :---: | :---: | :---: | :--- |
| **1 (Starter)** | **Iron Rod** | Free (`0`) | `1` | Narrow (`0.35 m`) | Quick jab/whack; requires precision and multiple clicks on tough shells. |
| **2 (Upgrade)** | **Mallet** *(existing)* | `250` | `3` | Medium-Wide (`0.95 m`) | Heavy overhead smash with strong AoE knockback; cracks medium nuts in one slam. |
| **3 (Final)** | **Electric Saw** | `1,000` | `5` (or rapid DPS ticks) | Wide (`1.15 m`) | Motorized spinning blade; click-or-hold to shred hard & armored dry fruits on contact. |

- **Upgrade Loop**:
  - Players start every fresh run (or campaign) with the **Iron Rod**.
  - Pressing `Shop` / `Armory` (HUD button or `Tab`) pauses the spawner and opens the **Redeem & Customize** panel.
  - Redeeming points deducts from `points_balance`, unlocks the tool permanently (persisted in `user://save.cfg`), and allows equipping any unlocked tool immediately.

---

## 5. Switchable Floor / Arena Scenes

Decouple the floor tiles from [node_3d.tscn](node_3d.tscn) into modular floor scene presets managed by a `FloorManager`:

- **How It Works**:
  - Move the leveled 3×3 `floor_concrete` setup into `scenes/floors/floor_concrete.tscn`.
  - Add an empty `FloorAnchor` (`Node3D`) in the main scene that loads/swaps the selected floor scene cleanly at runtime (preserving a single `WorldBoundaryShape3D` or per-floor collider).
  - Include a **Floor Selector** inside the Shop / Customization menu (with optional point costs or free switching).
- **Planned Floor Scenes (with Unique Surface Modifiers)**:
  1. **Concrete Courtyard** *(existing `floor_concrete/scene.gltf`)* — **Balanced Ricochet**: Crisp medium-high bounce (`0.45`), giving reliable second-chance mid-air hits.
  2. **Sizzling Cast-Iron Tawa (Roasting Griddle)** — **2× Roast Buff**: Nuts touching the hot dark iron glow/steam and gain a **2× Roasted Multiplier** for 2 s before popping back up like popcorn.
  3. **Sticky Jaggery / Wooden Board** — **Pin & Smash**: High friction / low bounce (`0.10`), slowing landed nuts down so you can easily land rapid multi-hits with the Iron Rod.
  4. **Brass Festival Thali** — **Super Bounce**: High restitution (`0.85`) + metallic *clang* resonance that launches landed nuts high back into the strike zone for aerial chain blasts.

---

## 6. Proposed Architecture & Directory Structure

```text
beeja-blaseter/
├── project.godot
├── GAME_PLAN.md
├── assets/                     # Models, textures, audio (migrated or referenced cleanly)
│   ├── mallet/                 # Existing scene.gltf + textures/
│   ├── peanut/                 # Existing peanut/
│   ├── floors/                 # floor_concrete/ + future floor models
│   ├── tools/                  # iron_rod/ and electric_saw/ models
│   ├── fruits/                 # almond/, walnut/, coconut/ models
│   └── audio/                  # swing, shell_crack, shatter, saw_hum, coin_redeem
├── resources/
│   ├── dry_fruits/             # .tres configs (Peanut.tres, Almond.tres, Walnut.tres, Coconut.tres)
│   ├── tools/                  # .tres configs (IronRod.tres, Mallet.tres, ElectricSaw.tres)
│   └── floors/                 # .tres configs (Concrete.tres, Wood.tres, Granite.tres)
├── scenes/
│   ├── main.tscn               # Root gameplay scene (evolved from node_3d.tscn)
│   ├── dry_fruit.tscn          # Base RigidBody3D prefab parameterized by DryFruitData
│   ├── tools/                  # iron_rod.tscn, mallet.tscn, electric_saw.tscn
│   └── floors/                 # floor_concrete.tscn, floor_wood.tscn, floor_granite.tscn
├── scripts/
│   ├── game_manager.gd         # Score, currency balance, save/load, game state
│   ├── tool_controller.gd      # Mouse 3D raycast tracking, click/hold strikes, hit detection
│   ├── fruit_spawner.gd        # Omnidirectional ballistic wave spawner
│   ├── dry_fruit.gd            # HP, damage stages, shatter/score callbacks
│   └── floor_manager.gd        # Swaps active floor scene & environment lighting
└── ui/
    ├── hud.tscn                # Points balance, combo indicator, active tool badge, Shop button
    └── shop_menu.tscn          # Redeem points for Iron Rod / Mallet / Electric Saw + Floor switcher
```

---

## 7. Phased Implementation Roadmap

### Phase 1 — Lighting, Mouse Aiming & Omnidirectional Spawning
1. Add `DirectionalLight3D` and `WorldEnvironment` to [node_3d.tscn](node_3d.tscn) so the mallet, peanuts, and future assets are properly lit.
2. Update [hammer_controller.gd](hammer_controller.gd) to track the mouse position on a 3D strike plane via `Camera3D.project_ray_origin/normal` and strike on Left Mouse Button click.
3. Upgrade [peanut_spawner.gd](peanut_spawner.gd) to launch peanuts from multiple edges/angles (left, right, top, corners) through the camera's strike zone.

### Phase 2 — Multi-Hit Dry Fruits & Hit Juice
1. Implement `DryFruitData` (`Resource`) and `DryFruit` (`RigidBody3D`) with `hp`, damage/crack feedback, and point rewards.
2. Add 2–3 additional dry fruit models/variants (e.g., Almond, Walnut, Coconut) with distinct sizes, weights, and shell durability.
3. Add shatter particles, **Kernel Blast** projectile bursts (for chain-reaction cracks), floating `+Points` HUD popups, combo multiplier, and crack/impact sound effects.

### Phase 3 — Tool Progression & Point Redemption Shop
1. Create `ToolData` resources and tool prefabs for **Iron Rod** (starter), **Mallet** (mid-tier), and **Electric Saw** (top-tier with spinning blade + hold-to-saw).
2. Implement `GameManager` to track redeemable points (`points_balance`), persist unlocks (`user://save.cfg`), and support switching tools dynamically.
3. Build the **Shop / Armory UI** allowing players to redeem points for Mallet and Electric Saw and equip unlocked tools.

### Phase 4 — Swappable Floor Scenes & Polish
1. Extract the leveled `floor_concrete` 3×3 grid into a standalone floor scene (`floor_concrete.tscn`) and build `FloorManager`.
2. Add 2–3 extra floor theme scenes (Sizzling Cast-Iron Tawa, Sticky Jaggery Board, Brass Thali) with distinct `PhysicsMaterial` bounce/friction and surface buffs (e.g., 2× Roast multiplier).
3. Add a Floor Scene selector tab in the Shop/HUD, plus **Chili Bombs**, **Golden Cardamom (Masala Fever)** slow-mo waves, audio polish, and start/arcade menus.
