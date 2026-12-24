# Data files, saves and emulators

A great deal can be learned and changed without touching running code: the game's archives, its save files and, for console games, the emulator's view of the whole machine.

## Archives

Games pack assets into container files. To open an unknown one:

1. Look at the first bytes. Known signatures: `PK` zip, `1F 8B` gzip, `78 9C` or `78 DA` zlib, `28 B5 2F FD` Zstandard, `04 22 4D 18` LZ4 frame, `UnityFS` Unity bundle, `C1 83 2A 9E` Unreal package, `VPK` (bytes `34 12 AA 55`) Valve pack, `OggS`, `RIFF`, `DDS `, `\x89PNG`.
2. Run binwalk or a signature scanner over it to find embedded files.
3. Look for the index: a table of names or hashes with offset and size. It is usually at the start or the end. Names stored as hashes need a list of candidate names to reverse: collect strings from the executable and from other files.
4. Measure entropy. Text and tables are low, compressed data is high, and encrypted data is uniformly high with no structure at all.
5. If it is compressed or encrypted with something unknown, find the reader in the game: break on `CreateFileW` or `ReadFile` for that file and follow the buffer to the code that transforms it. Decompression routines are recognisable by their tables and constants.

Describe the format once you understand it, with a Kaitai Struct definition or a 010 Editor template. Then anyone can parse it, and you can generate a reader in several languages.

Community tools exist for most engines: FModel (Unreal), AssetRipper and AssetStudio (Unity), Source 2 Viewer (Valve), GDRE Tools (Godot), UndertaleModTool (GameMaker), CASC and MPQ libraries (Blizzard games), BSA and BA2 tools (Bethesda), QuickBMS scripts for hundreds of others.

## Save files

- Text formats (JSON, XML, INI, Lua tables) can be edited directly.
- Binary saves: change one thing in the game, save again, and compare the two files. A difference of a few bytes is your value. Many bytes changing at once suggests compression or encryption, or a checksum.
- Checksums: a 4-byte value that changes whenever anything else changes. Try CRC32, Adler-32 and simple sums over the rest of the file first. If none fits, find the save routine in the game and read how it is computed.
- Encryption: single-player games often use a fixed key stored in the executable. Find the save routine and follow the buffer.
- Serialisation frameworks leave traces: .NET `BinaryFormatter` starts with `00 01 00 00 00 FF FF FF FF`, Unreal save games start with `GVAS`, Unity `PlayerPrefs` live in the registry or a plist.
- Cloud saves and online-validated progress cannot be changed this way: the server keeps the truth.

## Tables that drive the game

Most balance data sits in tables: item stats, drop rates, spell effects, level curves. They are often plain (CSV, JSON, SQLite, Unreal data tables, Unity ScriptableObjects, the DB2 files of World of Warcraft). Reading them explains mechanics exactly, which is how wikis and simulators get their numbers. This is data mining, and for most games it needs no code analysis at all.

## Emulators as analysis tools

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

## Decompilation projects

Communities have rebuilt complete, matching source code for many classic games (Super Mario 64, several Zelda and Pokémon titles, and many more). They are the best worked examples of large-scale reverse engineering:

- The goal is source that compiles to the identical binary, which proves the code is right.
- Tools: splat (split a ROM into code and data), decomp-toolkit (GameCube and Wii), asm-differ and objdiff (compare your compiled function with the original), decomp.me (collaborate on single functions), m2c (first-pass decompiler for MIPS and PowerPC).
- The repositories contain the code but not the assets. You supply your own copy of the game.

The splat and decomp-toolkit documentation is in the game modding pack.

## Order of work for an unknown file

1. Identify it by signature and by tool.
2. Diff two versions that differ in one known way.
3. Map the structure in a hex editor template.
4. Only then open the code that reads it.
