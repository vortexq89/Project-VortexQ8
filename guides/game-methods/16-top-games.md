# Top games at a glance: engine, supported ways in, community tools, protection

This chapter is a map, as of 2026. For each popular game it gives the engine (which tells you which chapter of this guide applies), the ways in that the publisher supports, the main community tools, and what protects online play. Protection and policies change often, so check the current state before relying on a row.

"Supported" means the publisher provides or approves it. "Community" means widely used tools that the publisher does not provide. In online modes, community tools that touch the client are against the rules unless the row says otherwise.

## Sandbox and creation games

| Game | Engine and code | Supported ways in | Community tools | Online protection |
|---|---|---|---|---|
| Minecraft: Java Edition | Java | Data packs, resource packs, commands, server software | Fabric, NeoForge, Paper plugins, Mineflayer bots, Baritone. See the Minecraft pack | None in the client. Servers run their own anti-cheat plugins |
| Minecraft: Bedrock Edition | C++ | Add-ons, behaviour packs, the JavaScript Script API | Bedrock add-on tooling. See the Minecraft pack | Server-side checks |
| Roblox | Own engine, Luau scripts | Roblox Studio, Luau, Open Cloud web API. See the Roblox pack | Developer tooling such as Rojo | Hyperion anti-tamper on the client, server authority in each experience |
| Fortnite | Unreal Engine 5 | Creative mode, Unreal Editor for Fortnite with the Verse language | None for the client | Easy Anti-Cheat and BattlEye, kernel level |
| Terraria | .NET (XNA, FNA) | tModLoader is distributed on Steam with the publisher's approval | tModLoader mods. See the "more games" pack | Server-side plugins (TShock) |
| Stardew Valley | .NET (MonoGame) | Content packs | SMAPI. See the "more games" pack | None |
| Factorio | Own C++ engine | A complete Lua modding API and mod portal | Official API covers almost everything | Deterministic lockstep: every client checks every other |
| Garry's Mod | Source | Lua scripting is the game | Workshop add-ons | Server-side |
| RimWorld, Cities: Skylines, Kerbal Space Program | Unity (Mono) | Official mod support | Harmony patches. See the Unity chapter | None |
| Valheim, Lethal Company | Unity (Mono) | None official | BepInEx | Peer hosted, little checking |
| Satisfactory, Palworld | Unreal Engine 5 | Limited | Satisfactory Mod Loader, UE4SS. See the Unreal chapter | Little |

## Shooters and competitive games

| Game | Engine and code | Supported ways in | Community tools | Online protection |
|---|---|---|---|---|
| Counter-Strike 2 | Source 2 | Workshop maps, Game State Integration, demo files, server plugins | Metamod:Source, CounterStrikeSharp, Source 2 Viewer. See the "more games" pack | VAC and VAC Live. Third-party match platforms add kernel anti-cheat |
| Dota 2 | Source 2 | Custom games (Lua and Panorama), bot scripting, Game State Integration, web API | Replay parsers | VAC |
| Valorant | Unreal Engine (version 5 since 2025) | Riot's web API for match data | None for the client | Vanguard, kernel level, starts at boot |
| League of Legends | Own engine | Riot web API, the local client API, the Live Client Data API | Overlays built on those APIs | Vanguard since 2024 |
| Apex Legends | Modified Source | None | None for the client | Easy Anti-Cheat |
| Call of Duty | IW engine | None | None for the client | Ricochet, kernel level. Recent titles require Secure Boot and a TPM |
| Overwatch 2 | Own engine | Workshop scripting for custom games | Workshop code sharing | Blizzard's own, server and client |
| Rainbow Six Siege, PUBG, Escape from Tarkov, Destiny 2 | AnvilNext, Unreal Engine 4, Unity, Tiger | Destiny 2 has the Bungie.net web API | None for the client | BattlEye, plus the studio's own systems |
| Rust | Unity (IL2CPP) | Server modding | Oxide (uMod) and Carbon server plugins in C# | Easy Anti-Cheat |
| Rocket League | Unreal Engine 3 | Replay files, Workshop maps | BakkesMod was the standard training and plugin platform until 2026 | Easy Anti-Cheat since April 2026 |
| StarCraft II | Own engine | An official machine-learning and bot API, the map editor | Bot ladders and research agents | Blizzard's own |

