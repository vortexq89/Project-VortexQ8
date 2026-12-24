# Glossary of game tool terms

## A to D

- Address space layout randomisation (ASLR): the system loads modules at a different address on every start. Store offsets from the module's start, not absolute addresses.
- Add-on: a script the game loads through an official interface, limited to what that interface allows.
- Aimbot: a cheat that moves the aim to targets. Named here only because detection literature uses the term.
- Anti-cheat: software that looks for tools in or around a game. See "How games detect tools".
- Array of bytes (AOB), signature, pattern: bytes with wildcards used to find code again after an update.
- Behaviour tree: a way to structure decisions from sequences, selectors and conditions.
- Bot: a program that plays, or performs tasks in, a game without a person.
- Calling convention: the rule for where a function's arguments and result go.
- Code cave: unused space in a module where extra code can be placed.
- Detour: redirecting a function by overwriting its first instructions with a jump.
- DLL injection: getting a library loaded into another process.
- Dumper: a tool that writes out names, classes and offsets from a game's own metadata.

## E to L

- Entity or object manager: the structure that holds every game object. The root for enumerating the world.
- ESP: drawing information about objects over the game view.
- External tool: one that runs as its own process and reads the game's memory.
- Game State Integration: an official Valve interface where the game sends its state to a local web address.
- GNames, GObjects, GWorld: the three global roots of an Unreal Engine game.
- Headless client: a program that speaks the game's protocol without the game.
- Hook: any way of making the game call your function.
- IL2CPP: Unity's conversion of C# to native code, with names kept in a metadata file.
- Import address table: the table through which a module calls other libraries.
- Internal tool: one that runs as a module inside the game process.
- Lua state: the object holding everything a Lua interpreter knows. `lua_State*`.

## M to R

- Main thread: the thread that runs game logic. Game functions must be called from it.
- Mixin: a way to merge code into Java classes at load time, used by Minecraft mod loaders.
- Mod loader: a program that starts with the game and loads mods (BepInEx, MelonLoader, UE4SS, Fabric, NeoForge, SMAPI, tModLoader).
- Native: a function implemented by the engine and exposed to scripts.
- Navigation mesh: polygons describing where an agent can walk, used for path finding.
- Offset: the distance of a field from the start of its structure, or of code from the start of its module.
- Opcode: the number that identifies a network message type, or a machine instruction.
- Packet logger: a hook that records network messages in clear form.
- Pointer chain: a path from a fixed address through several pointers to a value.
- Priority list: an ordered list of rules. The first that applies is executed. The usual form of a combat rotation.
- ProcessEvent: the Unreal Engine function that calls any reflected function.
- Proxy library: a library named like one the game loads, used by mod loaders to get started.
- Reflection: run-time descriptions of classes, fields and functions that an engine keeps for its own use.
- Relative virtual address (RVA): an address measured from the start of a module.
- Rotation: the order in which a character uses abilities in combat.
- Run-time type information (RTTI): class names the C++ compiler stores for `dynamic_cast` and exceptions.

## S to Z

- SDK (generated): headers produced by a dumper that describe a game's classes.
- Script extender: a native add-on that widens a single-player game's script language.
- Secure execution, taint: World of Warcraft's system for telling trusted interface code from add-on code.
- Speed hack: changing the time a game sees, by hooking its clock functions.
- Trainer: a small program that changes values in a single-player game.
- Trampoline: the saved start of a hooked function plus a jump back, used to call the original.
- Unlocker: a module that removes the limits of a game's script interface and adds native functions to it. See "Embedded script engines and what unlocking means".
- Virtual function table (vtable, VMT): the table of function pointers at the start of a C++ object.
- Warden: Blizzard's client protection, which runs checks sent by the server.
- World to screen: converting a 3D position to pixel coordinates with the camera's matrix.
