# About this pack: How game tools work: the methods, at reverse engineering level

A collection of openly licensed references. Each page is under the license of its source. Headings were moved, and pictures and page settings were removed. No source endorses this collection.

- Game tool methods: copyright VortexQ8. CC BY 4.0, https://creativecommons.org/licenses/by/4.0/. From https://github.com/vortexq89/Uncensored-Local-AI-Multiplatform/tree/knowledge-packs/guides/game-methods (written for this collection), 18 pages.

# Game tool methods: How game tools work: the five approaches

Every trainer, bot, overlay, mod loader and "unlocker" is built on one of five approaches, or a mix of them. Knowing which one a tool uses tells you what it can see, what it can do, how often it breaks, and how a game can notice it.

### 1. Screen and input

The tool looks at the picture the game draws and presses keys or moves the mouse, like a person would.

- Seeing: screenshots, template matching (find a small picture inside the screen), colour checks at fixed pixels, text recognition.
- Acting: synthetic input, for example `SendInput` on Windows, or a tap sent through ADB to a phone or emulator.
- Strengths: needs no knowledge of the game's internals and touches no game memory. Works on consoles through a capture card, on phones and on cloud gaming.
- Weaknesses: slow (tens of milliseconds for each look), breaks when the interface or resolution changes, and it cannot see what is not drawn.
- Open tools that work this way: PyAutoGUI, Airtest, MaaFramework.

### 2. Reading memory from outside

A separate program opens the game process and reads its memory. On Windows this is `OpenProcess` and `ReadProcessMemory`, on Linux `process_vm_readv` or `/proc/<pid>/mem`, on macOS `task_for_pid` and `mach_vm_read`.

- Seeing: exact values such as positions, health, cooldowns and the list of nearby objects, even when they are off screen.
- Acting: usually still by input, sometimes by writing a value back.
- Strengths: fast and exact. The tool is a normal program, so a crash in it does not crash the game.
- Weaknesses: you must find where the data is (see "Finding and reading game state in memory"), and addresses move with every build of the game.

### 3. Code inside the game process

The tool loads a module into the game. Now it shares the game's address space: it can read memory with plain pointers, hook functions, call the game's own functions and talk to the script engine.

- This is how mod loaders work (BepInEx, MelonLoader, UE4SS, REFramework, Reloaded-II), how in-game overlays draw, and how an unlocker works.
- Strengths: the most powerful approach. Anything the game can do, the tool can ask the game to do.
- Weaknesses: the most work, a mistake crashes the game, and it is the approach that protection software looks for first.

### 4. Speaking the network protocol

The tool does not run the game at all. It connects to the server and sends the same packets a real client would (a "headless client"), or it sits between client and server as a proxy.

- Strengths: light enough to run hundreds of copies, no graphics needed.
- Weaknesses: you must reverse engineer the whole protocol, including login and encryption, and keep up with every change. The server still checks what you send.
- Open example: Mineflayer for Minecraft.

### 5. Official interfaces

Many games offer a supported way in: an add-on API (World of Warcraft, The Elder Scrolls Online), a script API (Minecraft Bedrock, Roblox), a web API (EVE Online ESI, Roblox Open Cloud), log files, or a mods folder.

- Strengths: stable, documented, allowed.
- Weaknesses: you can only do what the publisher chose to expose. The gap between this and approach 3 is exactly what an unlocker sells.

### Choosing

| Question | Screen and input | Outside memory | Inside the process | Protocol | Official |
|---|---|---|---|---|---|
| Work to start | low | medium | high | very high | low |
| Sees hidden state | no | yes | yes | yes | partly |
| Breaks on a game update | sometimes | usually | usually | usually | rarely |
| Can crash the game | no | no | yes | no game | no |
| Allowed by the game's rules | often not | usually not | usually not, except approved mod loaders | usually not | yes |

Start with the lowest row of effort that can do the job. A fishing bot needs approach 1. A damage meter needs approach 5 if the game writes a combat log. Only reach for approach 3 when the job truly needs it, and read "How games detect tools" before you run anything on an account you care about.

# Game tool methods: Mapping a game client before you change anything

Reverse engineering a game goes faster when you first answer a fixed list of questions. This chapter is that list, in the order that saves the most time.

### Step 1: identify the engine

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

### Step 2: check for protection

Before you load the file in a disassembler, look at it with a tool such as Detect It Easy or PE-bear.

- Sections with odd names and very high entropy, a tiny import table, or an entry point outside `.text` mean the file is packed or virtualised. Static analysis of the file on disk will show little. Dump it from memory after it has unpacked itself, on a machine and account you can afford to lose.
- A kernel driver installed with the game, or a separate launcher that starts the game, means an anti-cheat is present. Stop and read "How games detect tools".

### Step 3: collect free information

- Strings. Log messages, assert texts and format strings often contain function and class names. `"CGUnit::GetPosition"` inside an error message names the function that refers to it.
- Run-time type information. C++ programs built with MSVC keep type names such as `.?AVPlayerController@@`. Each one leads to a virtual function table: the slot just before the table points to a locator structure that points to the type name. Ghidra's RTTI analyser and the ClassInformer plugin for IDA rebuild the class list from this.
- Imports and exports. Which graphics API (`d3d11.dll`, `vulkan-1.dll`), which network API (`ws2_32.dll`, `winhttp.dll`), which script engine.
- Leftovers. Debug symbols (`.pdb`, `.dSYM`, Linux or macOS builds that were not stripped), old versions, test builds, console ports and the mobile version often contain names the PC build lost. A name found in one build can be matched to the same function in another by comparing code.

### Step 4: find the frame loop and the big managers

Almost every client has the same skeleton: a loop that reads input, receives network messages, updates the world, and draws.

1. Break on the present call of the graphics API (`IDXGISwapChain::Present`) and walk up the call stack. A few frames up is the main loop.
2. From the loop, name the big calls by what they touch: the one that reads sockets is networking, the one that walks a large list is the world update.
3. The "managers" hang off global pointers used in these functions: the object or entity manager, the local player, the camera, the script state. These globals are the roots for everything in "Finding and reading game state in memory".

### Step 5: confirm with a debugger

Static reading gives guesses. Confirm each one while the game runs.

- Use a memory scanner (Cheat Engine, scanmem) to find a value you can see, such as health, then ask "what writes to this address". The instruction that writes it sits inside the damage code, and its base register holds the object.
- Set a breakpoint on a function you named and check its arguments against what happens on screen.

### Step 6: write it down per build

Record the game's build number, and store every finding as module name plus offset from the module's start (an RVA), never as an absolute address. Address space layout randomisation moves the module on each start, but the offset inside it stays the same until the next patch. For the next patch, see "Signatures and offsets that survive updates".

# Game tool methods: Finding and reading game state in memory

A game keeps the world in objects on the heap. To read them reliably you need three things: the address of one object, the layout of its fields, and a path from a fixed place to that object that works after every restart.

### Finding a value with scans

1. Scan the process for the value you see (health 100). There will be millions of hits.
2. Change the value in the game (take damage) and scan again within the previous hits for the new value. Repeat until a handful remain.
3. If you do not know how the value is stored, use an "unknown initial value" scan and filter by "changed", "unchanged", "increased" or "decreased".

Things that hide a value from a naive scan:

- Type. Health may be a 4-byte integer, a float, a double, or a fraction of a maximum.
- Scale. A displayed 75% may be stored as 0.75 or as 7500.
- Obfuscation. Some games store `value XOR key` or keep two copies and compare them. Scan for "changed" and "unchanged" only, then look at the code that reads the result.
- Copies. The interface often holds its own copy. Changing it changes the number on screen and nothing else. The real one is the one the game logic writes to.

### From an address to a structure

The address you found is `object + field offset`. Ask the debugger what accesses it. You will see an instruction like `mov eax, [rcx+0x1A8]`: the object starts at the value of `rcx`, and the field offset is `0x1A8`.

Open the object's start in a structure viewer such as ReClass.NET and label what you recognise:

- Offset 0 is usually a pointer into the game module: the virtual function table. It identifies the class (see run-time type information in "Mapping a game client").
- Three floats in a row that change when you move are a position. A fourth nearby is often the facing angle.
- Pointers to readable text are names.
- Current and maximum values tend to sit next to each other.
- Compare two objects of the same class side by side. Fields that differ are data, fields that match are type information.

### From a structure to a stable path

The object is allocated fresh each session, so its address changes. Something fixed must point to it, directly or through other objects. A typical path:

```text
game.exe + 0x2A4F1B8        -> pointer to the object manager (a global)
[that] + 0x18               -> pointer to the local player object
[that] + 0x1A8              -> health
```

Two ways to find the path:

- Trace it in code. Find who passed `rcx` to the function you broke in, and repeat upwards until the value comes from a global: an instruction like `mov rax, [rip+0x2A4F1B8]` relative to the module. This is exact and teaches you the structure names.
- Pointer scan. Let the scanner search for chains of pointers that end at your address, restart the game, and keep only chains that still work. This is quick but tells you nothing about meaning, and such chains break more easily.

### Lists of objects

Games store many objects in a container held by a manager. Recognise the common shapes:

- Array of pointers with a count next to it: `[begin, end]` or `[data, count, capacity]`.
- Linked list: each object holds a `next` pointer at a fixed offset, and the manager holds the first.
- Hash table keyed by an object id or GUID: an array of buckets, each a short list.
- Chunked array: an array of pointers to fixed-size blocks, used by Unreal Engine for all objects.

Each object carries a type field or a virtual table that tells players from monsters from items. Read the list once per tick, filter by type, then read only the fields you need.

### Reading safely

- From outside, read a whole structure with one call and decode it locally. One call per field is slow and can observe the object half updated.
- Check every pointer before following it: not null, inside a committed memory region, and aligned.
- Objects die. Re-read the list every tick instead of keeping addresses for seconds.
- From inside the process, read on the game's main thread (see "Running your own code inside a game process") so the data is not changing under you.

### World to screen

To draw a marker over a 3D object you need the camera's combined view and projection matrix: 16 floats that change whenever the camera moves or turns. Find it by scanning for floats that change with camera motion and stay fixed otherwise.

```text
clip.x = x*m[0] + y*m[4] + z*m[8]  + m[12]
clip.y = x*m[1] + y*m[5] + z*m[9]  + m[13]
clip.w = x*m[3] + y*m[7] + z*m[11] + m[15]
if clip.w <= 0: the point is behind the camera
screen.x = (clip.x / clip.w + 1) / 2 * width
screen.y = (1 - clip.y / clip.w) / 2 * height
```

