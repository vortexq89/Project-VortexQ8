# Hooking functions: making the game call you

A hook redirects a call so that your function runs instead of, before or after the original. Hooks are how tools observe events (a spell was cast, a packet arrived, a frame is about to be shown) and how they change behaviour. There are five kinds. Each has a different reach and leaves a different trace.

## Inline hook (detour) and its trampoline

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

## Virtual table hook

A C++ object with virtual functions starts with a pointer to a table of function pointers. Replace one entry and every virtual call to that function on objects of that class goes to you.

- Variant: copy the whole table, change your copy and point one object at the copy. Then only that object is affected.
- No code bytes change, only data.
- It only catches calls made through the table. Direct calls the compiler resolved at build time are not affected.

## Import table hook

A module calls functions in other libraries through its import address table. Replace the entry for, say, `recv` and every call from that one module to `recv` goes to you. Calls from other modules, and calls to addresses obtained through `GetProcAddress`, are not affected. This is the least invasive hook and is enough for many logging jobs.

## Breakpoint hook

Set a hardware breakpoint in the debug registers (four per thread) and install a vectored exception handler. When the address executes, your handler receives the full register state and can change it. Not a single byte of the game changes. Limits: four addresses, per thread, and slower than a jump.

## Mid-function hook

Sometimes the value you want exists only in the middle of a function, in a register. A mid-function hook jumps out at that instruction, saves every register into a context structure, calls your code with it, restores the registers and continues. SafetyHook provides this as `MidHook`.

## Hooks for drawing and input

An in-game overlay draws inside the game's own frame:

- Direct3D 11 and 12: hook `IDXGISwapChain::Present` (entry 8 in the swap chain's table) and `ResizeBuffers` (entry 13). To get the table without knowing anything about the game, create a temporary device and swap chain of your own, read the table address from it and release it. All swap chains share one table.
- Direct3D 9: `EndScene` (entry 42) and `Reset` (entry 16) of the device.
- OpenGL: `wglSwapBuffers` exported by `opengl32.dll`.
- Vulkan: write a Vulkan layer, the supported way to sit between an application and the driver, or hook `vkQueuePresentKHR`.

In the hook, draw with the game's own device. Dear ImGui is the usual choice for menus. Release everything that refers to the back buffer in `ResizeBuffers` or `Reset`, or the game fails when the window changes size.

For input, subclass the window procedure to see keyboard and mouse messages before the game, and decide whether to pass each on. Games that read raw input or XInput need hooks on `GetRawInputData` or `XInputGetState` instead.

## Choosing

| Need | Use |
|---|---|
| See or change every call to a function | Inline hook |
| A function that is only reached through an interface | Virtual table hook |
| Calls to the operating system or to another library | Import table hook |
| No changes to code at all, a few addresses | Breakpoint hook |
| A value in the middle of a function | Mid-function hook |
| Draw on the screen | Present hook |

## Common mistakes

- Wrong signature. Check each parameter against the disassembly of a caller.
- Doing slow work in a hook that runs thousands of times a second. Queue it.
- Calling the hooked function from inside the hook without going through the trampoline: endless recursion.
- Leaving hooks installed while unloading the library: the next call jumps into freed memory.
- Hooking something another tool already hooked. Two inline hooks on one function work only when installed and removed in strict order.

Every kind of hook leaves a trace that integrity checks can find. "How games detect tools" explains what protection software looks at.
