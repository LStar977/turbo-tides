# Turbo Tides

A beach racing game on Roblox, live at https://www.roblox.com/games/104029400096504/Turbo-Tides

Race seven beach vehicles along Coral Coast with up to 8 players, and computer racers fill the empty places. Over the pier, through the cave, round the lighthouse and off the dune jump. There are power-up races, air tricks, a garage with paint, and sunset and night versions of the track.

## What's here

- `src/`: the game's Luau code. The folders mirror the Roblox services (ReplicatedStorage, ServerScriptService, StarterPlayer)
- `tools/`: Node scripts that build the track, terrain and vehicles in Roblox Studio and push the code into it, through Studio's MCP server. Test drives are in `tools/playtest/`
- `studio/`: Luau run inside Studio to build parts of the map
- `art/`: vehicle, prop and interface art (made with GPT Image) and the cuts used in the game
- `trailer/`: the scripts for filming the trailer (the filmed frames aren't kept here)
- `screenshots/`: pictures from testing
- `PUBLISHING.md`: the Roblox settings and the store description

The place itself (meshes, models, terrain) lives on Roblox. This repository holds the code and the tools that built it.
