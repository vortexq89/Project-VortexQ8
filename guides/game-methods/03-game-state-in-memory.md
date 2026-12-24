# Finding and reading game state in memory

A game keeps the world in objects on the heap. To read them reliably you need three things: the address of one object, the layout of its fields, and a path from a fixed place to that object that works after every restart.

## Finding a value with scans

1. Scan the process for the value you see (health 100). There will be millions of hits.
2. Change the value in the game (take damage) and scan again within the previous hits for the new value. Repeat until a handful remain.
3. If you do not know how the value is stored, use an "unknown initial value" scan and filter by "changed", "unchanged", "increased" or "decreased".

Things that hide a value from a naive scan:

- Type. Health may be a 4-byte integer, a float, a double, or a fraction of a maximum.
- Scale. A displayed 75% may be stored as 0.75 or as 7500.
- Obfuscation. Some games store `value XOR key` or keep two copies and compare them. Scan for "changed" and "unchanged" only, then look at the code that reads the result.
- Copies. The interface often holds its own copy. Changing it changes the number on screen and nothing else. The real one is the one the game logic writes to.

## From an address to a structure

The address you found is `object + field offset`. Ask the debugger what accesses it. You will see an instruction like `mov eax, [rcx+0x1A8]`: the object starts at the value of `rcx`, and the field offset is `0x1A8`.

Open the object's start in a structure viewer such as ReClass.NET and label what you recognise:

- Offset 0 is usually a pointer into the game module: the virtual function table. It identifies the class (see run-time type information in "Mapping a game client").
- Three floats in a row that change when you move are a position. A fourth nearby is often the facing angle.
- Pointers to readable text are names.
- Current and maximum values tend to sit next to each other.
- Compare two objects of the same class side by side. Fields that differ are data, fields that match are type information.

## From a structure to a stable path

The object is allocated fresh each session, so its address changes. Something fixed must point to it, directly or through other objects. A typical path:

```text
game.exe + 0x2A4F1B8        -> pointer to the object manager (a global)
[that] + 0x18               -> pointer to the local player object
[that] + 0x1A8              -> health
```

Two ways to find the path:

- Trace it in code. Find who passed `rcx` to the function you broke in, and repeat upwards until the value comes from a global: an instruction like `mov rax, [rip+0x2A4F1B8]` relative to the module. This is exact and teaches you the structure names.
- Pointer scan. Let the scanner search for chains of pointers that end at your address, restart the game, and keep only chains that still work. This is quick but tells you nothing about meaning, and such chains break more easily.

## Lists of objects

Games store many objects in a container held by a manager. Recognise the common shapes:

- Array of pointers with a count next to it: `[begin, end]` or `[data, count, capacity]`.
- Linked list: each object holds a `next` pointer at a fixed offset, and the manager holds the first.
- Hash table keyed by an object id or GUID: an array of buckets, each a short list.
- Chunked array: an array of pointers to fixed-size blocks, used by Unreal Engine for all objects.

Each object carries a type field or a virtual table that tells players from monsters from items. Read the list once per tick, filter by type, then read only the fields you need.

## Reading safely

- From outside, read a whole structure with one call and decode it locally. One call per field is slow and can observe the object half updated.
- Check every pointer before following it: not null, inside a committed memory region, and aligned.
- Objects die. Re-read the list every tick instead of keeping addresses for seconds.
- From inside the process, read on the game's main thread (see "Running your own code inside a game process") so the data is not changing under you.

## World to screen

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
