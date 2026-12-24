# Embedded script engines and what "unlocking" means

Most large games run part of their logic and almost all of their interface in a script language hosted by the engine: Lua (World of Warcraft, many others), Luau (Roblox), Squirrel (Source engine games), Python (The Sims 4), Papyrus (Skyrim), JavaScript (browser-based interfaces, FiveM), C# (Unity). Understanding the host side of such an engine explains add-on APIs, script extenders and unlockers in one go.

## How a host embeds Lua

The engine creates a state and talks to it through a small C API built around a stack.

```c
lua_State *L = luaL_newstate();          /* one interpreter state */
luaL_openlibs(L);                        /* standard libraries, or a chosen subset */

/* expose a native function to scripts */
static int l_GetPlayerHealth(lua_State *L) {
    lua_pushnumber(L, game_player_health());
    return 1;                            /* number of results left on the stack */
}
lua_pushcfunction(L, l_GetPlayerHealth);
lua_setglobal(L, "GetPlayerHealth");

/* run script text */
if (luaL_loadbuffer(L, text, length, "chunk name") == 0)
    lua_pcall(L, 0, 0, 0);
```

Everything a script can do to the game goes through native functions registered like `l_GetPlayerHealth`. The set of registered functions is the add-on API. The Lua 5.1 reference manual in this library describes each call.

## How a game limits scripts

1. Leaving things out. The host does not open `io`, `os`, `package` or `debug`, so scripts cannot touch files, start programs or load native code.
2. Separate environments. Add-on code runs with its own global table, apart from the game's own interface code.
3. Trust checks inside native functions. Sensitive functions (cast a spell, move, target, buy) first ask "is the code that called me trusted?" and refuse when it is not. World of Warcraft implements this with tainting: every value and every running call chain is marked with the add-on it came from, the game's signed interface code is unmarked, and protected functions refuse to run when the chain is marked. The Warcraft Wiki pages on secure execution in this library explain the rules in full.
4. Requiring a real key press or click. Some actions only work while the engine is handling a hardware input event.
5. Limits on information. The API does not hand out exact positions of other players, the list of all nearby objects, or line-of-sight tests, because those make automation easy.
6. The server has the last word. Whatever the client's scripts do, the server checks range, cooldowns, resources and line of sight again.

Points 3 to 5 are what make an official add-on API safe to open to everyone, and they are exactly the limits an unlocker removes.

## What an unlocker is

An unlocker is a native module inside the game process (see "Running your own code inside a game process") that does two things:

- It lets the user's scripts run as if they were the game's own trusted code, so the restricted functions answer.
- It registers extra native functions the official API never had: enumerate all objects, read positions and facing, test line of sight, trace the terrain, click on the world, face a direction, read and write files, make HTTP requests, draw in the 3D world.

On top of this the user runs ordinary scripts: combat rotations, gathering routes, quest helpers. The scripts are written against the unlocker's API, which is why scripts from one product do not run on another without a compatibility layer.

So an unlocker is not a bot by itself. It is a platform: the game's own script engine with the limits taken off and more senses added.

## The mechanism, in general terms

What such a module has to locate in the client is the same for any game with an embedded script engine.

### Finding the script state (the `lua_State` pointer)

The game keeps a global pointer to its `lua_State` (or the equivalent in another language). It is passed as the first argument to every registered native function, so a breakpoint on any API function shows it in the first argument register. From there, find the global it was loaded from, as in "Finding and reading game state in memory".

### Finding the engine's own copies of the C API

The script library is usually linked into the game executable, so there are no exports to call. Because Lua is open source, you can identify each function by the error texts it refers to (`"attempt to %s a %s value"`, `"stack overflow"`, `"unexpected symbol"`) and by comparing against a build of the same Lua version made with the same compiler.

### Finding the native registration table

Hosts register natives from arrays of name and function pointer pairs. Finding one such array names hundreds of native functions at once, and reading those functions shows which game structures hold what. This is the fastest way to map any scriptable game, and it is useful for add-on authors and data miners as well.

### The call-in path, the trust check and the right moment

- The call-in path is the function the game itself uses to load and run a piece of trusted script text. Code that enters the engine the way the game's own code does is treated the way the game's own code is.
- The trust check is where restricted natives decide whether to refuse. Reading it tells you what state the engine consults.
- The right moment to run anything is on the main thread, once per frame.

### Adding native functions

New functions are added the same way the game adds its own: write a native function with the engine's signature, register it under a global name.

```c
/* Sketch of an added native for a Lua 5.1 host you control: ObjectPosition(id) -> x, y, z */
static int l_ObjectPosition(lua_State *L) {
    lua_Number id = luaL_checknumber(L, 1);
    const struct object *o = find_object((unsigned long long)id);
    if (o == NULL)
        return 0;                        /* no results: the script receives nil */
    lua_pushnumber(L, o->x);
    lua_pushnumber(L, o->y);
    lua_pushnumber(L, o->z);
    return 3;
}
```

This chapter stays at the level of mechanism on purpose. It does not give addresses or steps for a particular online game, and it does not cover hiding from that game's protection.

## The same recipe in other engines

| Engine | State | Call-in | Natives registered as |
|---|---|---|---|
| Lua, LuaJIT | `lua_State*` | load a chunk, then `lua_pcall` | C functions `int f(lua_State*)` |
| Luau (Roblox) | `lua_State*` with a per-thread identity level | the client receives compiled bytecode from the server | C functions, each checked against the identity level |
| Squirrel | `HSQUIRRELVM` | `sq_compilebuffer`, `sq_call` | `SQFUNCTION` |
| Python | interpreter state and the global lock | `PyRun_SimpleString`, `PyObject_Call` | method tables `PyMethodDef[]` |
| Mono or IL2CPP (Unity) | domain | `mono_runtime_invoke`, `il2cpp_runtime_invoke` | internal calls and ordinary managed methods |
| Unreal Blueprint | the object system | `ProcessEvent` | functions marked as native in reflection data |
| RAGE (Grand Theft Auto V) | script threads | native invoker | natives looked up by a 64-bit hash |

## Why publishers react differently

- Single-player games: script extenders (SKSE, Cyber Engine Tweaks, the Baldur's Gate 3 Script Extender) do the same technical thing as an unlocker and are welcomed, because nobody else is affected.
- Online games: giving one player functions others do not have changes the game for everybody, so publishers forbid it in their terms, detect it and ban for it. Blizzard has also won court cases against sellers of World of Warcraft bots.
- How studios harden the engine: keep decisions on the server, remove information the client does not need, verify the integrity of native tables and code, check where a call came from, and analyse behaviour on the server. See "How games detect tools".

If you want to learn this for real, practise on a game that allows it or on your own host program: embed Lua in a small C program, add restrictions, then write the module that lifts them. "Practice lab" has a starting point.
