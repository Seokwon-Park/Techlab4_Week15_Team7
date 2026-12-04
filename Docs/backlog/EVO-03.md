---
id: EVO-03
title: Evolution Reveal Sequence Framework and 9 Feature Cinematics
status: In Progress
assignee: 김종곤
branch: feature/evo-03
area: EVO
depends_on: [EVO-02]
created: 2026-12-04
---

# EVO-03 - Evolution Reveal Sequence Framework and 9 Feature Cinematics

## Scope & Completion Criteria

From Planning Doc Sections 12, 17.3 (Role B, with C for hidden-path camera targets and D for unlock banner). Rules in [Evolution](../design/Evolution.md).

- Finalize the common boss-defeat evolution director (`jrpg_evolution_director.lua`):
  1. Boss defeat slow-motion -> 2. Freeze -> 3. Unlock notice banner (`jrpg_present.lua` / `JRPG_Notice.widget`) -> 4. Feature reveal (`3-5s`) -> 5. Result screen -> 6. Return to field -> 7. Camera pan to newly opened hidden path.
  - Support `Tab` skip at any point without leaving camera or evolution state corrupted.
- Implement all 9 per-feature reveal effects (Texture sweep, 3D ortho-to-perspective tilt, Audio activation, Static mesh swap, Animation wake-up, Blackout -> Lights on, Sun sweep casting shadows, Particle burst, Heightfield terrain rise) plus ending world panorama camera.

Done when all 9 boss reveals play end-to-end, sync with `UI.ApplyUIEvolution(stage)`, and cleanly handle `Tab` skips.
