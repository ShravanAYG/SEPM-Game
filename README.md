# Dry Fruit Ninja

A 3D arcade nut-smashing game built in **Godot 4.7** (`Forward Plus`, `Jolt Physics`). Track dry fruits with your mouse cursor and floor aim reticle, click to smash nuts that land on the floor (mid-air hits fling them!), trigger **Kernel Blast** chain reactions, and redeem points in the **Armory & Shop** to unlock stronger tools while avoiding **Red Chillies**!

## Screenshots

| Mallet Smash | Gameplay Action |
| :---: | :---: |
| ![Mallet Gameplay](docs/screenshots/gameplay_mallet.png) | ![Combo Gameplay](docs/screenshots/gameplay_bat.png) |

## Features (Phases 1–4)

- **Lighting, 3D Mouse Aiming & Floor Reticle**: Lit 3D courtyard with cursor raycast tracking on the strike plane, scaled tool-radius floor reticle, and **Left-Click** (or `Space`) strikes.
- **3-Tier Tool Progression & Armory Shop** (`Tab` or Shop button, persisted in `user://save.cfg`):
  - `[1]` **Iron Rod** *(Free Starter)* — `1` damage, narrow `0.35 m` hitbox, fast whack.
  - `[2]` **Mallet** *(`250 pts`)* — `3` damage, wide `0.95 m` hitbox, strong knockback.
  - `[3]` **Electric Saw** *(`1,000 pts`)* — `5` damage, wide `1.15 m` spinning blade; hold Left-Click and sweep for continuous slicing ticks + saw sparks.
- **Multi-Hit Dry Fruits, Crack Overlays & VFX**:
  - **Peanut** (`1 HP`, `+10 pts`)
  - **Almond** (`2 HP`, `+25 pts`, `1` kernel burst)
  - **Brazil Nut** (`3 HP`, `+45 pts`, `3` kernel bursts)
  - **Coconut** (`5 HP`, `+100 pts`, `5` kernel bursts)
  - Non-lethal hits display procedural shell fracture overlays, squash pulses, `HitPlume` dust bursts, and `GPUParticles3D` `CrackParticles` shell fragments.
- **Kernel Blast Chain Reactions & Shockwaves**:
  - Shattering medium/hard nuts spawns an expanding `ShockwaveRing` and fires pressurized `KernelProjectile` shots that crack neighboring nuts and detonate **Red Chillies** safely for `+50` bonus points.
- **Golden Cardamom & Masala Fever**:
  - Cracking a rare glowing **Golden Cardamom** (`1 HP`, `+150 pts`) triggers `5 s` of **Masala Fever** (`0.55×` slow-motion, heightened bounce, rapid nut volleys, and golden HUD vignette).
- **Red Chilli Hazard**:
  - Direct floor hits on a **Red Chilli** deal `25` HP damage, reset your combo, stun the tool briefly, and trigger a red damage flash + camera shake (`Game Over` at `0 HP`).
- **Progressive Ballistic Spawner, Popups & Procedural SFX**:
  - Ramping 1–3 fruit volleys, floating score/crack popups (`FloatingPopup`), rolling `x5` combo multiplier, and procedural `AudioStreamWAV` sound effects (`SoundFX`).

## Controls

- **Mouse Move**: Aim tool and floor reticle in 3D
- **Left-Click / `Space`**: Swing weapon (or hold with **Electric Saw**)
- **`1` / `2` / `3` or Bottom Bar**: Equip unlocked tools
- **`Tab` / `Esc`**: Open or close Armory & Shop
- **`R`**: Play Again after Game Over

## Running the Project

1. Open the project in **Godot 4.7+** (`project.godot`).
2. Press **F5** (or run `node_3d.tscn`) to play.
3. For headless verification:
   ```bash
   godot --headless --quit-after 3
   ```

## Project Structure

- [node_3d.tscn](node_3d.tscn) — Main 3D arena, lighting, tools, HUD, and Game Over panel
- [scripts/game_manager.gd](scripts/game_manager.gd) — Persistent economy, score, tool unlocks, and `user://save.cfg`
- [scripts/sound_fx.gd](scripts/sound_fx.gd) — Procedural `AudioStreamWAV` sound effects manager
- [scripts/tool_controller.gd](scripts/tool_controller.gd) — 3D mouse aiming, floor reticle, tool switching, hit detection, combo & Masala Fever
- [scripts/tool_data.gd](scripts/tool_data.gd) & [resources/tools/](resources/tools/) — Tool stats and `.tres` configs
- [scripts/fruit_spawner.gd](scripts/fruit_spawner.gd) — Progressive omnidirectional 1–3 fruit volley launcher
- [scripts/dry_fruit.gd](scripts/dry_fruit.gd) & [scripts/dry_fruit_data.gd](scripts/dry_fruit_data.gd) — Multi-hit dry fruit, procedural crack overlay, shockwaves, and hazards
- [scripts/kernel_projectile.gd](scripts/kernel_projectile.gd) — Homing/ballistic Kernel Blast chain-reaction projectile
- [scripts/floating_popup.gd](scripts/floating_popup.gd), [scripts/crack_particles.gd](scripts/crack_particles.gd), [scripts/shockwave_ring.gd](scripts/shockwave_ring.gd), [scripts/hit_plume.gd](scripts/hit_plume.gd) — Popups and VFX
- [ui/shop_menu.tscn](ui/shop_menu.tscn) & [scripts/shop_menu.gd](scripts/shop_menu.gd) — Armory & Shop UI with Reset Save
- [GAME_PLAN.md](GAME_PLAN.md) & [DEVELOPMENT_PHASES.md](DEVELOPMENT_PHASES.md) — Design doc and phased roadmap
