# How game tools work: the five approaches

Every trainer, bot, overlay, mod loader and "unlocker" is built on one of five approaches, or a mix of them. Knowing which one a tool uses tells you what it can see, what it can do, how often it breaks, and how a game can notice it.

## 1. Screen and input

The tool looks at the picture the game draws and presses keys or moves the mouse, like a person would.

- Seeing: screenshots, template matching (find a small picture inside the screen), colour checks at fixed pixels, text recognition.
- Acting: synthetic input, for example `SendInput` on Windows, or a tap sent through ADB to a phone or emulator.
- Strengths: needs no knowledge of the game's internals and touches no game memory. Works on consoles through a capture card, on phones and on cloud gaming.
- Weaknesses: slow (tens of milliseconds for each look), breaks when the interface or resolution changes, and it cannot see what is not drawn.
- Open tools that work this way: PyAutoGUI, Airtest, MaaFramework.

## 2. Reading memory from outside

A separate program opens the game process and reads its memory. On Windows this is `OpenProcess` and `ReadProcessMemory`, on Linux `process_vm_readv` or `/proc/<pid>/mem`, on macOS `task_for_pid` and `mach_vm_read`.

- Seeing: exact values such as positions, health, cooldowns and the list of nearby objects, even when they are off screen.
- Acting: usually still by input, sometimes by writing a value back.
- Strengths: fast and exact. The tool is a normal program, so a crash in it does not crash the game.
- Weaknesses: you must find where the data is (see "Finding and reading game state in memory"), and addresses move with every build of the game.

## 3. Code inside the game process

The tool loads a module into the game. Now it shares the game's address space: it can read memory with plain pointers, hook functions, call the game's own functions and talk to the script engine.

- This is how mod loaders work (BepInEx, MelonLoader, UE4SS, REFramework, Reloaded-II), how in-game overlays draw, and how an unlocker works.
- Strengths: the most powerful approach. Anything the game can do, the tool can ask the game to do.
- Weaknesses: the most work, a mistake crashes the game, and it is the approach that protection software looks for first.

## 4. Speaking the network protocol

The tool does not run the game at all. It connects to the server and sends the same packets a real client would (a "headless client"), or it sits between client and server as a proxy.

- Strengths: light enough to run hundreds of copies, no graphics needed.
- Weaknesses: you must reverse engineer the whole protocol, including login and encryption, and keep up with every change. The server still checks what you send.
- Open example: Mineflayer for Minecraft.

## 5. Official interfaces

Many games offer a supported way in: an add-on API (World of Warcraft, The Elder Scrolls Online), a script API (Minecraft Bedrock, Roblox), a web API (EVE Online ESI, Roblox Open Cloud), log files, or a mods folder.

- Strengths: stable, documented, allowed.
- Weaknesses: you can only do what the publisher chose to expose. The gap between this and approach 3 is exactly what an unlocker sells.

## Choosing

| Question | Screen and input | Outside memory | Inside the process | Protocol | Official |
|---|---|---|---|---|---|
| Work to start | low | medium | high | very high | low |
| Sees hidden state | no | yes | yes | yes | partly |
| Breaks on a game update | sometimes | usually | usually | usually | rarely |
| Can crash the game | no | no | yes | no game | no |
| Allowed by the game's rules | often not | usually not | usually not, except approved mod loaders | usually not | yes |

Start with the lowest row of effort that can do the job. A fishing bot needs approach 1. A damage meter needs approach 5 if the game writes a combat log. Only reach for approach 3 when the job truly needs it, and read "How games detect tools" before you run anything on an account you care about.
