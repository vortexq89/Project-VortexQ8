# How game tools work: the methods, at reverse engineering level

An original guide to how trainers, mod loaders, overlays, bots, script extenders and "unlockers" work, written for the Knowledge Library of Uncensored Local AI. It explains the general methods that the open documentation in the other packs assumes you already know.

By VortexQ8. License: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Share and adapt it freely, with credit.

The ready-to-use pack is [`game-methods.md`](../../game-methods.md) in the folder above. `build_packs.py` builds it from the numbered files here.

## Chapters

1. The five approaches: screen and input, outside memory reading, code inside the process, the network protocol, official interfaces
2. Mapping a game client: engine, protection, names, the frame loop, the managers
3. Finding and reading game state in memory: scans, structures, pointer paths, object lists, world to screen
4. Signatures and offsets that survive updates
5. Running your own code inside a game process: loading, the main thread, calling game functions
6. Hooking functions: inline, virtual table, import table, breakpoint and mid-function hooks, drawing and input
7. Embedded script engines and what "unlocking" means
8. Unity games: Mono and IL2CPP
9. Unreal Engine games: names, objects and reflection
10. Java games and Android apps
11. Reverse engineering a game's network protocol
12. Designing an automation: perception, decision, action, navigation
13. How games detect tools
14. Data files, saves and emulators
15. Practice lab: every step on a program you compile yourself (sources in [`lab`](lab))
16. Top games at a glance: engine, supported ways in, community tools, protection
17. Other engines in short
18. Glossary

## What it leaves out

The guide teaches methods and how protection works. It gives no addresses or steps for a particular online game and nothing on hiding tools from a game's protection. The practice lab runs on a program you compile yourself.
