# pixel-rpg (working title)

A procedural pixel-art action RPG for Android, built with Godot 4 (GDScript), with
community-created outfits, weapons, monsters and (eventually) stories.

**Status:** prototype. Two-thumb controls, shield and weight-based momentum combat in a
procedural dungeon, with a live tuning panel.

- Product direction and decisions: [`docs/vision.md`](docs/vision.md)
- History, workflow and open items: [`docs/context.md`](docs/context.md)
- Instructions for AI coding agents: [`CLAUDE.md`](CLAUDE.md)
- The previous libGDX (Kotlin) version is preserved on `main` branch.

## Build and test (no editor needed)

```
godot --headless --path . --import
godot --headless --path . -s res://test/run_tests.gd
godot --headless --path . --quit-after 900 -- --smoke
godot --headless --path . --export-release "Android" build/pixel-rpg.apk
```

## License

Source-available under the PolyForm Strict License 1.0.0. See
[`LICENSE.md`](LICENSE.md). This is not an open source license; commercial
rights are reserved.
