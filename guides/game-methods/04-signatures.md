# Signatures and offsets that survive updates

Every patch moves code and data. A tool that stores raw offsets dies on patch day. A tool that stores how to find them again usually keeps working. This chapter explains the two techniques: byte signatures and reading offsets out of instructions.

## What a signature is

A signature is a sequence of bytes taken from the code of a function, with wildcards for the bytes that change between builds.

```text
48 8B 05 ?? ?? ?? ??    mov rax, [rip+disp32]     the 4 displacement bytes change
48 85 C0                test rax, rax
74 ??                   jz  short                 the jump distance may change
48 8B 48 ??             mov rcx, [rax+field]      the field offset may change
E8 ?? ?? ?? ??          call rel32                the 4 distance bytes change
```

Bytes that encode *what* an instruction does (opcodes, register choices) are stable as long as the source and compiler settings stay the same. Bytes that encode *where* something is (displacements, call distances, immediate addresses, structure offsets) change. Wildcard the second kind.

## Writing a good one

1. Start at a place with character: an unusual constant, a rare instruction, a specific order of calls. Function prologues (`48 89 5C 24 08 57 48 83 EC 20`) are shared by thousands of functions and identify nothing.
2. Extend until the pattern matches exactly once in the module. Test this, do not assume it.
3. Keep it short. Every extra instruction is another chance for the compiler to shuffle things next patch. 12 to 24 bytes is typical.
4. Prefer a signature inside the function you want, but one in a caller that leads to it by a `call` also works: match the caller, then follow the call.

A scanner is a loop over the module's code section comparing bytes and skipping wildcards. Scan only executable sections and only once at start-up, then cache the results.

## Turning a match into an address

x64 code refers to globals and functions relative to the instruction pointer. To get the real target from a matched instruction:

```text
target = address of the instruction + length of the instruction + signed 32-bit displacement
```

- `48 8B 05 d1 d2 d3 d4` (`mov rax, [rip+disp]`): 7 bytes long, displacement at byte 3. `target = match + 7 + disp`.
- `48 8D 0D d1 d2 d3 d4` (`lea rcx, [rip+disp]`): same arithmetic.
- `E8 d1 d2 d3 d4` (`call`): 5 bytes long, displacement at byte 1. `target = match + 5 + disp`.

This is how one signature in a small accessor function gives you a global such as the object manager.

## Reading structure offsets from code

Field offsets change when developers add a member to a class. Rather than hard-coding `0x1A8`, find an instruction that uses the field and read the offset from it.

```text
8B 81 ?? ?? ?? ??       mov eax, [rcx+disp32]
```

Match the surrounding code, then read the 4 bytes at match + 2. Tools called "offset dumpers" are collections of such patterns that print a fresh header file after every patch.

## Anchors that are even more stable

- Strings. A function that logs `"Failed to load terrain chunk %d"` can be found by locating the string in the data section and then the code that refers to it. Text survives patches better than code.
- Exports and imports. The address of a call to `recv` or `IDXGISwapChain::Present` is found through the import table.
- Reflection data. In Unity IL2CPP, Unreal Engine and Source 2, the engine itself stores class names, field names and offsets. Ask the engine instead of scanning: see the Unity and Unreal chapters. This needs no signatures for game classes at all, only a few for the engine's own tables.

## After a patch

When a signature stops matching:

1. Open the old and the new build in a binary diffing tool (BinDiff, Diaphora, ghidriff, or Ghidra's Version Tracking). Functions are matched by structure, so you get the new address of each old function you had named.
2. Look at why the signature broke: a new instruction in the middle, a different register, a changed constant. Rewrite it around the part that stayed.
3. If many broke at once, the compiler or its settings changed. Rebuild signatures from string and reflection anchors first, then the rest.

Keep a small file per build with the build number, each name, its signature and the resolved offset. It is the changelog of your understanding, and it makes the next patch a routine job.
