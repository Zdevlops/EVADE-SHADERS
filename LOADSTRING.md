# Loadstring

Short one-liner:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Zdevlops/EVADE-SHADERS/main/evade-shaders.lua"))()
```

Paste it into your executor and run. Press **RightShift** to show or hide the window.

## With a cache buster

If you just updated the script and the executor still serves the old copy:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Zdevlops/EVADE-SHADERS/main/evade-shaders.lua?v=" .. os.time()))()
```

## Plain URL

```
https://raw.githubusercontent.com/Zdevlops/EVADE-SHADERS/main/evade-shaders.lua
```
