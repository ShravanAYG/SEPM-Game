# Beeja Blaster

A 3D arcade nut-smashing game built in **Godot 4.7** (`Forward Plus`, `Jolt Physics`). Track airborne dry fruits with your mouse cursor, left-click to smash them for combo points, and avoid hitting **Red Chillies**!

## Screenshots

| Mallet Smash | Bloody Bat & Combos |
| :---: | :---: |
| ![Mallet Gameplay](docs/screenshots/gameplay_mallet.png) | ![Bloody Bat Gameplay](docs/screenshots/gameplay_bat.png) |

## Features

- **3D Mouse Aiming & Click-to-Smash**: Move your mouse to aim across the 3D strike plane and **Left-Click** (or press `Space`) to swing.
- **3 Switchable Weapons** (`1`, `2`, `3` or click the bottom HUD bar):
  - `[1]` **Iron Rod** — `1` damage, fast swing, narrow `0.55 m` hitbox.
  - `[2]` **Mallet** — `3` damage, balanced swing, `0.92 m` hitbox.
  - `[3]` **Bloody Bat** — `5` damage, heavy knockback, wide `1.05 m` hitbox.
- **Multi-Hit Dry Fruits & Colored Hit Plumes**:
  - **Peanut** (`1 HP`, `+10 pts`) — tan plume
  - **Almond** (`2 HP`, `+25 pts`) — amber-brown plume
  - **Brazil Nut** (`3 HP`, `+45 pts`) — toasted brown plume
  - **Coconut** (`5 HP`, `+100 pts`) — deep brown plume
  - Every hit spawns a `HitPlume` particle burst tinted to that nut's color.
- **Red Chilli Hazard**:
  - Striking a **Red Chilli** deals `25` HP damage, resets your combo, triggers a red screen flash and camera shake, and ends the run at `0 HP` (`Play Again` / `R` to restart).
- **Omnidirectional Ballistic Spawner**: Launches dry fruits and chillies from multiple perimeter angles across the arena.

## Controls

- **Mouse Move**: Aim weapon in 3D
- **Left-Click / `Space`**: Swing weapon
- **`1` / `2` / `3`**: Switch between Iron Rod, Mallet, and Bloody Bat
- **`R`**: Restart after Game Over

## Running the Project

1. Open the project in **Godot 4.7+** (`project.godot`).
2. Press **F5** (or run `node_3d.tscn`) to play.
3. For headless verification:
   ```bash
   godot --headless --quit-after 3
   ```

## Project Structure

- [node_3d.tscn](node_3d.tscn) — Main 3D arena, lighting, weapons, and HUD
- [hammer_controller.gd](hammer_controller.gd) — 3D mouse aiming, tool switching, hit detection, combo & HP system
- [scripts/fruit_spawner.gd](scripts/fruit_spawner.gd) — Weighted omnidirectional ballistic spawner
- [scripts/dry_fruit.gd](scripts/dry_fruit.gd) & [scripts/dry_fruit_data.gd](scripts/dry_fruit_data.gd) — Shared multi-hit dry fruit / hazard behavior and data resource
- [scripts/hit_plume.gd](scripts/hit_plume.gd) — Color-matched `CPUParticles3D` hit plume VFX
- [resources/dry_fruits/](resources/dry_fruits/) — `.tres` configs for Peanut, Almond, Brazil Nut, Coconut, and Red Chilli
- [GAME_PLAN.md](GAME_PLAN.md) & [DEVELOPMENT_PHASES.md](DEVELOPMENT_PHASES.md) — Design doc and phased roadmap