If the result is mirrored or nonsense, the matrix is stored in the other order (rows and columns swapped): use `m[0], m[1], m[2], m[3]` for x, the next four for y, and the last four for w.

# Game tool methods: Signatures and offsets that survive updates

Every patch moves code and data. A tool that stores raw offsets dies on patch day. A tool that stores how to find them again usually keeps working. This chapter explains the two techniques: byte signatures and reading offsets out of instructions.

### What a signature is

A signature is a sequence of bytes taken from the code of a function, with wildcards for the bytes that change between builds.

```text
48 8B 05 ?? ?? ?? ??    mov rax, [rip+disp32]     the 4 displacement bytes change
48 85 C0                test rax, rax
74 ??                   jz  short                 the jump distance may change
48 8B 48 ??             mov rcx, [rax+field]      the field offset may change
E8 ?? ?? ?? ??          call rel32                the 4 distance bytes change
```

Bytes that encode *what* an instruction does (opcodes, register choices) are stable as long as the source and compiler settings stay the same. Bytes that encode *where* something is (displacements, call distances, immediate addresses, structure offsets) change. Wildcard the second kind.

### Writing a good one

1. Start at a place with character: an unusual constant, a rare instruction, a specific order of calls. Function prologues (`48 89 5C 24 08 57 48 83 EC 20`) are shared by thousands of functions and identify nothing.
2. Extend until the pattern matches exactly once in the module. Test this, do not assume it.
3. Keep it short. Every extra instruction is another chance for the compiler to shuffle things next patch. 12 to 24 bytes is typical.
4. Prefer a signature inside the function you want, but one in a caller that leads to it by a `call` also works: match the caller, then follow the call.

A scanner is a loop over the module's code section comparing bytes and skipping wildcards. Scan only executable sections and only once at start-up, then cache the results.

### Turning a match into an address

x64 code refers to globals and functions relative to the instruction pointer. To get the real target from a matched instruction:

```text
target = address of the instruction + length of the instruction + signed 32-bit displacement
```

- `48 8B 05 d1 d2 d3 d4` (`mov rax, [rip+disp]`): 7 bytes long, displacement at byte 3. `target = match + 7 + disp`.
- `48 8D 0D d1 d2 d3 d4` (`lea rcx, [rip+disp]`): same arithmetic.
- `E8 d1 d2 d3 d4` (`call`): 5 bytes long, displacement at byte 1. `target = match + 5 + disp`.

This is how one signature in a small accessor function gives you a global such as the object manager.

### Reading structure offsets from code

Field offsets change when developers add a member to a class. Rather than hard-coding `0x1A8`, find an instruction that uses the field and read the offset from it.

```text
8B 81 ?? ?? ?? ??       mov eax, [rcx+disp32]
```

Match the surrounding code, then read the 4 bytes at match + 2. Tools called "offset dumpers" are collections of such patterns that print a fresh header file after every patch.

### Anchors that are even more stable

- Strings. A function that logs `"Failed to load terrain chunk %d"` can be found by locating the string in the data section and then the code that refers to it. Text survives patches better than code.
- Exports and imports. The address of a call to `recv` or `IDXGISwapChain::Present` is found through the import table.
- Reflection data. In Unity IL2CPP, Unreal Engine and Source 2, the engine itself stores class names, field names and offsets. Ask the engine instead of scanning: see the Unity and Unreal chapters. This needs no signatures for game classes at all, only a few for the engine's own tables.

### After a patch

When a signature stops matching:

