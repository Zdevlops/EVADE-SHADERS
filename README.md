# Evade Shaders

Client-side color grading and post FX for Evade. Visual only — it does not
touch gameplay, characters, or anti-cheat.

## Load

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Zdevlops/EVADE-SHADERS/main/evade-shaders.lua"))()
```

Toggle the window with **RightShift**.

## What it does

A 640 × 400 in-game window that auto-scales to the viewport, so it reads the
same on a phone and on a PC.

**Shaders** — six shader templates. Each one is a thumbnail of the same
street scene graded for that look. Tap a card to apply it.

| Template | Look |
| --- | --- |
| Joevan HD | warm cinematic |
| Pink Circus | magenta dream |
| Sunset Amber | golden hour |
| Tokyo Dusk | violet haze |
| Aurora Night | cool teal |
| Neon Green | hyper vivid |

**Tools** — every setting, in two columns.

- Blending: bloom intensity, bloom size, contrast, fade speed
- Warmth: color temperature
- Lighting: brightness, saturation, sun rays, ray spread
- Atmosphere: fog density, haze, glare
- Motion: speed FOV motion, camera FOV
- Modules: bloom, sun rays, atmosphere on/off
- Remove / restore puts the original lighting values back

## Files

```
evade-shaders.lua     the script
preview/              interactive HTML preview + rendered images
test/                 Roblox mock and interaction tests
```

## Preview

`preview/preview.html` is a browser mock of the in-game window. Open it
directly, or add `?view=tools` to start on the Tools page.

## Tests

The script is executed against a mock Roblox environment, so runtime errors
are caught outside the game.

```sh
cd test
lua5.4 run.lua ../evade-shaders.lua        # does it load and run
lua5.4 interact.lua ../evade-shaders.lua   # tabs, presets, sliders, restore
```

Both must print `RUN OK` / `0 failed`.

## Notes

- Effects are reused when the map already has them, and created when it does
  not. The original values are snapshotted so restore works.
- `Atmosphere` has no `Enabled` property, so the module toggle drives
  `Density` instead.
- Everything is client-side and local to your client.