## Online role-playing games

| Game | Engine and code | Supported ways in | Community tools | Online protection |
|---|---|---|---|---|
| World of Warcraft | Own engine, Lua 5.1 interface | A large Lua add-on API with secure-execution limits. See the World of Warcraft pack | Add-on libraries. Unlockers exist and are banned | Warden, with checks delivered from the server, plus server analysis |
| Final Fantasy XIV | Own engine | None. Third-party tools are officially prohibited | Dalamud plugins, parsers. See the "more games" pack | Server-side, reports |
| The Elder Scrolls Online | Own engine | Lua add-on API | Add-on managers | Server authority |
| Guild Wars 2 | Own engine | Web API, MumbleLink position data | Overlays and meters that the studio tolerates within published limits | Server authority |
| Old School RuneScape | Java and C++ clients | Approved third-party clients | RuneLite and its plugin hub | Server-side bot detection |
| EVE Online | Own engine with Python | ESI web API with single sign-on. See the "more games" pack | Market, fitting and mapping tools on ESI | Server authority |
| Path of Exile | Own engine | OAuth web API, item filter files | Trade and build tools | Server authority |
| Genshin Impact and similar | Unity (IL2CPP) | None | None for the client | Kernel driver |

## Single-player and co-operative games

| Game | Engine and code | Supported ways in | Community tools |
|---|---|---|---|
| Skyrim, Fallout 4, Starfield | Creation Engine | Creation Kit, Papyrus scripts, plugin files | Script extenders (SKSE, F4SE, SFSE) with the Address Library, xEdit |
| Grand Theft Auto V | RAGE | Rockstar Editor. FiveM multiplayer scripting in Lua, JavaScript and C# has been part of Rockstar since 2023 | Script Hook V, ScriptHookVDotNet, OpenIV for single-player. GTA Online has BattlEye since 2024 and forbids mods |
| Red Dead Redemption 2 | RAGE | None | Script Hook RDR2, RedM |
| Cyberpunk 2077 | REDengine 4 | REDmod | redscript, Cyber Engine Tweaks (Lua), RED4ext, WolvenKit. See the "more games" pack |
| The Witcher 3 | REDengine 3 | REDkit, WitcherScript | Script merger tools |
| Baldur's Gate 3 | Larian's Divinity engine | Official mod toolkit and in-game mod manager | Script Extender (Lua) |
| Elden Ring, Dark Souls | FromSoftware's engine | None | Mod Engine 2, Smithbox. Online play uses Easy Anti-Cheat, so modded play is offline |
| Monster Hunter, Resident Evil | RE Engine | None | REFramework with Lua scripting |
| Hogwarts Legacy | Unreal Engine 4 | Official mod support with a creator kit since 2025 | UE4SS, pak mods |
| The Sims 4 | Own engine with Python | Script mods in Python and package files are tolerated and widely used | Sims 4 Studio |
| Civilization, Paradox strategy games | Own engines | XML, SQL, Lua and script files, Workshop | Official support covers most needs |

## Classic console games

| Game | Platform | Ways in |
|---|---|---|
| Pokémon (Game Boy to DS) | Game Boy, GBA, DS | Complete disassembly and decompilation projects, emulator Lua scripting, randomisers |
| Super Mario 64, Ocarina of Time, Majora's Mask and others | Nintendo 64 | Matching decompilations, from which native ports were built |
| Arcade games | Arcade boards | MAME with its debugger and Lua scripting |

See "Data files, saves and emulators" and the games pack.

## Platform services

| Service | What it offers |
|---|---|
| Steam | Steamworks web API (profiles, inventories, achievements, Workshop), Steam Input. ArchiSteamFarm automates card drops and account chores. See the "more games" pack |
| Discord | Rich presence and bot APIs often used for game companions |
| Twitch | Drops and extension APIs that games connect to |

## Reading the table

- A supported scripting or add-on API is always the first choice. It is stable, documented in this library for several of these games, and safe.
- The engine column tells you the method: Unity, Unreal, Java and Source 2 games each have a standard set of tools, described in their chapters.
- A kernel-level protection row means: do not experiment on that game's client at all.
- No protection listed does not mean no rules. Check the game's terms for online play.
