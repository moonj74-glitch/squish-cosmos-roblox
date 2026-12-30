# Squish Cosmos for Roblox: all eight orbits

It brings the 55 lessons of the web version (December 29, 2026) into Roblox: slides with pictures, labs, questions, 46 three-dimensional experiments, stardust and Squishlings. The web version was only read, never changed. The tools expect a copy of it in a folder named `web`.

## Open it
`output/Squish Cosmos - Roblox Eight Orbits.rbxlx` in Roblox Studio, then **Test > Play**. Output should say `OrbitCoreTests: 5405 passed, 0 failed`.

## Build it
1. `node --expose-internals tools/benches-to-luau.js` turns the web version's 46 experiments into Luau.
2. `node tools/build.js` writes the place file.
3. `node tools/check.js` checks the file's structure (it does not run Luau).

`inputs/` holds the web version's labs and pictures (`tools/extract-web.js`, `tools/record-pictures.js`); lessons come from `web/tools/v7-content.json`. Files under `src/ServerStorage/generated`, `OrbitBenches.lua` and `OrbitBenchGoals.lua` are generated: change the tools, not those files.

## Source
| File | Job |
|---|---|
| `src/ServerStorage/OrbitCore.lua` | The rules: stages, checking, feedback, stardust, rate limit |
| `src/ServerScriptService/OrbitServer.server.lua` | Builds the eight orbits, handles players |
| `src/ServerScriptService/OrbitCoreTests.server.lua` | Self-test, runs only in Studio |
| `src/StarterPlayerScripts/OrbitClient.client.lua` | Screens, map, lessons, experiments |
| `src/ReplicatedStorage/OrbitPicture.lua` | Draws the slide pictures |
| `src/ReplicatedStorage/OrbitBenchKit.lua` | Shapes and helpers for the experiments |

## Throwaway test copies (written to `run/`)
- `node tools/sweep.js`: tours every orbit, dial and picture by itself.
- `node tools/gallery.js`: press N for the next experiment.
- `node tools/pair.js`: open it, choose **Server & Clients** with 2 players. Two robot players play whole orbits, send forged requests, respawn and leave. Close other Studio windows first; each needs 2 to 3 GB of memory.

## Rules it keeps
- The server decides everything. Answers stay on the server; the player only gets feedback on their own pick.
- No saving, web requests, purchases, trading, chat features or outside assets. Progress lasts for one visit, and the welcome screen says so.
- All orbits are open from the start.

## Not brought over from the web version
Eggs and creatures to hatch, bosses and orbit locks, missions, sound, spoken picture descriptions, and web links of the sources (their titles are shown).

## Before it can go public (Jason only)
Experience settings, the age questionnaire, privacy and permissions, then publishing.
