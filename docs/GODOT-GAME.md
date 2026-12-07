# ASTRALIS 0.1.0 — Awakening (Godot)
Game repository: IstikFramer/ASTRALIS-Game, branch main. Unity and Flax source remain preserved in their respective branches; no native engine compilation for this edition.

Godot 4.7.2 stable (standard, GDScript), Forward+, Windows Direct3D 12. The game has its own splash, animated original abstract shader background, localized sign-in/profile screens, persistent local UID and name, menu, language, fullscreen and FPS settings. No world, models, real backend, passwords or multiplayer yet. Profiles are stored in the user's application data, not the versioned game install folder. Valid legacy Flax profiles are imported from LocalAppData on first launch.

The launcher handoff remains ASTRALIS.exe -astralis-lang ru/en. The existing game channel expects a game-manifest.json plus SHA256-named files. CI checks the source scene, exports Windows, runs a headless packaged-player test of navigation, profile creation/validation/editing, language and FPS settings, and produces delivery artifacts. Actual Direct3D rendering, fonts, mouse/keyboard, fullscreen, GPU utilization and visuals require a PC test; headless testing is not a GPU benchmark.

Public delivery is separate from build artifacts. CI publishes the game-current release in this dedicated repository only after automated tests pass; do not overwrite launcher releases. The current launcher stays 0.4.2.
Future world and Blender assets will use Godot's 3D renderer; native modules only when profiling justifies them.
