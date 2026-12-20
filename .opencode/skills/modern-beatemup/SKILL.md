---
name: modern-beatemup
description: >
  Build and polish a modern 2D beat'em up in Godot 4 with arcade identity: readable combat,
  fluid state-based animation, responsive controls, impactful hit feedback, layered parallax
  stages, distinct enemies/bosses, and stable 60/120 FPS on Windows and web. Use when working
  on Sombra del Eclipse or similar side-scrolling brawlers, especially for sprites, scenarios,
  animation transitions, combat feel, enemy/boss behavior, HUD/presentation, or performance.
---

# Modern Beat'em Up

## Use this first
- Read `AGENTS.md` and `PROGRESO.md` before changing code.
- Consult related skills before each block: `game-feel`, `game-visuals`, `create-game-assets`,
  `performance-optimization`, `godot-animation`, `godot-shaders`, `game-ai`, `audio-design`,
  `level-design`, `game-ui-ux`, `shader-programming`.
- Prefer concrete, verifiable changes. Do not count tests/builds as dev iterations.

## Pillars
1. **Combat clarity**: every attack has anticipation, active, recovery; hits are readable.
2. **Fluid motion**: no snapped poses; use easing, squash/stretch, follow-through, landing recovery.
3. **Arcade responsiveness**: input buffer/cancel windows feel fair; movement speed independent of FPS.
4. **Modern presentation**: layered parallax, depth fog/light, animated props, distinct stage identity.
5. **Performance**: 120 FPS capable, 60 FPS stable modest/web; adaptive quality, low 1% low spikes.

## Workflow per iteration
1. Identify one concrete visual/gameplay/perf problem.
2. Implement smallest real fix (code/art/animation/shader/audio/data).
3. Validate with headless test/regression/benchmark/capture.
4. Record result in PROGRESO checkpoint; revert if regression.
5. Continue immediately to next iteration.

## Combat/animation checklist
- Idle breathe, walk bob/lean, jump stretch, land squash.
- Attack anticipation before hit, impact freeze/shake scaled by tier, recovery pose.
- Hit flash, knockback, hurt stagger, invuln readability.
- Boss tells are unmistakable; phase changes visible and audible.

## Visual checklist
- Foreground/mid/background parallax layers.
- Stage-specific palette, atmosphere, props, ground material.
- Modern lighting: rim/ambient contrast, soft shadows, controlled bloom-like highlights (cheap).
- HUD readable at gameplay speed; menus consistent.

## Performance checklist
- Fixed gameplay timestep; render interpolation.
- Cull offscreen draw work; cap particles/visuals/sounds.
- Avoid per-frame allocations in hot paths.
- Gate expensive effects by quality profile (Bajo/Medio/Alto/Auto).
- Profile Windows and web; compare 1% low and p95/p99.

## Do not
- Do not rewrite from scratch.
- Do not add heavy effects without budget.
- Do not claim tests not run.
- Do not interfere with other PC processes.
