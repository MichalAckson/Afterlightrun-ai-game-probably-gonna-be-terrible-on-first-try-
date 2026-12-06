# Graphics and performance

## Target

The visual target is a polished, late-generation-console-inspired presentation rather than photorealism. The key art direction is strong silhouettes, warm city windows, blue dusk, a readable road, a waterfront horizon and a lighthouse beacon that gives the player a destination.

The project sets a **30 FPS cap** and uses a 1280×720 internal viewport in landscape. Ultra is the default preset and runs at 100% of that internal target. This is a target configuration, not proof of 30 FPS on every phone or tablet.

## Hardware profile

The intended baseline is the Galaxy Tab A8-class device described for this project: Unisoc T618, Mali-G52 MP2, Android 14 and 4 GB RAM. The emulator job verifies that the ARM64 APK installs and launches. It does not emulate this tablet's GPU or thermal behaviour.

## Rendering choices

- Godot 4.7.2 Compatibility renderer for broad GLES compatibility.
- Static geometry for roads, buildings, poles, trees and the lighthouse.
- Seeded procedural building placement keeps scene generation deterministic.
- Hundreds of warm window lights are combined into one MultiMeshInstance3D rather than separate nodes.
- One generated panorama supplies the dusk sky; a small road-grain texture gives the tarmac surface material detail.
- Selective shadow casting on landmark buildings; sun shadow distance is capped.
- Glow and fog are restricted to High/Ultra; no SSAO, SSR, volumetric fog or full-scene dynamic shadow stack.
- Four suspension ray queries at the 60 Hz physics rate; collision shapes remain simple boxes.

## Quality presets

| Preset | 3D render scale | Glow | Fog | Directional shadows |
|---|---:|---|---|---|
| Very Low | 65% | Off | Off | Off |
| Low | 75% | Off | Off | Off |
| Medium | 85% | Off | On | Off |
| High | 95% | On | On | On |
| Ultra | 100% | On | On | On |

## Profiling checklist

On the actual Tab A8, measure a repeatable route after a cold launch and again after several minutes:
1. Run First Light from the opening panel through all three gates.
2. Record average FPS, 1% lows if available, memory use and device temperature.
3. Repeat with Ultra, then High. Keep the same route, camera and screen brightness.
4. If Ultra dips below target, first reduce shadow distance or use High; do not lower the internal resolution before checking CPU frame time and shadow cost.

A GitHub-hosted Android emulator is useful for install, launch, orientation, touch and crash smoke tests, but its virtual GPU results must not be presented as Mali-G52 benchmarks.
