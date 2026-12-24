# Other engines in short

Unity, Unreal Engine and Java have their own chapters. This one gives the starting points for the other engines you will meet.

## Source and Source 2 (Valve)

- Each library exports `CreateInterface`. The game asks it for interfaces by name (`"Source2Client002"`, `"VEngineClient"`), and so can you. An interface is a C++ object with a virtual table, so "call function N of interface X" is the basic operation.
- Source 2 has a schema system that describes classes and field offsets at run time, similar in spirit to Unreal's reflection. Dumping it yields current offsets after every update.
- Entities live in an entity system and refer to each other by handles (an index plus a serial number), never by raw pointers.
- Console variables and commands are registered objects that you can enumerate.
- Files: VPK archives. Source 2 Viewer opens models, maps, materials and compiled resources. See the "more games" pack.
- Scripting: VScript (Squirrel, Lua or JavaScript depending on the game), Panorama for interfaces in Dota 2 and Counter-Strike 2. Server plugins load through Metamod:Source.

## Creation Engine (Bethesda)

- Everything is a "form" with an id, stored in plugin files (`.esm`, `.esp`, `.esl`). xEdit shows and edits them.
- Papyrus is the official script language. Compiled scripts (`.pex`) decompile well.
- Script extenders (SKSE, F4SE, SFSE) load native plugins and add Papyrus functions. The Address Library maps stable ids to function addresses for each game version, so native plugins survive updates.

## RE Engine (Capcom)

- The engine has a managed type system with full reflection data (the type database). REFramework reads it, which is why one tool supports every RE Engine game.
- REFramework exposes it to Lua: `sdk.find_type_definition("app.PlayerManager")`, `sdk.get_managed_singleton(...)`, `sdk.hook(method, pre, post)`.

## REDengine 4 (Cyberpunk 2077)

- A run-time type system describes every class and scripted function.
- redscript compiles new or replaced script functions into the game's script blob. Cyber Engine Tweaks adds a Lua console over the same type system. RED4ext loads native plugins. WolvenKit edits the archives.

## RAGE (Rockstar)

- Game scripts run in a small virtual machine and call "natives" identified by 64-bit hashes. The community keeps a database mapping hashes to names and parameters.
- Script Hook V lets a native plugin call natives from its own script thread, which makes single-player modding straightforward. FiveM exposes the same natives to Lua, JavaScript and C#.
- Files: RPF archives, opened with OpenIV or CodeWalker.

## Godot

- A project is packed into a `.pck` file, sometimes appended to the executable. GDScript is stored as bytecode or text. GDRE Tools recovers the project. Packs can be encrypted with a key compiled into the executable.
- C# Godot games ship normal .NET assemblies.

## GameMaker

- `data.win` holds everything. UndertaleModTool opens it and decompiles the scripts when the game uses the bytecode virtual machine. Games compiled with the YYC option are native code and need a disassembler.

## .NET games outside Unity (XNA, FNA, MonoGame)

- Terraria, Stardew Valley, Celeste and others are plain .NET programs. ILSpy shows near-original code. Harmony or MonoMod patch at run time. tModLoader, SMAPI and Everest are built this way.

## Script-first and web engines

- Ren'Py: `.rpa` archives and compiled `.rpyc` scripts. unrpyc restores the scripts.
- RPG Maker: MV and MZ games are JavaScript and JSON you can read directly. Older versions use Ruby scripts inside an archive.
- Electron and HTML5 games: the code is JavaScript, often inside an `app.asar` archive. Browser developer tools are the debugger.
- LÖVE: the game is a zip of Lua files appended to the executable.
- Flash: JPEXS decompiles ActionScript from `.swf` files.

## Custom engines

When nothing above applies, fall back on the general method:

1. Strings and run-time type information for names.
2. The frame loop and managers from the graphics and network calls.
3. Any embedded script engine and its native registration tables.
4. Data files before code.
5. Signatures for everything you name.

These are the steps in "Mapping a game client before you change anything".
