# AFTERLIGHT: FIVE RUNS

**AFTERLIGHT** is a mobile-first, cinematic 3D driving story set in Greyhaven, a coastal city cut off by a storm. You are the courier who still knows the roads. Five runs stand between a dark city and the people waiting beyond it.

## First playable chapter: First Light

The first chapter is a complete playable route through a procedurally dressed dusk city. Drive through three signal gates, restore the emergency relay chain, and reach the southern exit while Mara at Control guides you over a crackling radio.

### In this build
- Godot 4.7.2 stable, GDScript, Compatibility renderer.
- Physics-driven sedan with suspension forces, acceleration, braking, steering, collision response and body-condition feedback.
- Landscape Android layout with touch controls and keyboard controls.
- Procedural dusk panorama, seeded low-poly skyline, instanced lit windows, waterfront, lighthouse beacon, street lamps, road grain and signal gates.
- Five selectable quality presets, with Ultra as the default.
- A 30 FPS cap and 1280×720 internal render target intended for Mali-G52-class hardware.
- Original generated engine loop and a five-line, multi-voice radio cast with subtitle captions. Voice performances are synthesized offline with eSpeak during the build; they are not human recordings.
- Real KTX1 RGBA8 atlas with 10 mip levels generated from a 512×512 source image.

## The five-run campaign

1. **First Light** — reconnect the three city relays and discover that Greyhaven's old lighthouse beacon is still answering.
2. **Night Shift** — carry replacement power cells along the waterfront to Breakwater House, where the shelter is running on its last backup battery.
3. **Dead Signal** — climb the mountain service road and bring a stranded relay crew back into contact with the coast.
4. **Crosswind** — guide a supply convoy across the exposed causeway using the beacon chain as its moving reference point.
5. **Last Run** — reach the lighthouse before sunrise and complete the network your city quietly abandoned years ago.

The repository currently implements **First Light** as the playable vertical slice. The remaining chapters are the authored campaign plan, not falsely advertised as playable content yet.

## Build and test

The GitHub Actions workflow:
1. Generates original textures, the sky panorama, engine audio and radio dialogue.
2. Imports and parses the Godot project, then runs a short headless runtime smoke test.
3. Exports an ARM64 Android debug APK.
4. Boots an Android emulator on a GitHub-hosted virtual machine, installs the APK, launches the game, checks that the process stays alive, captures a screenshot and uploads the test log.
5. Uploads the APK as a workflow artifact.

After the workflow completes successfully, download **Afterlight-Android-debug.apk** from the workflow run's Artifacts section. The APK is an unsigned-for-distribution debug build and is suitable for local testing, not store release.

Engine: Godot 4.7.2 stable. Android target: ARM64, platform 35, Java 17.

## Controls

- W / Up: accelerate
- S / Down: brake
- A / Left: steer left
- D / Right: steer right
- Android: use the on-screen driving buttons

## Device target and honest limits

The project is configured for a 1280×720 internal render at Ultra, Compatibility rendering, selective sun shadows, modest glow and distance fog, static environment geometry, and instanced window lights. The frame limiter targets 30 FPS. This is a design target, **not a measured guarantee** for a Galaxy Tab A8: a GitHub emulator cannot reproduce the Tab A8's T618 CPU, Mali-G52 GPU, thermal state or Android memory pressure. A real-device run is still required before claiming a sustained 30 FPS.

See docs/graphics_and_performance.md and docs/story_outline.md.
