# Mapping a game client before you change anything

Reverse engineering a game goes faster when you first answer a fixed list of questions. This chapter is that list, in the order that saves the most time.

## Step 1: identify the engine

The files next to the executable tell you the engine, and the engine tells you which tools already exist.

| You see | Engine | What it means |
|---|---|---|
| `UnityPlayer.dll`, a `<Game>_Data` folder, `Managed/Assembly-CSharp.dll` | Unity with Mono | The game logic is .NET code you can decompile almost back to source |
| `UnityPlayer.dll`, `GameAssembly.dll`, `il2cpp_data/Metadata/global-metadata.dat` | Unity with IL2CPP | Native code, but all class and method names survive in the metadata file |
| `Engine/Binaries`, `Content/Paks/*.pak`, an executable ending in `-Win64-Shipping.exe` | Unreal Engine | A reflection system describes every class at run time |
| `game/bin/win64`, `.vpk` files, `gameinfo.gi` | Source 2 | Interfaces and a schema system describe classes |
| `.jar` files, a bundled `jre` or `runtime` folder | Java | Bytecode that decompiles well |
| `.pck` file or a very large executable with "Godot" strings | Godot | Scripts can be recovered from the pack |
| `lua51.dll`, `lua5.1.dll`, `luajit.dll`, or the text `$Lua:` inside the executable | Embedded Lua | A script layer you can study with the public Lua source |

If nothing matches, search the executable's strings for an engine name, a compiler path (`D:\build\...\src\...`) or a library version string.

## Step 2: check for protection

Before you load the file in a disassembler, look at it with a tool such as Detect It Easy or PE-bear.

- Sections with odd names and very high entropy, a tiny import table, or an entry point outside `.text` mean the file is packed or virtualised. Static analysis of the file on disk will show little. Dump it from memory after it has unpacked itself, on a machine and account you can afford to lose.
- A kernel driver installed with the game, or a separate launcher that starts the game, means an anti-cheat is present. Stop and read "How games detect tools".

## Step 3: collect free information

- Strings. Log messages, assert texts and format strings often contain function and class names. `"CGUnit::GetPosition"` inside an error message names the function that refers to it.
- Run-time type information. C++ programs built with MSVC keep type names such as `.?AVPlayerController@@`. Each one leads to a virtual function table: the slot just before the table points to a locator structure that points to the type name. Ghidra's RTTI analyser and the ClassInformer plugin for IDA rebuild the class list from this.
- Imports and exports. Which graphics API (`d3d11.dll`, `vulkan-1.dll`), which network API (`ws2_32.dll`, `winhttp.dll`), which script engine.
- Leftovers. Debug symbols (`.pdb`, `.dSYM`, Linux or macOS builds that were not stripped), old versions, test builds, console ports and the mobile version often contain names the PC build lost. A name found in one build can be matched to the same function in another by comparing code.

## Step 4: find the frame loop and the big managers

Almost every client has the same skeleton: a loop that reads input, receives network messages, updates the world, and draws.

1. Break on the present call of the graphics API (`IDXGISwapChain::Present`) and walk up the call stack. A few frames up is the main loop.
2. From the loop, name the big calls by what they touch: the one that reads sockets is networking, the one that walks a large list is the world update.
3. The "managers" hang off global pointers used in these functions: the object or entity manager, the local player, the camera, the script state. These globals are the roots for everything in "Finding and reading game state in memory".

## Step 5: confirm with a debugger

Static reading gives guesses. Confirm each one while the game runs.

- Use a memory scanner (Cheat Engine, scanmem) to find a value you can see, such as health, then ask "what writes to this address". The instruction that writes it sits inside the damage code, and its base register holds the object.
- Set a breakpoint on a function you named and check its arguments against what happens on screen.

## Step 6: write it down per build

Record the game's build number, and store every finding as module name plus offset from the module's start (an RVA), never as an absolute address. Address space layout randomisation moves the module on each start, but the offset inside it stays the same until the next patch. For the next patch, see "Signatures and offsets that survive updates".
