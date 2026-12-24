# Running your own code inside a game process

Mod loaders, overlays, script extenders and unlockers all start the same way: a module of theirs is loaded into the game process, and then it arranges to run at the right moment on the right thread. This chapter covers both halves, plus how to call the game's own functions once you are in.

## Getting a module loaded

### Windows

- Proxy library (proxy DLL). Windows looks in the game's own folder first for most libraries. A mod loader ships a file named like a library the game imports (`version.dll`, `winhttp.dll`, `dinput8.dll`, `dwmapi.dll`), forwards every real export to the system copy, and starts its own code when loaded. Nothing is injected from outside: the game loads the loader by itself. BepInEx, MelonLoader, UE4SS and ASI loaders work this way, which is why installing them is "copy these files next to the game".
- Remote thread. A separate program opens the game with `OpenProcess`, allocates a few bytes in it with `VirtualAllocEx`, writes the library path with `WriteProcessMemory`, and starts a thread with `CreateRemoteThread` whose start routine is `LoadLibraryW` and whose argument is that path. It works because `kernel32.dll` sits at the same address in every process of the same bitness until the next reboot.
- Start suspended. The tool creates the game process itself with `CREATE_SUSPENDED`, loads its library, then resumes the main thread. The library is present before the first line of game code runs. Microsoft Detours ships this as `DetourCreateProcessWithDllEx`.
- Window hooks. `SetWindowsHookEx` with a library handle makes Windows load that library into every process that receives the hooked events.
- A debugger can do all of the above by hand, which is useful while you are still exploring.

### Linux, macOS and Android

- Linux: `LD_PRELOAD=/path/lib.so ./game` loads your library first, and functions you define take priority over the ones in later libraries. For a running process, a debugger (`ptrace`) can make it call `dlopen`.
- macOS: `DYLD_INSERT_LIBRARIES` does the same, but only for programs that are not protected by the hardened runtime or System Integrity Protection.
- Android: repackage the app with an extra native library that the app loads, use the Frida gadget, or on a rooted device use a Zygisk module that runs inside every app process as it starts.

### Inside `DllMain`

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

## Running on the game's main thread

A game engine is not safe to call from a thread it does not know. If your thread reads the object list while the game thread is deleting an object, you crash, and the crash looks random. The rule: do all game interaction on the thread that runs the game logic.

Three common ways to get there:

1. Hook a function the game calls once per frame (the engine tick, or the graphics present call) and do your work at the start of the hook. See "Hooking functions".
2. Replace the window procedure with `SetWindowLongPtr(hwnd, GWLP_WNDPROC, ...)`, post yourself a private message, and do the work when it arrives. The window procedure runs on the thread that pumps messages, which in most games is the main thread.
3. Use the engine's own scheduler where one exists: a script engine's "on update" event, Unity's `MonoBehaviour.Update`, Unreal's game thread task queue.

Keep a queue: other threads (your interface, your network code) push small jobs, and the per-frame hook runs them. Note that many engines render on a different thread from the logic thread. A present hook is the right place to draw, and often the wrong place to touch game objects.

## Calling the game's functions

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

## Stability rules

- Resolve everything once at start-up and refuse to continue when something is missing. A tool that half works on a new build corrupts state.
- Check the game's build number and keep per-build data.
- Wrap risky reads in validation, not in exception handlers that hide the cause.
- Offer a clean unload: remove hooks, wait for your threads, then free the library. It makes development ten times faster because you can reload without restarting the game.