1. Open the old and the new build in a binary diffing tool (BinDiff, Diaphora, ghidriff, or Ghidra's Version Tracking). Functions are matched by structure, so you get the new address of each old function you had named.
2. Look at why the signature broke: a new instruction in the middle, a different register, a changed constant. Rewrite it around the part that stayed.
3. If many broke at once, the compiler or its settings changed. Rebuild signatures from string and reflection anchors first, then the rest.

Keep a small file per build with the build number, each name, its signature and the resolved offset. It is the changelog of your understanding, and it makes the next patch a routine job.

# Game tool methods: Running your own code inside a game process

Mod loaders, overlays, script extenders and unlockers all start the same way: a module of theirs is loaded into the game process, and then it arranges to run at the right moment on the right thread. This chapter covers both halves, plus how to call the game's own functions once you are in.

### Getting a module loaded

#### Windows

- Proxy library (proxy DLL). Windows looks in the game's own folder first for most libraries. A mod loader ships a file named like a library the game imports (`version.dll`, `winhttp.dll`, `dinput8.dll`, `dwmapi.dll`), forwards every real export to the system copy, and starts its own code when loaded. Nothing is injected from outside: the game loads the loader by itself. BepInEx, MelonLoader, UE4SS and ASI loaders work this way, which is why installing them is "copy these files next to the game".
- Remote thread. A separate program opens the game with `OpenProcess`, allocates a few bytes in it with `VirtualAllocEx`, writes the library path with `WriteProcessMemory`, and starts a thread with `CreateRemoteThread` whose start routine is `LoadLibraryW` and whose argument is that path. It works because `kernel32.dll` sits at the same address in every process of the same bitness until the next reboot.
- Start suspended. The tool creates the game process itself with `CREATE_SUSPENDED`, loads its library, then resumes the main thread. The library is present before the first line of game code runs. Microsoft Detours ships this as `DetourCreateProcessWithDllEx`.
- Window hooks. `SetWindowsHookEx` with a library handle makes Windows load that library into every process that receives the hooked events.
- A debugger can do all of the above by hand, which is useful while you are still exploring.

#### Linux, macOS and Android

- Linux: `LD_PRELOAD=/path/lib.so ./game` loads your library first, and functions you define take priority over the ones in later libraries. For a running process, a debugger (`ptrace`) can make it call `dlopen`.
- macOS: `DYLD_INSERT_LIBRARIES` does the same, but only for programs that are not protected by the hardened runtime or System Integrity Protection.
- Android: repackage the app with an extra native library that the app loads, use the Frida gadget, or on a rooted device use a Zygisk module that runs inside every app process as it starts.

#### Inside DllMain

`DllMain` runs while the Windows loader holds a lock. Do almost nothing there: no `LoadLibrary`, no waiting on other threads, no heavy start-up. Create a thread or install one hook and return. Do the real work later.

```cpp
BOOL WINAPI DllMain(HMODULE module, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_ATTACH) {
        DisableThreadLibraryCalls(module);
        CloseHandle(CreateThread(nullptr, 0, startUp, module, 0, nullptr));
    }
    return TRUE;
}
```

### Running on the game's main thread

A game engine is not safe to call from a thread it does not know. If your thread reads the object list while the game thread is deleting an object, you crash, and the crash looks random. The rule: do all game interaction on the thread that runs the game logic.

Three common ways to get there:

1. Hook a function the game calls once per frame (the engine tick, or the graphics present call) and do your work at the start of the hook. See "Hooking functions".
2. Replace the window procedure with `SetWindowLongPtr(hwnd, GWLP_WNDPROC, ...)`, post yourself a private message, and do the work when it arrives. The window procedure runs on the thread that pumps messages, which in most games is the main thread.
3. Use the engine's own scheduler where one exists: a script engine's "on update" event, Unity's `MonoBehaviour.Update`, Unreal's game thread task queue.

Keep a queue: other threads (your interface, your network code) push small jobs, and the per-frame hook runs them. Note that many engines render on a different thread from the logic thread. A present hook is the right place to draw, and often the wrong place to touch game objects.

### Calling the game's functions

To call a function you need its address, its calling convention and the meaning of its parameters.

| Platform | Arguments | Notes |
|---|---|---|
| Windows x64 | `rcx`, `rdx`, `r8`, `r9`, then the stack | One convention for everything. The caller reserves 32 bytes of "shadow space". For member functions `this` is in `rcx`. Floating point arguments use `xmm0` to `xmm3` in the same positions. |
| Linux and macOS x64 | `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`, then the stack | `this` is in `rdi`. Floating point arguments use `xmm0` to `xmm7` counted separately. |
| Windows x86 `__cdecl` | all on the stack, caller cleans up | The default for plain C functions |
| Windows x86 `__stdcall` | all on the stack, callee cleans up | Windows API style |
| Windows x86 `__thiscall` | `this` in `ecx`, rest on the stack | C++ member functions |
| Windows x86 `__fastcall` | `ecx`, `edx`, rest on the stack | |
| ARM64 | `x0` to `x7`, then the stack | `this` is in `x0` |

On 32-bit Windows, whole-program optimisation may invent a private convention for internal functions (an argument in `eax` or `esi`, for example). Always confirm in the disassembly how the callers pass each value. A function that returns a structure larger than a register takes a hidden pointer to the result: on Windows x64 it is the first argument for free functions and the second (after `this`) for member functions.

```cpp
// A member function found at module offset 0x123450 in the build you studied:
//   float Unit::GetHealthPercent(Unit* this)
using GetHealthPercentFn = float (*)(void* unit);

std::uintptr_t base = reinterpret_cast<std::uintptr_t>(GetModuleHandleW(nullptr));
auto getHealthPercent = reinterpret_cast<GetHealthPercentFn>(base + 0x123450);

float percent = getHealthPercent(unit);   // call it on the main thread
```

Virtual functions are called through the object's table, so you need the index, not an address:

```cpp
template <typename Ret, typename... Args>
Ret callVirtual(void* object, std::size_t index, Args... args) {
    auto table = *reinterpret_cast<void***>(object);
    auto fn = reinterpret_cast<Ret (*)(void*, Args...)>(table[index]);
    return fn(object, args...);
}
```

The index is the function's position in the class's table: count the entries in the disassembler, and count again after each patch, because adding one virtual function to a base class shifts every index after it.

### Stability rules

- Resolve everything once at start-up and refuse to continue when something is missing. A tool that half works on a new build corrupts state.
- Check the game's build number and keep per-build data.
- Wrap risky reads in validation, not in exception handlers that hide the cause.
- Offer a clean unload: remove hooks, wait for your threads, then free the library. It makes development ten times faster because you can reload without restarting the game.

# Game tool methods: Hooking functions: making the game call you

A hook redirects a call so that your function runs instead of, before or after the original. Hooks are how tools observe events (a spell was cast, a packet arrived, a frame is about to be shown) and how they change behaviour. There are five kinds. Each has a different reach and leaves a different trace.

### Inline hook (detour) and its trampoline

Overwrite the first instructions of the target function with a jump to your function.

1. Copy the instructions you are about to overwrite into a small buffer called the trampoline, and add a jump from there back to the rest of the original function. The trampoline is what lets you still call the original function while the inline hook is in place.
2. Write the jump at the start of the target.
3. Your function runs for every call from anywhere. To run the original, call the trampoline.

Details that matter:

- On x86 the jump is `E9` plus a 32-bit distance: 5 bytes. On x64 the same 5-byte jump only reaches 2 GB, so libraries allocate a relay close to the target that holds a full 64-bit jump (`FF 25 00 00 00 00` followed by the 8-byte address, 14 bytes).
- You must overwrite whole instructions. If the first 5 bytes end in the middle of an instruction, copy until the end of it. This needs a length disassembler.
- Copied instructions that refer to their own position (`call rel32`, `jmp rel32`, anything `rip`-relative) must be adjusted for their new location.
- Make the page writable with `VirtualProtect`, write, restore the protection and call `FlushInstructionCache`. Other threads must not be executing those bytes while you write: suspend them or patch before they start.

Libraries do all of this for you: MinHook, Microsoft Detours, SafetyHook, PolyHook 2, and on other platforms Dobby, funchook or Frida's Interceptor.

```cpp
#include <MinHook.h>

using TakeDamageFn = void (*)(void* unit, int amount, void* source);
static TakeDamageFn originalTakeDamage = nullptr;

void hookedTakeDamage(void* unit, int amount, void* source) {
    logDamage(unit, amount, source);            // observe
    originalTakeDamage(unit, amount, source);   // then let the game continue
}

bool install(void* target) {
    if (MH_Initialize() != MH_OK) return false;
    if (MH_CreateHook(target, &hookedTakeDamage,
                      reinterpret_cast<void**>(&originalTakeDamage)) != MH_OK) return false;
    return MH_EnableHook(target) == MH_OK;
}
```

Your hook must have exactly the same convention and parameters as the target, or the stack is corrupted and the crash comes later, somewhere unrelated.

### Virtual table hook

A C++ object with virtual functions starts with a pointer to a table of function pointers. Replace one entry and every virtual call to that function on objects of that class goes to you.

- Variant: copy the whole table, change your copy and point one object at the copy. Then only that object is affected.
- No code bytes change, only data.
- It only catches calls made through the table. Direct calls the compiler resolved at build time are not affected.

### Import table hook

A module calls functions in other libraries through its import address table. Replace the entry for, say, `recv` and every call from that one module to `recv` goes to you. Calls from other modules, and calls to addresses obtained through `GetProcAddress`, are not affected. This is the least invasive hook and is enough for many logging jobs.

### Breakpoint hook

Set a hardware breakpoint in the debug registers (four per thread) and install a vectored exception handler. When the address executes, your handler receives the full register state and can change it. Not a single byte of the game changes. Limits: four addresses, per thread, and slower than a jump.

### Mid-function hook

Sometimes the value you want exists only in the middle of a function, in a register. A mid-function hook jumps out at that instruction, saves every register into a context structure, calls your code with it, restores the registers and continues. SafetyHook provides this as `MidHook`.

### Hooks for drawing and input

An in-game overlay draws inside the game's own frame:

- Direct3D 11 and 12: hook `IDXGISwapChain::Present` (entry 8 in the swap chain's table) and `ResizeBuffers` (entry 13). To get the table without knowing anything about the game, create a temporary device and swap chain of your own, read the table address from it and release it. All swap chains share one table.
- Direct3D 9: `EndScene` (entry 42) and `Reset` (entry 16) of the device.
- OpenGL: `wglSwapBuffers` exported by `opengl32.dll`.
- Vulkan: write a Vulkan layer, the supported way to sit between an application and the driver, or hook `vkQueuePresentKHR`.

In the hook, draw with the game's own device. Dear ImGui is the usual choice for menus. Release everything that refers to the back buffer in `ResizeBuffers` or `Reset`, or the game fails when the window changes size.

For input, subclass the window procedure to see keyboard and mouse messages before the game, and decide whether to pass each on. Games that read raw input or XInput need hooks on `GetRawInputData` or `XInputGetState` instead.

### Choosing

| Need | Use |
|---|---|
| See or change every call to a function | Inline hook |
| A function that is only reached through an interface | Virtual table hook |
| Calls to the operating system or to another library | Import table hook |
| No changes to code at all, a few addresses | Breakpoint hook |
| A value in the middle of a function | Mid-function hook |
| Draw on the screen | Present hook |

### Common mistakes

- Wrong signature. Check each parameter against the disassembly of a caller.
- Doing slow work in a hook that runs thousands of times a second. Queue it.
- Calling the hooked function from inside the hook without going through the trampoline: endless recursion.
- Leaving hooks installed while unloading the library: the next call jumps into freed memory.
- Hooking something another tool already hooked. Two inline hooks on one function work only when installed and removed in strict order.

Every kind of hook leaves a trace that integrity checks can find. "How games detect tools" explains what protection software looks at.

# Game tool methods: Embedded script engines and what "unlocking" means

Most large games run part of their logic and almost all of their interface in a script language hosted by the engine: Lua (World of Warcraft, many others), Luau (Roblox), Squirrel (Source engine games), Python (The Sims 4), Papyrus (Skyrim), JavaScript (browser-based interfaces, FiveM), C# (Unity). Understanding the host side of such an engine explains add-on APIs, script extenders and unlockers in one go.

### How a host embeds Lua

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

### How a game limits scripts

1. Leaving things out. The host does not open `io`, `os`, `package` or `debug`, so scripts cannot touch files, start programs or load native code.
2. Separate environments. Add-on code runs with its own global table, apart from the game's own interface code.
3. Trust checks inside native functions. Sensitive functions (cast a spell, move, target, buy) first ask "is the code that called me trusted?" and refuse when it is not. World of Warcraft implements this with tainting: every value and every running call chain is marked with the add-on it came from, the game's signed interface code is unmarked, and protected functions refuse to run when the chain is marked. The Warcraft Wiki pages on secure execution in this library explain the rules in full.
4. Requiring a real key press or click. Some actions only work while the engine is handling a hardware input event.
5. Limits on information. The API does not hand out exact positions of other players, the list of all nearby objects, or line-of-sight tests, because those make automation easy.
6. The server has the last word. Whatever the client's scripts do, the server checks range, cooldowns, resources and line of sight again.

Points 3 to 5 are what make an official add-on API safe to open to everyone, and they are exactly the limits an unlocker removes.

### What an unlocker is

An unlocker is a native module inside the game process (see "Running your own code inside a game process") that does two things:

- It lets the user's scripts run as if they were the game's own trusted code, so the restricted functions answer.
- It registers extra native functions the official API never had: enumerate all objects, read positions and facing, test line of sight, trace the terrain, click on the world, face a direction, read and write files, make HTTP requests, draw in the 3D world.

On top of this the user runs ordinary scripts: combat rotations, gathering routes, quest helpers. The scripts are written against the unlocker's API, which is why scripts from one product do not run on another without a compatibility layer.

So an unlocker is not a bot by itself. It is a platform: the game's own script engine with the limits taken off and more senses added.

### The mechanism, in general terms

What such a module has to locate in the client is the same for any game with an embedded script engine.

#### Finding the script state (the lua_State pointer)

The game keeps a global pointer to its `lua_State` (or the equivalent in another language). It is passed as the first argument to every registered native function, so a breakpoint on any API function shows it in the first argument register. From there, find the global it was loaded from, as in "Finding and reading game state in memory".

#### Finding the engine's own copies of the C API

The script library is usually linked into the game executable, so there are no exports to call. Because Lua is open source, you can identify each function by the error texts it refers to (`"attempt to %s a %s value"`, `"stack overflow"`, `"unexpected symbol"`) and by comparing against a build of the same Lua version made with the same compiler.

#### Finding the native registration table

Hosts register natives from arrays of name and function pointer pairs. Finding one such array names hundreds of native functions at once, and reading those functions shows which game structures hold what. This is the fastest way to map any scriptable game, and it is useful for add-on authors and data miners as well.

#### The call-in path, the trust check and the right moment

- The call-in path is the function the game itself uses to load and run a piece of trusted script text. Code that enters the engine the way the game's own code does is treated the way the game's own code is.
- The trust check is where restricted natives decide whether to refuse. Reading it tells you what state the engine consults.
- The right moment to run anything is on the main thread, once per frame.

#### Adding native functions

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

### The same recipe in other engines

| Engine | State | Call-in | Natives registered as |
|---|---|---|---|
| Lua, LuaJIT | `lua_State*` | load a chunk, then `lua_pcall` | C functions `int f(lua_State*)` |
| Luau (Roblox) | `lua_State*` with a per-thread identity level | the client receives compiled bytecode from the server | C functions, each checked against the identity level |
| Squirrel | `HSQUIRRELVM` | `sq_compilebuffer`, `sq_call` | `SQFUNCTION` |
| Python | interpreter state and the global lock | `PyRun_SimpleString`, `PyObject_Call` | method tables `PyMethodDef[]` |
| Mono or IL2CPP (Unity) | domain | `mono_runtime_invoke`, `il2cpp_runtime_invoke` | internal calls and ordinary managed methods |
| Unreal Blueprint | the object system | `ProcessEvent` | functions marked as native in reflection data |
| RAGE (Grand Theft Auto V) | script threads | native invoker | natives looked up by a 64-bit hash |

### Why publishers react differently

- Single-player games: script extenders (SKSE, Cyber Engine Tweaks, the Baldur's Gate 3 Script Extender) do the same technical thing as an unlocker and are welcomed, because nobody else is affected.
- Online games: giving one player functions others do not have changes the game for everybody, so publishers forbid it in their terms, detect it and ban for it. Blizzard has also won court cases against sellers of World of Warcraft bots.
- How studios harden the engine: keep decisions on the server, remove information the client does not need, verify the integrity of native tables and code, check where a call came from, and analyse behaviour on the server. See "How games detect tools".

If you want to learn this for real, practise on a game that allows it or on your own host program: embed Lua in a small C program, add restrictions, then write the module that lifts them. "Practice lab" has a starting point.

# Game tool methods: Unity games: Mono and IL2CPP

Unity games are written in C#. How that C# is shipped decides how you approach the game.

### Which kind is it

- Mono: `<Game>_Data/Managed/Assembly-CSharp.dll` exists and is a real .NET assembly. The game logic is IL bytecode run by the Mono runtime (`mono-2.0-bdwgc.dll`).
- IL2CPP: there is `GameAssembly.dll` (on Android `libil2cpp.so`) and `<Game>_Data/il2cpp_data/Metadata/global-metadata.dat`. The C# was converted to C++ and compiled to native code.

### Mono games

Open `Assembly-CSharp.dll` in ILSpy or dnSpyEx and you read code close to the original source, with class, method and field names.

Ways to change behaviour:

- Edit the assembly on disk with dnSpyEx. Simple, but every update overwrites it.
- Patch at run time with Harmony. A patch names a target method and adds code before it (prefix), after it (postfix), or rewrites its IL (transpiler). The Harmony documentation in this library covers each kind.
- Load your code with a mod loader: BepInEx (plugins in `BepInEx/plugins`) or MelonLoader (mods in `Mods`). Both use a proxy library to start, bring Harmony along and give you a logger and configuration files.

```csharp
[BepInPlugin("example.fastwalk", "Fast Walk", "1.0.0")]
public class FastWalk : BaseUnityPlugin
{
    void Awake() => new Harmony("example.fastwalk").PatchAll();
}

[HarmonyPatch(typeof(PlayerMovement), "GetSpeed")]
static class SpeedPatch
{
    static void Postfix(ref float __result) => __result *= 1.5f;
}
```

From native code you can drive Mono through its embedding API: `mono_get_root_domain`, `mono_thread_attach`, `mono_class_from_name`, `mono_class_get_method_from_name`, `mono_runtime_invoke`.

### IL2CPP games

The code is native, but Unity needs reflection to work, so the names of every class, method and field are still shipped, in `global-metadata.dat`. The file starts with the bytes `AF 1B B1 FA`.

1. Run Il2CppDumper or Cpp2IL on `GameAssembly.dll` plus the metadata file. You get dummy .NET assemblies that contain every class with its fields and methods, each method annotated with its address, and scripts that apply all the names to IDA or Ghidra.
2. Browse the dummy assemblies in ILSpy to find what you care about, then read the native code of that method at the given address.
3. Some games encrypt or reorder the metadata file. Then the working copy only exists in memory after the game has started. Dump it from the running process, or use a dumper that runs inside the process and asks the runtime for the same information.

Calling into the game uses the IL2CPP runtime API, exported by `GameAssembly.dll`:

```cpp
auto domain = il2cpp_domain_get();
il2cpp_thread_attach(domain);                       // required before any other call from your thread

size_t count = 0;
auto assemblies = il2cpp_domain_get_assemblies(domain, &count);
// find the image you want, usually "Assembly-CSharp"
auto image  = il2cpp_assembly_get_image(assemblies[i]);
auto klass  = il2cpp_class_from_name(image, "", "PlayerMovement");
auto method = il2cpp_class_get_method_from_name(klass, "GetSpeed", 0);

Il2CppException* error = nullptr;
auto boxed = il2cpp_runtime_invoke(method, playerObject, nullptr, &error);
```

Field offsets come from `il2cpp_class_get_field_from_name` and `il2cpp_field_get_offset`, so you never hard-code them. Static fields are read with `il2cpp_field_static_get_value`.

Mod loaders hide all of this. MelonLoader and BepInEx 6 generate proxy assemblies with Il2CppInterop, so you write normal C# and Harmony patches against an IL2CPP game. The Il2CppInterop pages in this library explain class injection and the limits.

### Memory layout of managed objects (64-bit IL2CPP)

| Type | Layout |
|---|---|
| Any object | `0x00` class pointer, `0x08` monitor, fields from `0x10` |
| `string` | `0x10` length (32-bit), `0x14` UTF-16 characters |
| Array `T[]` | `0x10` bounds, `0x18` length, `0x20` first element |
| `List<T>` | `0x10` pointer to the backing array, `0x18` count |
| `Dictionary<K,V>` | `0x18` pointer to the entries array, each entry is hash, next, key, value |

A tool that reads from outside the process follows these by hand: find the class, read its static fields block (the offset of that pointer inside the class structure depends on the Unity version), follow the singleton instance, then walk fields using offsets taken from the dump.

### Finding things at run time

- Singletons. Most managers have a static `Instance` or `instance` field. That is your root.
- `UnityEngine.Object.FindObjectsOfType<T>()` returns every live object of a type. Slow, so call it rarely and cache.
- Every `MonoBehaviour` has a `gameObject` and a `transform`. `transform.position` is the world position.
- `Camera.main.WorldToScreenPoint(position)` does the world-to-screen arithmetic for you.
- UnityExplorer is an in-game inspector for BepInEx and MelonLoader: browse scenes, inspect objects, run C# in a console. Use it before writing any code.

### Assets

Art, levels and tables live in `.assets` files and asset bundles. AssetRipper and AssetStudio extract them. Many games keep balance data in `ScriptableObject` assets or in JSON text assets, which you can read without touching code. Games that download content use Addressables: the catalog file lists every bundle and where it comes from.

### Typical order of work

1. Identify Mono or IL2CPP.
2. Install BepInEx or MelonLoader and UnityExplorer. Look around in the running game.
3. Decompile or dump. Find the classes by the names you saw.
4. Write a small plugin with one Harmony patch that only logs. Confirm it fires.
5. Grow from there.

# Game tool methods: Unreal Engine games: names, objects and reflection

Unreal Engine keeps a description of every class, property and function available at run time, because its editor, Blueprint scripting, networking and save system all depend on it. Shipped games still contain it. Once you find three global tables you can list every class in the game with every field offset, without reversing each class by hand.

### The three roots

| Root | What it is | What it gives you |
|---|---|---|
| Name pool (`GNames`, `FNamePool`) | Every identifier used by the engine, stored once | Turns the number inside an `FName` into text |
| Object array (`GUObjectArray`, `GObjects`) | Every live `UObject` | Enumerate all objects, classes and functions |
| World (`GWorld`) | Pointer to the current `UWorld` | The level, its actors and the players |

They are globals in the game executable. Tools find them by signature (see "Signatures and offsets that survive updates") or by strings near the code that uses them. The engine version is in the executable's file properties and decides the exact layouts below.

### The memory layout of a UObject

Every engine object starts with the same header (64-bit, Unreal Engine 4 and 5):

```text
0x00  pointer to the virtual function table
0x08  ObjectFlags      (32-bit)
0x0C  InternalIndex    (32-bit, position in the object array)
0x10  ClassPrivate     (UClass*, the object's class)
0x18  NamePrivate      (FName: 32-bit index into the name pool, 32-bit number)
0x20  OuterPrivate     (UObject*, the object that contains this one)
```

An object's full name is its class name followed by the chain of outers: `BlueprintGeneratedClass /Game/Characters/BP_Player.BP_Player_C`.

### Names

- Engine 4.23 and later: the pool is a set of large blocks. An `FName` index encodes a block number in its upper 16 bits and an offset inside the block in its lower 16 bits (multiplied by the entry alignment, normally 2). Each entry has a 2-byte header with a "wide characters" flag and the length, followed by the characters with no terminator.
- Earlier versions: an array of chunks holding pointers to entries, each entry with an index and a null-terminated string.

Some games change the header bit layout or scramble the characters. The function that turns an `FName` into a string (`FName::ToString` or `FNameEntry::GetPlainNameString`) always contains the true logic, so read it when names come out as nonsense.

### The object array

`FUObjectArray` holds a chunked array: a pointer to an array of chunk pointers, with 65,536 items per chunk, plus the number of elements. Each item is 24 bytes: the object pointer, flags, a cluster index and a serial number. Walk every item, skip null pointers, and you have visited every object.

### Reflection: classes, properties, functions

- A `UClass` is itself a `UObject`. Through its base `UStruct` it has `SuperStruct` (the parent class), `ChildProperties` (a linked list of `FProperty`, since 4.25; earlier versions kept properties as `UProperty` objects in `Children`), `Children` (a linked list of `UFunction`) and `PropertiesSize` (the size of an instance).
- An `FProperty` has a name, `Offset_Internal` (where the field sits inside the object), `ElementSize`, `ArrayDim` and flags. Its class tells you the type: `FloatProperty`, `ObjectProperty`, `StructProperty`, `ArrayProperty` and so on.
- A `UFunction` has flags, the size of its parameter block, and for native functions a pointer to the code.

Walking this data for every class and writing it out as C++ headers is what an SDK generator does. Dumper-7 and UE4SS do it from inside the game with no configuration for most titles. After every patch you regenerate, and all offsets are current again.

### Calling functions with ProcessEvent

`UObject::ProcessEvent(UFunction* function, void* parameters)` is a virtual function every object has. To call a function in Unreal Engine by name you find its `UFunction` and pass it to `ProcessEvent`, which runs any reflected function, native or Blueprint. The parameter block is a structure laid out exactly as the function's properties describe, with the return value inside it.

```cpp
struct SetHealthParams { float NewHealth; };

UFunction* fn = character->Class->FindFunction("SetHealth");   // from your generated SDK
SetHealthParams params{ 100.0f };
character->ProcessEvent(fn, &params);
```

Hooking `ProcessEvent` shows every Blueprint-visible call in the game with its object and function name. It is the best single place to learn how a game works: log the names for a minute of play and you have a map of its logic. Filter early, because it is called a great deal.

Other useful entry points: `StaticFindObject` (find an object by name), `StaticConstructObject_Internal` (create one), and the console. Shipping builds remove the console object but keep most commands. UE4SS recreates it.

### From the world to the player

```text
GWorld -> UWorld
  PersistentLevel -> ULevel -> Actors (array of AActor*)
  OwningGameInstance -> UGameInstance
    LocalPlayers[0] -> ULocalPlayer
      PlayerController -> APlayerController
        AcknowledgedPawn (or Pawn) -> the character you control
        PlayerCameraManager -> camera location, rotation and field of view
AActor
  RootComponent -> USceneComponent -> RelativeLocation, RelativeRotation
```

Containers: `TArray<T>` is a data pointer, a 32-bit count and a 32-bit capacity. `FString` is a `TArray` of UTF-16 characters. In Unreal Engine 5 an `FVector` is three doubles (24 bytes). In Unreal Engine 4 it is three floats (12 bytes).

World to screen in Unreal is usually computed from the camera's location, rotation and field of view rather than from a matrix: build the three axis vectors from the rotation, take the dot product of each with (target minus camera), then divide by the forward distance and scale by `screen_width / 2 / tan(fov / 2)`.

### Scripting and mods without C++

- UE4SS adds Lua scripting on top of the reflection system: `FindFirstOf("PlayerController")`, `RegisterHook("/Script/Engine.PlayerController:ClientRestart", function(self) ... end)`, property access by name. The UE4SS documentation in this library lists the API.
- Blueprint mods: build new Blueprint assets in the Unreal Editor of the matching engine version, package them into a pak file and let a loader spawn them.
- Many games now ship official mod support through mod.io or their own editor. Prefer it when it exists.

### Game files

- `.pak` archives, and from 4.25 onwards the IoStore pair `.utoc` and `.ucas`, hold cooked assets. Tools: `UnrealPak` from the engine itself, repak, retoc, FModel to browse and export, UAssetGUI to edit single assets.
- Archives can be AES-encrypted. The game must hold the key to read its own files.
- Mods usually load as extra archives placed in `Content/Paks/~mods` with a name ending in `_P`, which marks a patch archive that overrides the originals.
- Data tables and curve tables hold most balance numbers and are exported as JSON by FModel.

### Typical order of work

1. Note the engine version.
2. Install UE4SS, open its live view and look around: objects, properties, function calls.
3. Dump an SDK.
4. Prototype in Lua with hooks on reflected functions.
5. Move to C++ against the generated SDK only when Lua is too slow or cannot reach what you need.

# Game tool methods: Java games and Android apps

Games that run on the Java virtual machine (Minecraft Java Edition, Old School RuneScape's Java clients, Slay the Spire, Project Zomboid) and Android games written in Java or Kotlin are the easiest to study, because bytecode keeps structure: classes, methods, fields and types all survive compilation.

### Reading the code

- A `.jar` file is a zip archive of `.class` files. Decompile it with Vineflower, CFR or Procyon. Recaf, JD-GUI and Bytecode Viewer wrap these in a browser.
- Names may be obfuscated (`a.b.c()`), but the code structure is intact. A mapping file gives the names back. Mojang has published official mapping files for Minecraft since 2019, and announced in late 2025 that new versions ship without obfuscation. Community mappings (Yarn, Parchment) add parameter names and comments.
- For other games, rebuild names from strings, from library code you recognise and from how classes are used.

### Changing behaviour

#### Java agent

The JVM has an official instrumentation interface. Start the game with `-javaagent:agent.jar`. The agent's `premain` method receives an `Instrumentation` object and registers a transformer that can rewrite the bytes of any class as it loads.

```java
public class Agent {
    public static void premain(String args, Instrumentation inst) {
        inst.addTransformer((loader, name, redefined, domain, bytes) -> {
            if (!"com/game/Player".equals(name)) return null;   // null means "leave it"
            return rewrite(bytes);                               // with ASM, Javassist or Byte Buddy
        });
    }
}
```

#### Mixin

Minecraft mod loaders (Fabric, NeoForge) use the Mixin library. You write a small class that says where in a target method your code should be merged:

```java
@Mixin(LivingEntity.class)
abstract class LivingEntityMixin {
    @Inject(method = "jump", at = @At("HEAD"))
    private void onJump(CallbackInfo ci) {
        System.out.println("jump");
    }
}
```

`@Inject` adds a call, `@Redirect` replaces one call inside the method, `@ModifyArg` and `@ModifyVariable` change one value, `@Overwrite` replaces the method. Prefer the narrowest one: two mods can both inject into a method, but only one can overwrite it.

#### Reflection and access changes

Private fields and methods can be reached with reflection (`setAccessible(true)`) or, in mod loaders, with access wideners and access transformers that make them public at load time.

#### From native code

A native library inside the process can drive Java through JNI: `JNI_GetCreatedJavaVMs`, `AttachCurrentThread`, then `FindClass`, `GetMethodID`, `CallObjectMethod`. Classes loaded by a custom class loader are not visible to `FindClass`. Ask that class loader for them instead. JVMTI adds events (class load, method entry) and the ability to redefine classes.

### Loaders and servers

- Client and server mods: Fabric, NeoForge, Forge, Quilt. They replace the launch entry point, set up a class loader that applies mixins and transformers, then start the game.
- Server plugins: Paper (the Bukkit API). Plugins only run on the server and need nothing on the players' side. This is the right tool for anything that should apply to everyone on a server.
- Proxies: Velocity sits between players and several servers.

The Minecraft pack in this library has the NeoForge, Paper, Velocity, Mineflayer and Baritone documentation.

### Protocol bots

Minecraft's network protocol is documented by the community (the protocol pages on the Minecraft Wiki). The shape:

```text
packet      = length (VarInt) + packet id (VarInt) + fields
compression = after the server enables it, packets above a threshold are zlib-compressed
encryption  = after login, AES in CFB8 mode with a shared secret agreed during the handshake
login       = online-mode servers ask Mojang's session service whether the account really joined
```

Mineflayer implements this in JavaScript and gives a high-level API (`bot.dig`, `bot.pathfinder`, `bot.chat`). A protocol bot needs no game client at all, so it is light, but it must be updated for every protocol version.

### Android

- An `.apk` is a zip. `classes.dex` holds Dalvik bytecode. jadx decompiles it to Java. apktool unpacks resources and turns the code into smali, which you can edit and repack. A changed app must be signed again, and apps that check their own signature will notice.
- Native libraries are in `lib/<abi>/`. `libil2cpp.so` means a Unity IL2CPP game (use the Unity chapter with the `.so` in place of the `.dll`). `libUE4.so` or `libUnreal.so` means Unreal Engine.
- Run-time instrumentation with Frida:

```javascript
Java.perform(function () {
  var Player = Java.use('com.game.Player');
  Player.getHealth.implementation = function () {
    var real = this.getHealth();
    console.log('health = ' + real);
    return real;
  };
});
```

For native code, `Interceptor.attach(Module.findExportByName('libgame.so', 'name'), { onEnter(args) {}, onLeave(result) {} })` does the same. The Frida and OWASP mobile testing pages in the reverse engineering and security packs go deeper.

- Emulators (Android Studio's emulator, Waydroid) and a rooted test device make all of this easier. Many online mobile games check for root, emulators and instrumentation. See "How games detect tools".

### Typical order of work

1. Decompile and read. Search for strings you see in the game.
2. Check whether a mod loader already exists for the game. If so, write a mod.
3. Otherwise start with a Java agent or Frida script that only logs.
4. Change one thing at a time and keep the original files.

# Game tool methods: Reverse engineering a game's network protocol

Everything an online game shows you arrived in a packet, and everything you do leaves in one. Understanding the protocol lets you build meters, map tools, packet loggers, private test servers and headless clients. It is also where you learn what the server trusts and what it checks.

### Step 1: capture and look

1. Capture with Wireshark while doing one simple thing in the game, then again while doing another.
2. Note the transport. TCP means a stream that you must split into messages. UDP means datagrams, usually with the game's own layer for reliability and ordering (ENet, KCP, RakNet, Steam Networking Sockets, QUIC, or home-made).
3. Look at the bytes. Readable text or repeating structure means plain data. Bytes that look uniformly random mean compression or encryption.
4. HTTP and WebSocket traffic (lobbies, shops, profiles, many mobile games) is best read with an intercepting proxy such as mitmproxy. See the API pack. Certificate pinning must be dealt with on the client first.

### Step 2: find the framing

A stream protocol needs a way to tell where each message ends. The usual header is some mix of:

- length (2 or 4 bytes, or a variable-length integer),
- message type or "opcode",
- sequence number,
- checksum.

Find it by sending things of known, different sizes (a chat line of 1 character, then 10, then 50) and watching which field grows.

### Step 3: get behind the encryption

Do not attack the cipher. The client has the plain data before it encrypts and after it decrypts.

- Find the functions that call `send`, `sendto`, `WSASend`, `recv`, or the TLS library's write and read functions (`SSL_write`, `SSL_read`, or the Windows `EncryptMessage`). Walk up the call stack from `send`: one level up is usually the encryption step, the level above that builds the plain message.
- Hook the function that receives the plain buffer and log every message with its direction. This "packet logger" is the central tool for the rest of the work.
- Key exchange happens during login. Session keys are often derived from a login proof (SRP in older games) or come from a TLS-style handshake. Reading the handshake code tells you where the key is stored, which lets an outside tool decrypt a capture.

### Step 4: identify messages

- Find the dispatch. On receive, the client looks up a handler by opcode: a large `switch`, or a table of function pointers indexed by opcode, or a hash map filled at start-up by registration calls. Either form gives you the complete list of opcodes with the handler for each.
- Name handlers by what they do: strings they refer to, the interface they update, the game functions they call. Names leak in many builds through logging or reflection, so search for the opcode names as strings first.
- For outgoing messages, find the callers of the "send message" function. Each caller builds one kind of message.

### Step 5: decode the fields

Read the handler. It reads the fields in order, so the handler *is* the format specification.

Common building blocks:

| Encoding | How to recognise it |
|---|---|
| Fixed-size integers and floats, little-endian | Plain reads of 1, 2, 4, 8 bytes |
| Variable-length integers | A loop reading 7 bits at a time while the top bit is set |
| Strings | Length prefix then bytes, or bytes up to a zero |
| Bit packing | A reader object with "read N bits" calls. Common for positions and flags |
| Packed identifiers | A mask byte saying which bytes of a 64-bit id follow |
| Protocol Buffers | Tag bytes like `08`, `12`, `1A`. Descriptors are often embedded in the binary and can be extracted to rebuild the `.proto` files |
| FlatBuffers, MessagePack, JSON, BSON | Recognisable library code and constants |
| Delta compression | Only fields that changed are sent, preceded by a bitmask of which ones |

Write each message down as a structure and build a parser in a scripting language. Feed your packet log through it. Every parse error is a field you misunderstood.

A Wireshark dissector in Lua makes captures readable for everyone working on the project:

```lua
local proto = Proto("mygame", "My Game Protocol")
local f_len  = ProtoField.uint16("mygame.len", "Length", base.DEC)
local f_op   = ProtoField.uint16("mygame.op", "Opcode", base.HEX)
proto.fields = { f_len, f_op }

function proto.dissector(buffer, pinfo, tree)
  pinfo.cols.protocol = "MYGAME"
  local t = tree:add(proto, buffer())
  t:add_le(f_len, buffer(0, 2))
  t:add_le(f_op,  buffer(2, 2))
end

DissectorTable.get("tcp.port"):add(4000, proto)
```

### Step 6: use what you learned

- Passive tools: read the stream and show information (damage meters, map trackers, market loggers). They change nothing.
- Proxy: sit between client and server, with the ability to read, drop, change or add messages.
- Emulated server: answer the client yourself. This is how private test servers and game preservation projects start, and it is the best place to experiment, because nobody else is affected.
- Headless client: speak the protocol without the game. You must implement login, keep-alives, movement and every message the server expects, in the right order and timing.

### What the server checks

A well-built server treats every message as a request, not a fact:

- Is this action allowed in the current state (alive, not stunned, in range, off cooldown, enough resources)?
- Is the movement possible (speed, no passing through walls, no teleporting)?
- Is the rate plausible (messages per second, actions per minute)?
- Does the sequence make sense (did the client ever receive the object it now interacts with)?

When a server skips a check, the client can lie about that thing. Finding such gaps on a server you run, or reporting them to a studio, is ordinary security testing. Using them on other people's live servers is cheating and may be unlawful access.

### Keeping up with updates

Opcodes are often renumbered in every build precisely to break tools. Keep handlers identified by signature (see "Signatures and offsets that survive updates"), regenerate the opcode table from the dispatch code after each patch, and keep your message definitions separate from the numbers.

# Game tool methods: Designing an automation: perception, decision, action

Whatever approach supplies the data (screen, memory, script API or protocol), every game automation has the same three layers. Keeping them apart is what makes a bot survive game updates, because an update normally breaks only the first and last layers.

```text
perception  ->  world model  ->  decision  ->  action
(read game)     (your data)      (logic)       (input, script call, packet)
```

### Perception and the world model

Translate whatever you read into your own plain structures once per tick:

```text
me        { position, facing, health, resource, casting, target, buffs[] }
units[]   { id, kind, position, health, hostile, casting, distance_to_me }
objects[] { id, kind, position, usable }
bags[], cooldowns[], quest state, zone, time
```

- Decision code only ever looks at the model, never at raw memory or pixels.
- Record the model to a file while playing by hand. Replaying those recordings lets you test decision code without the game running.
- Derive facts once: distance, "is in front of me", "is casting something I can interrupt", time to die estimated from recent health change.

### Decision

#### Priority list

The simplest and most common form for combat: an ordered list of rules, evaluated top to bottom every tick. The first rule whose condition holds is executed.

```lua
local rotation = {
  { "Defensive",  function(s) return s.me.health < 0.35 and s.ready("Defensive") end },
  { "Interrupt",  function(s) return s.target.casting and s.target.interruptible and s.ready("Interrupt") end },
  { "Finisher",   function(s) return s.me.combo >= 5 end },
  { "Builder",    function(s) return true end },
}

local function decide(state)
  for _, rule in ipairs(rotation) do
    if rule2 then return rule[1] end
  end
end
```

Published "action priority lists" from theorycrafting tools have exactly this shape, and many rotation add-ons and scripts are generated from them.

#### Finite state machine

For activities with phases: `Idle -> MoveToNode -> Gather -> Loot -> Sell -> Idle`. Each state has an enter action, a per-tick action and transitions with conditions. Add a time limit to every state so a stuck bot leaves it.

#### Behaviour tree

For larger logic. Three node kinds cover almost everything:

- Sequence: run children in order, fail when one fails.
- Selector: try children in order, succeed when one succeeds.
- Decorators: invert, repeat, time limit, cooldown.

Leaves are conditions and actions. Trees are easy to read, reuse and show on screen, which is why game studios use them for their own non-player characters.

#### Utility scoring

Give every candidate action a score from the current state and take the highest. Good when many things compete (which target, which node, flee or fight) and fixed priorities become brittle.

#### Planning

Goal-oriented planners search for a sequence of actions whose effects reach a goal. Useful for crafting chains, quest ordering and resource routes.

### Navigation

1. Get walkable geometry. Sources: the game's own collision data extracted from its files, geometry recorded while walking, or a simple grid for 2D games.
2. Build a navigation mesh. Recast turns triangle soup into walkable polygons given an agent radius, height, maximum slope and step height. Large worlds are built as tiles and loaded on demand.
3. Find a path. Detour runs A* over the polygons and then pulls the path tight (the funnel algorithm) to get the corner points.
4. Follow it. Steer toward the next corner, switch to the following one when close, and re-plan when the target moves or you leave the corridor.
5. Handle the rest: dynamic obstacles, doors, jumps and drops (off-mesh links), swimming and flying (3D volumes instead of a surface), and areas with a cost (prefer roads, avoid hostile zones).

The Recast and Detour documentation is in the game modding pack. Baritone (in the Minecraft pack) is a complete open example for a block world, where the "mesh" is the block grid and movement costs include breaking and placing blocks.

Stuck detection is not optional: if position has not changed for a few seconds while moving, try a jump, a strafe, a re-plan, then give up on that goal and blacklist it for a while.

### Action

- Input: key presses and clicks. Simple and limited to what a player can do.
- Script calls: the game's API or an unlocker's functions.
- Direct function calls or packets: the most exact, and the most fragile.

Whatever the method, respect the game's own timing: the global cooldown, cast times, the server's tick, and latency. Sending an action the server will reject wastes a tick and makes state drift. Track "what I asked for" separately from "what the game confirmed" and reconcile them every tick.

### Engineering practice

- Run a fixed tick (10 to 20 times a second is plenty for most games) and measure how long each tick takes.
- Log every decision with the reason. When the bot does something stupid you need to know which rule fired.
- Add watchdogs: stuck, dead, disconnected, bags full, unexpected window, whisper received. Decide what happens for each.
- Keep game-specific data (spell ids, map ids, item ids) in data files, not in code.
- Make profiles: the same engine with different rule files for different classes, routes and goals.
- Write the logic so it runs against recordings. It is the only way to refactor safely.

### Where this is welcome

Automation is normal and encouraged in games built for it: Screeps, Factorio circuits and mods, Minecraft with ComputerCraft or on your own server with Mineflayer, Roblox experiences you build, EVE Online market tools through ESI, programming games such as Bitburner, and bot competitions run by studios and universities. Single-player games are your own business. In competitive and economy-driven online games, automation is against the rules almost everywhere and affects other players. Read "How games detect tools" before deciding where to run anything.

# Game tool methods: How games detect tools

Anyone who builds or uses game tools should understand how protection works: it decides what is safe to run where, it explains bans, and it is the other half of the craft if you ever build a game yourself. This chapter describes what protection systems look at. It does not explain how to hide from them.

### The layers

1. Client integrity: code in the game and its protection library checks the game process.
2. Kernel driver: a driver watches the whole machine while the game runs.
3. Server validation: the server refuses impossible requests.
4. Server analysis: statistics and machine learning over what players do.
5. People: player reports, replay review, investigations.

The first two can be studied by anyone with the client, so studios treat them as a filter and a source of evidence. The last three are invisible from the client and catch what the first two miss.

### What client-side checks look at

| Signal | What it reveals |
|---|---|
| Loaded modules, their paths and signatures | An unexpected library in the process |
| Executable memory that does not belong to any file | Code that was loaded by hand rather than by the system loader |
| Checksums of the game's code compared with the file on disk | Inline hooks and patched instructions |
| Function tables (virtual tables, import tables, script native tables) pointing outside known modules | Table hooks and added functions |
| Return addresses on the stack when a sensitive function runs | A call that came from somewhere the game never calls from |
| Thread start addresses, debug registers | Foreign threads, breakpoint hooks |
| Handles other processes hold to the game | External readers and writers |
| Debuggers, virtual machines, test-signing mode | An analysis setup |
| Window titles, file names, driver names, byte patterns of known tools | Public cheats and trainers |
| Flags and timing of input events | Synthetic input: Windows marks injected events, and software timing differs from a hand |
| Screenshots | Overlays |

Some systems download their check routines from the server at run time, so what is checked changes without a client patch and cannot be fully known by reading the client. World of Warcraft's Warden has worked this way for many years.

### Kernel anti-cheat

Easy Anti-Cheat, BattlEye, Riot Vanguard, Ricochet (Call of Duty), EA Javelin and others install a driver.

- It filters handle creation, so ordinary programs cannot open the game's memory at all.
- It sees every driver that loads and blocks ones known to be abusable.
- It can inspect any process and the kernel itself.
- Some load at boot (Vanguard) to be sure nothing was there first. Several now require Secure Boot and a TPM, so the boot chain can be attested.
- Against hardware that reads memory from a second machine (DMA cards), they rely on the IOMMU, firmware checks and device fingerprints.

The cost is that the driver is powerful software on your machine, and that these games generally do not run in virtual machines and often not on Linux.

### Server-side validation

The strongest protection is not to trust the client:

- Simulate movement on the server and correct the client when it disagrees.
- Check range, line of sight, cooldowns and resources for every action.
- Send the client only what it needs. If the client never receives enemy positions behind walls, no wall hack can show them.
- Limit rates. Humans have a ceiling on actions per second.

### Server-side analysis

- Statistics: reaction times, aim paths, accuracy, hours played without a break, identical paths walked for days, perfect timing of rotations, trades that only make sense for gold sellers.
- Models trained on confirmed cases that score every match or session. Valve's VACnet is a public example.
- Traps: objects or players that a legitimate client never shows, so only a tool reading memory reacts to them.
- Link analysis: accounts sharing payment methods, addresses, hardware or trade partners.
- Delayed action: bans go out in waves weeks after detection, so tool authors cannot tell which change was noticed.

### What the consequences are

- Account closure, often for all accounts linked to the machine, sometimes with a hardware ban. Appeals rarely succeed.
- Purchases are lost. Terms of service allow this.
- Legal action against sellers. Courts in the United States ruled for Blizzard against the makers of the Glider bot (MDY Industries, 2010) and against Bossland (2017), and for Bungie against a cheat seller (2024). German courts ruled against Bossland as well. South Korea made creating and distributing game hacks a criminal offence.
- Security risk to you. Free cheats and "cracked" bots are one of the most common carriers of password stealers. A tool that needs your anti-virus switched off and administrator rights can take everything on the machine.

### Deciding where to run things

| Situation | Risk |
|---|---|
| Single-player or offline mode, no protection running | None to others. Check the game's terms if it matters to you |
| Games with official mod or script support, within its limits | None |
| A private server you run yourself for testing | None to others. Check the licence of the server software and client |
| Read-only tools on an online game (log parsers, overlays using official data) | Usually tolerated when they use only what the game exposes. Read the policy |
| Memory reading, injection or automation on a live online game | Against the rules nearly everywhere. Expect a ban eventually |

Practical habits: learn on single-player games and practice targets, keep protection software off your analysis machine by not installing those games there, and never test on an account you would mind losing.

### If you build a game

1. Decide everything important on the server.
2. Never send the client data the player should not have.
3. Validate every request against server state.
4. Log enough to analyse behaviour later.
5. Add client integrity checks last. They raise the cost of cheating but are not a foundation.
6. Give players a legitimate way to extend the game (add-ons, mods, an API). People who can do what they want within the rules have less reason to go outside them.

# Game tool methods: Data files, saves and emulators

A great deal can be learned and changed without touching running code: the game's archives, its save files and, for console games, the emulator's view of the whole machine.

### Archives

Games pack assets into container files. To open an unknown one:

1. Look at the first bytes. Known signatures: `PK` zip, `1F 8B` gzip, `78 9C` or `78 DA` zlib, `28 B5 2F FD` Zstandard, `04 22 4D 18` LZ4 frame, `UnityFS` Unity bundle, `C1 83 2A 9E` Unreal package, `VPK` (bytes `34 12 AA 55`) Valve pack, `OggS`, `RIFF`, `DDS `, `\x89PNG`.
2. Run binwalk or a signature scanner over it to find embedded files.
3. Look for the index: a table of names or hashes with offset and size. It is usually at the start or the end. Names stored as hashes need a list of candidate names to reverse: collect strings from the executable and from other files.
4. Measure entropy. Text and tables are low, compressed data is high, and encrypted data is uniformly high with no structure at all.
5. If it is compressed or encrypted with something unknown, find the reader in the game: break on `CreateFileW` or `ReadFile` for that file and follow the buffer to the code that transforms it. Decompression routines are recognisable by their tables and constants.

Describe the format once you understand it, with a Kaitai Struct definition or a 010 Editor template. Then anyone can parse it, and you can generate a reader in several languages.

Community tools exist for most engines: FModel (Unreal), AssetRipper and AssetStudio (Unity), Source 2 Viewer (Valve), GDRE Tools (Godot), UndertaleModTool (GameMaker), CASC and MPQ libraries (Blizzard games), BSA and BA2 tools (Bethesda), QuickBMS scripts for hundreds of others.

### Save files

- Text formats (JSON, XML, INI, Lua tables) can be edited directly.
- Binary saves: change one thing in the game, save again, and compare the two files. A difference of a few bytes is your value. Many bytes changing at once suggests compression or encryption, or a checksum.
- Checksums: a 4-byte value that changes whenever anything else changes. Try CRC32, Adler-32 and simple sums over the rest of the file first. If none fits, find the save routine in the game and read how it is computed.
- Encryption: single-player games often use a fixed key stored in the executable. Find the save routine and follow the buffer.
- Serialisation frameworks leave traces: .NET `BinaryFormatter` starts with `00 01 00 00 00 FF FF FF FF`, Unreal save games start with `GVAS`, Unity `PlayerPrefs` live in the registry or a plist.
- Cloud saves and online-validated progress cannot be changed this way: the server keeps the truth.

### Tables that drive the game

Most balance data sits in tables: item stats, drop rates, spell effects, level curves. They are often plain (CSV, JSON, SQLite, Unreal data tables, Unity ScriptableObjects, the DB2 files of World of Warcraft). Reading them explains mechanics exactly, which is how wikis and simulators get their numbers. This is data mining, and for most games it needs no code analysis at all.

### Emulators as analysis tools

For console and arcade games an emulator gives you what no PC tool can: the whole machine, paused, with every byte visible.

- Save states snapshot everything. Compare two states to find what changed.
- RAM search works like a memory scanner but over a few megabytes of fixed addresses. There is no address randomisation on old consoles, so an address found once is valid forever for that version of the game.
- Debuggers with breakpoints on read, write and execute, trace logs, and tile, sprite and audio viewers: BizHawk, Mesen, bsnes-plus, mGBA, PCSX2, Dolphin, MAME.
- Lua scripting in BizHawk, mGBA and MAME reads and writes memory and input every frame: tool-assisted speedruns, on-screen displays, training tools and randomiser clients are built on it.

```lua
-- BizHawk: show a value every frame
while true do
  local hp = memory.read_u16_le(0x0D1E)        -- an address you found with RAM search
  gui.text(10, 10, "HP " .. hp)
  emu.frameadvance()
end
```

- Cheat codes for old consoles are simply "write value V to address A", sometimes with a condition. A Game Genie code patches the game's code as it is read from the cartridge. An Action Replay or GameShark code writes to memory every frame.

The games pack in this library has Pan Docs (Game Boy hardware), the MAME debugger and the libretro documentation.

### Decompilation projects

Communities have rebuilt complete, matching source code for many classic games (Super Mario 64, several Zelda and Pokémon titles, and many more). They are the best worked examples of large-scale reverse engineering:

- The goal is source that compiles to the identical binary, which proves the code is right.
- Tools: splat (split a ROM into code and data), decomp-toolkit (GameCube and Wii), asm-differ and objdiff (compare your compiled function with the original), decomp.me (collaborate on single functions), m2c (first-pass decompiler for MIPS and PowerPC).
- The repositories contain the code but not the assets. You supply your own copy of the game.

The splat and decomp-toolkit documentation is in the game modding pack.

### Order of work for an unknown file

1. Identify it by signature and by tool.
2. Diff two versions that differ in one known way.
3. Map the structure in a hex editor template.
4. Only then open the code that reads it.

# Game tool methods: Practice lab: every step on a program you compile yourself

The methods in this guide are easiest to learn on a target where nothing can go wrong and you can check your answers against the source. This lab builds a tiny "game" and then finds its data, reads it from outside, finds a signature, and runs code inside it that calls one of its functions. It uses Linux and standard tools. The same steps on Windows are listed at the end. The three source files are in the `lab` folder next to this guide.

### The target

```c
/* target.c  --  build: gcc -O1 -o target target.c */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

struct player {
    int   id;
    float x, y, z;
    int   health;
    int   max_health;
    char  name[16];
};

struct game {
    int            tick;
    struct player *local;
};

struct game g_game;

__attribute__((noinline))
void take_damage(struct player *p, int amount)
{
    p->health -= amount;
    if (p->health <= 0)
        p->health = p->max_health;
}

int main(void)
{
    struct player *p = calloc(1, sizeof *p);
    p->id = 1;
    p->health = p->max_health = 100;
    strcpy(p->name, "Hero");
    g_game.local = p;

    setvbuf(stdout, NULL, _IOLBF, 0);
    for (;;) {
        g_game.tick++;
        p->x += 0.5f;
        take_damage(p, 7);
        printf("tick %d  %s  health %d/%d  x %.1f\n",
               g_game.tick, p->name, p->health, p->max_health, p->x);
        sleep(1);
    }
}
```

It has the same shape as a real game: a global manager (`g_game`), a heap object reached through a pointer (`local`), fields at fixed offsets, a function that changes state, and a loop that runs once per "frame".

### Exercise 1: find the value by scanning

Run `./target` in one terminal. In another, attach scanmem to it, enter the health you see, wait for it to change, enter the new value, and repeat until one address is left. That address is on the heap and will be different on every run.

### Exercise 2: find what writes it

Attach a debugger and put a write watchpoint on the address from exercise 1:

```text
$ gdb -p <pid>
(gdb) watch -l *(int*)0x564def6852b0
(gdb) continue

Hardware watchpoint 1: -location *(int*)0x564def6852b0
Old value = 79
New value = 72
0x0000564dedb701b5 in take_damage ()
(gdb) x/3i $pc-5
   0x564dedb701b0 <take_damage+7>:   sub    %esi,%eax
   0x564dedb701b2 <take_damage+9>:   mov    %eax,0x10(%rdi)
=> 0x564dedb701b5 <take_damage+12>:  test   %eax,%eax
(gdb) info registers rdi rsi
rdi            0x564def6852a0
rsi            0x7
```

Read it like this: the instruction `mov %eax,0x10(%rdi)` wrote the value, so the object starts at `rdi` = `0x564def6852a0` and health is the field at offset `0x10`. The second argument `rsi` is 7, the damage. You have found a function, its two parameters and one field without looking at the source.

### Exercise 3: map the structure

Dump the object and label it:

```text
(gdb) x/10xw 0x564def6852a0
+0x00  00000001                      id
+0x04  40000000 00000000 00000000    x = 2.0, y, z   (floats)
+0x10  00000048                      health = 72
+0x14  00000064                      max_health = 100
+0x18  6f726548 00000000 ...         "Hero"
```

### Exercise 4: find a stable path

The object's address changes every run. Search memory for a pointer to it, or look at the caller (`bt` shows `main`) to see where `rdi` came from. Either way you arrive at the global `g_game`, inside the program's own data section:

```text
$ nm target | grep -E ' (g_game|take_damage)$'
0000000000004020 B g_game
00000000000011a9 T take_damage
```

Those are offsets from the start of the module. The path that works on every run is:

```text
module base + 0x4020        g_game
  +0x00                     tick
  +0x08                     local   -> player object
       +0x10                health
```

A real game has no symbol table, so there you get the offset of the global from the instruction that loads it, as described in "Signatures and offsets that survive updates".

### Exercise 5: read it from outside

```python
#!/usr/bin/env python3
"""reader.py  --  usage: python3 reader.py PID 0x4020"""
import struct
import sys

def module_base(pid, name):
    """Start address of the first mapping of the named file."""
    with open(f"/proc/{pid}/maps") as maps:
        for line in maps:
            if line.rstrip().endswith(name):
                return int(line.split("-")[0], 16)
    raise SystemExit(f"{name} is not mapped in process {pid}")

def read(mem, address, size):
    mem.seek(address)
    return mem.read(size)

pid, offset = int(sys.argv[1]), int(sys.argv[2], 16)
base = module_base(pid, "/target")
with open(f"/proc/{pid}/mem", "rb", buffering=0) as mem:
    tick, _, local = struct.unpack("<iiQ", read(mem, base + offset, 16))
    ident, x, y, z, health, max_health, name = struct.unpack(
        "<ifffii16s", read(mem, local, 40))
    name = name.split(b"\0")[0].decode()
    print(f"base {base:#x}  g_game {base + offset:#x}  player {local:#x}")
    print(f"tick {tick}  id {ident}  {name}  "
          f"health {health}/{max_health}  position {x:.1f} {y:.1f} {z:.1f}")
```

```text
$ python3 reader.py 19098 0x4020
base 0x564dedb6f000  g_game 0x564dedb73020  player 0x564def6852a0
tick 3  id 1  Hero  health 79/100  position 1.5 0.0 0.0
```

Note the two reads: one for the manager, one for the whole player structure. That is the "read a structure at once" rule from "Finding and reading game state in memory". Reading another process needs the same user and, on many systems, `ptrace` permission (`/proc/sys/kernel/yama/ptrace_scope`).

### Exercise 6: write a signature

The bytes of `take_damage`:

```text
f3 0f 1e fa      endbr64
8b 47 10         mov    0x10(%rdi),%eax
29 f0            sub    %esi,%eax
89 47 10         mov    %eax,0x10(%rdi)
85 c0            test   %eax,%eax
7e 01            jle    ...
c3               ret
```

A signature that matches exactly once in this file is `8B 47 ?? 29 F0 89 47 ?? 85 C0`. The two wildcards are the field offset: if a later version of the program adds a field before `health`, the offset changes and the signature still matches, and you read the new offset from the matched bytes. Check uniqueness by searching the file for the pattern and counting the hits.

### Exercise 7: run code inside and call a game function

```c
/* inside.c
 * build: gcc -shared -fPIC -o inside.so inside.c -ldl
 * run:   G_GAME=0x4020 TAKE_DAMAGE=0x11a9 LD_PRELOAD=./inside.so ./target
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <link.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

struct player { int id; float x, y, z; int health; int max_health; char name[16]; };
struct game   { int tick; struct player *local; };

static uintptr_t base;
static struct game *game;
static void (*take_damage)(struct player *, int);

static int first_module(struct dl_phdr_info *info, size_t size, void *data)
{
    (void)size; (void)data;
    base = info->dlpi_addr;          /* the first entry is the main program */
    return 1;                        /* stop after it */
}

__attribute__((constructor))
static void start(void)
{
    const char *g = getenv("G_GAME"), *t = getenv("TAKE_DAMAGE");
    if (!g || !t)
        return;                      /* not our target: stay passive */
    dl_iterate_phdr(first_module, NULL);
    game        = (struct game *)(base + strtoul(g, NULL, 16));
    take_damage = (void (*)(struct player *, int))(base + strtoul(t, NULL, 16));
    fprintf(stderr, "[inside] base %#lx\n", (unsigned long)base);
}

/* The target calls sleep() once per loop: our "once per frame" hook. */
unsigned int sleep(unsigned int seconds)
{
    static unsigned int (*real_sleep)(unsigned int);
    if (!real_sleep)
        real_sleep = dlsym(RTLD_NEXT, "sleep");

    struct player *p = game ? game->local : NULL;
    if (p && p->health < 50) {
        fprintf(stderr, "[inside] health %d is low, healing through the game's own function\n", p->health);
        take_damage(p, -(p->max_health - p->health));   /* negative damage heals */
    }
    return real_sleep(seconds);
}
```

```text
[inside] base 0x55959919a000
tick 7  Hero  health 51/100  x 3.5
tick 8  Hero  health 44/100  x 4.0
[inside] health 44 is low, healing through the game's own function
tick 9  Hero  health 93/100  x 4.5
```

Everything from the earlier chapters is here in miniature:

- Loading: `LD_PRELOAD` puts the library in the process.
- Base plus offset: the library finds the program's load address and adds the two offsets.
- A per-frame hook on the main thread: the library's `sleep` replaces the one the loop calls, does its work, then calls the real one.
- A plain structure pointer to read state.
- A call to the game's own function with the right arguments, instead of writing memory directly.

### Going further

1. Strip the binary (`strip target`) and find `g_game` again from the disassembly of the code that uses it.
2. Add a second player and a list, then enumerate it from the reader.
3. Add a "server": a second program that receives the health over a socket and rejects impossible changes. Then see what your inside library can and cannot do.
4. Embed Lua in the target, expose `GetHealth()` and a restricted `Heal()`, and write the module that lifts the restriction. This is "Embedded script engines and what unlocking means" on your own code.
5. Move to real practice targets made for this: Pwn Adventure 3 (a game written to be hacked), the open-source shooter AssaultCube used by Game Hacking Academy, and open-source games such as Xonotic, SuperTuxKart or OpenTTD where you can compare your findings with the source.

### The same lab on Windows

- Build `target.c` with MSVC or MinGW (replace `sleep(1)` with `Sleep(1000)` from `windows.h`).
- Exercise 1 and 2: Cheat Engine. Scan, then "Find out what writes to this address".
- Exercise 3: ReClass.NET.
- Exercise 4: Cheat Engine's pointer scan, or x64dbg and Ghidra to follow the code.
- Exercise 5: `OpenProcess` with `PROCESS_VM_READ | PROCESS_QUERY_INFORMATION`, the module base from `EnumProcessModulesEx`, and `ReadProcessMemory`:

```python
import ctypes
import ctypes.wintypes as wt

kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
kernel32.OpenProcess.restype = wt.HANDLE
kernel32.ReadProcessMemory.argtypes = [wt.HANDLE, ctypes.c_void_p, ctypes.c_void_p,
                                       ctypes.c_size_t, ctypes.POINTER(ctypes.c_size_t)]

def open_process(pid):
    return kernel32.OpenProcess(0x0010 | 0x0400, False, pid)   # VM_READ | QUERY_INFORMATION

def read(handle, address, size):
    buffer = ctypes.create_string_buffer(size)
    done = ctypes.c_size_t()
    if not kernel32.ReadProcessMemory(handle, address, buffer, size, ctypes.byref(done)):
        raise ctypes.WinError(ctypes.get_last_error())
    return buffer.raw
```

- Exercise 7: build a DLL, load it with a small `CreateRemoteThread` and `LoadLibraryW` loader or as a proxy library, and hook `Sleep` through the import table or with MinHook.

# Game tool methods: Top games at a glance: engine, supported ways in, community tools, protection

This chapter is a map, as of 2026. For each popular game it gives the engine (which tells you which chapter of this guide applies), the ways in that the publisher supports, the main community tools, and what protects online play. Protection and policies change often, so check the current state before relying on a row.

"Supported" means the publisher provides or approves it. "Community" means widely used tools that the publisher does not provide. In online modes, community tools that touch the client are against the rules unless the row says otherwise.

### Sandbox and creation games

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

### Shooters and competitive games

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

### Online role-playing games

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

### Single-player and co-operative games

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

### Classic console games

| Game | Platform | Ways in |
|---|---|---|
| Pokémon (Game Boy to DS) | Game Boy, GBA, DS | Complete disassembly and decompilation projects, emulator Lua scripting, randomisers |
| Super Mario 64, Ocarina of Time, Majora's Mask and others | Nintendo 64 | Matching decompilations, from which native ports were built |
| Arcade games | Arcade boards | MAME with its debugger and Lua scripting |

See "Data files, saves and emulators" and the games pack.

### Platform services

| Service | What it offers |
|---|---|
| Steam | Steamworks web API (profiles, inventories, achievements, Workshop), Steam Input. ArchiSteamFarm automates card drops and account chores. See the "more games" pack |
| Discord | Rich presence and bot APIs often used for game companions |
| Twitch | Drops and extension APIs that games connect to |

### Reading the table

- A supported scripting or add-on API is always the first choice. It is stable, documented in this library for several of these games, and safe.
- The engine column tells you the method: Unity, Unreal, Java and Source 2 games each have a standard set of tools, described in their chapters.
- A kernel-level protection row means: do not experiment on that game's client at all.
- No protection listed does not mean no rules. Check the game's terms for online play.

# Game tool methods: Other engines in short

Unity, Unreal Engine and Java have their own chapters. This one gives the starting points for the other engines you will meet.

### Source and Source 2 (Valve)

- Each library exports `CreateInterface`. The game asks it for interfaces by name (`"Source2Client002"`, `"VEngineClient"`), and so can you. An interface is a C++ object with a virtual table, so "call function N of interface X" is the basic operation.
- Source 2 has a schema system that describes classes and field offsets at run time, similar in spirit to Unreal's reflection. Dumping it yields current offsets after every update.
- Entities live in an entity system and refer to each other by handles (an index plus a serial number), never by raw pointers.
- Console variables and commands are registered objects that you can enumerate.
- Files: VPK archives. Source 2 Viewer opens models, maps, materials and compiled resources. See the "more games" pack.
- Scripting: VScript (Squirrel, Lua or JavaScript depending on the game), Panorama for interfaces in Dota 2 and Counter-Strike 2. Server plugins load through Metamod:Source.

### Creation Engine (Bethesda)

- Everything is a "form" with an id, stored in plugin files (`.esm`, `.esp`, `.esl`). xEdit shows and edits them.
- Papyrus is the official script language. Compiled scripts (`.pex`) decompile well.
- Script extenders (SKSE, F4SE, SFSE) load native plugins and add Papyrus functions. The Address Library maps stable ids to function addresses for each game version, so native plugins survive updates.

### RE Engine (Capcom)

- The engine has a managed type system with full reflection data (the type database). REFramework reads it, which is why one tool supports every RE Engine game.
- REFramework exposes it to Lua: `sdk.find_type_definition("app.PlayerManager")`, `sdk.get_managed_singleton(...)`, `sdk.hook(method, pre, post)`.

### REDengine 4 (Cyberpunk 2077)

- A run-time type system describes every class and scripted function.
- redscript compiles new or replaced script functions into the game's script blob. Cyber Engine Tweaks adds a Lua console over the same type system. RED4ext loads native plugins. WolvenKit edits the archives.

### RAGE (Rockstar)

- Game scripts run in a small virtual machine and call "natives" identified by 64-bit hashes. The community keeps a database mapping hashes to names and parameters.
- Script Hook V lets a native plugin call natives from its own script thread, which makes single-player modding straightforward. FiveM exposes the same natives to Lua, JavaScript and C#.
- Files: RPF archives, opened with OpenIV or CodeWalker.

### Godot

- A project is packed into a `.pck` file, sometimes appended to the executable. GDScript is stored as bytecode or text. GDRE Tools recovers the project. Packs can be encrypted with a key compiled into the executable.
- C# Godot games ship normal .NET assemblies.

### GameMaker

- `data.win` holds everything. UndertaleModTool opens it and decompiles the scripts when the game uses the bytecode virtual machine. Games compiled with the YYC option are native code and need a disassembler.

### .NET games outside Unity (XNA, FNA, MonoGame)

- Terraria, Stardew Valley, Celeste and others are plain .NET programs. ILSpy shows near-original code. Harmony or MonoMod patch at run time. tModLoader, SMAPI and Everest are built this way.

### Script-first and web engines

- Ren'Py: `.rpa` archives and compiled `.rpyc` scripts. unrpyc restores the scripts.
- RPG Maker: MV and MZ games are JavaScript and JSON you can read directly. Older versions use Ruby scripts inside an archive.
- Electron and HTML5 games: the code is JavaScript, often inside an `app.asar` archive. Browser developer tools are the debugger.
- LÖVE: the game is a zip of Lua files appended to the executable.
- Flash: JPEXS decompiles ActionScript from `.swf` files.

### Custom engines

When nothing above applies, fall back on the general method:

1. Strings and run-time type information for names.
2. The frame loop and managers from the graphics and network calls.
3. Any embedded script engine and its native registration tables.
4. Data files before code.
5. Signatures for everything you name.

These are the steps in "Mapping a game client before you change anything".

# Game tool methods: Glossary of game tool terms

### A to D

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

### E to L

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

### M to R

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

### S to Z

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
