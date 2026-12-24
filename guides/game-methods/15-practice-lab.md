# Practice lab: every step on a program you compile yourself

The methods in this guide are easiest to learn on a target where nothing can go wrong and you can check your answers against the source. This lab builds a tiny "game" and then finds its data, reads it from outside, finds a signature, and runs code inside it that calls one of its functions. It uses Linux and standard tools. The same steps on Windows are listed at the end. The three source files are in the `lab` folder next to this guide.

## The target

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

## Exercise 1: find the value by scanning

Run `./target` in one terminal. In another, attach scanmem to it, enter the health you see, wait for it to change, enter the new value, and repeat until one address is left. That address is on the heap and will be different on every run.

## Exercise 2: find what writes it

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

## Exercise 3: map the structure

Dump the object and label it:

```text
(gdb) x/10xw 0x564def6852a0
+0x00  00000001                      id
+0x04  40000000 00000000 00000000    x = 2.0, y, z   (floats)
+0x10  00000048                      health = 72
+0x14  00000064                      max_health = 100
+0x18  6f726548 00000000 ...         "Hero"
```

## Exercise 4: find a stable path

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

## Exercise 5: read it from outside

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

## Exercise 6: write a signature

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

## Exercise 7: run code inside and call a game function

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

## Going further

1. Strip the binary (`strip target`) and find `g_game` again from the disassembly of the code that uses it.
2. Add a second player and a list, then enumerate it from the reader.
3. Add a "server": a second program that receives the health over a socket and rejects impossible changes. Then see what your inside library can and cannot do.
4. Embed Lua in the target, expose `GetHealth()` and a restricted `Heal()`, and write the module that lifts the restriction. This is "Embedded script engines and what unlocking means" on your own code.
5. Move to real practice targets made for this: Pwn Adventure 3 (a game written to be hacked), the open-source shooter AssaultCube used by Game Hacking Academy, and open-source games such as Xonotic, SuperTuxKart or OpenTTD where you can compare your findings with the source.

## The same lab on Windows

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
