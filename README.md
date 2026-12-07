# ASTRALIS — Beyond the Horizon

Independent Windows game repository. Godot 4.7.2, Forward+, GDScript.

## 0.1.0 — Awakening
The first client foundation includes a cinematic splash, local profile and persistent UID, bilingual entry and settings screens, window mode and FPS limit. No online account backend or playable world yet.

## Build and delivery
GitHub Actions uses official Godot binaries and Windows export templates, tests the source scene and exported player, and publishes game files to the `game-current` release only after successful checks. The SHA-256 manifest is uploaded last. The ASTRALIS launcher (0.4.2+) downloads this channel independently of launcher updates.

Launcher repository: https://github.com/IstikFramer/ASTRALIS

First migrated from the successfully tested Godot source commit `bf392cc15d1449fd426e3f168776bc05f6130b99`. Real GPU rendering and visual quality still require a physical PC test.
