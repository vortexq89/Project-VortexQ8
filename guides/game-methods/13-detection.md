# How games detect tools

Anyone who builds or uses game tools should understand how protection works: it decides what is safe to run where, it explains bans, and it is the other half of the craft if you ever build a game yourself. This chapter describes what protection systems look at. It does not explain how to hide from them.

## The layers

1. Client integrity: code in the game and its protection library checks the game process.
2. Kernel driver: a driver watches the whole machine while the game runs.
3. Server validation: the server refuses impossible requests.
4. Server analysis: statistics and machine learning over what players do.
5. People: player reports, replay review, investigations.

The first two can be studied by anyone with the client, so studios treat them as a filter and a source of evidence. The last three are invisible from the client and catch what the first two miss.

## What client-side checks look at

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

## Kernel anti-cheat

Easy Anti-Cheat, BattlEye, Riot Vanguard, Ricochet (Call of Duty), EA Javelin and others install a driver.

- It filters handle creation, so ordinary programs cannot open the game's memory at all.
- It sees every driver that loads and blocks ones known to be abusable.
- It can inspect any process and the kernel itself.
- Some load at boot (Vanguard) to be sure nothing was there first. Several now require Secure Boot and a TPM, so the boot chain can be attested.
- Against hardware that reads memory from a second machine (DMA cards), they rely on the IOMMU, firmware checks and device fingerprints.

The cost is that the driver is powerful software on your machine, and that these games generally do not run in virtual machines and often not on Linux.

## Server-side validation

The strongest protection is not to trust the client:

- Simulate movement on the server and correct the client when it disagrees.
- Check range, line of sight, cooldowns and resources for every action.
- Send the client only what it needs. If the client never receives enemy positions behind walls, no wall hack can show them.
- Limit rates. Humans have a ceiling on actions per second.

## Server-side analysis

- Statistics: reaction times, aim paths, accuracy, hours played without a break, identical paths walked for days, perfect timing of rotations, trades that only make sense for gold sellers.
- Models trained on confirmed cases that score every match or session. Valve's VACnet is a public example.
- Traps: objects or players that a legitimate client never shows, so only a tool reading memory reacts to them.
- Link analysis: accounts sharing payment methods, addresses, hardware or trade partners.
- Delayed action: bans go out in waves weeks after detection, so tool authors cannot tell which change was noticed.

## What the consequences are

- Account closure, often for all accounts linked to the machine, sometimes with a hardware ban. Appeals rarely succeed.
- Purchases are lost. Terms of service allow this.
- Legal action against sellers. Courts in the United States ruled for Blizzard against the makers of the Glider bot (MDY Industries, 2010) and against Bossland (2017), and for Bungie against a cheat seller (2024). German courts ruled against Bossland as well. South Korea made creating and distributing game hacks a criminal offence.
- Security risk to you. Free cheats and "cracked" bots are one of the most common carriers of password stealers. A tool that needs your anti-virus switched off and administrator rights can take everything on the machine.

## Deciding where to run things

| Situation | Risk |
|---|---|
| Single-player or offline mode, no protection running | None to others. Check the game's terms if it matters to you |
| Games with official mod or script support, within its limits | None |
| A private server you run yourself for testing | None to others. Check the licence of the server software and client |
| Read-only tools on an online game (log parsers, overlays using official data) | Usually tolerated when they use only what the game exposes. Read the policy |
| Memory reading, injection or automation on a live online game | Against the rules nearly everywhere. Expect a ban eventually |

Practical habits: learn on single-player games and practice targets, keep protection software off your analysis machine by not installing those games there, and never test on an account you would mind losing.

## If you build a game

1. Decide everything important on the server.
2. Never send the client data the player should not have.
3. Validate every request against server state.
4. Log enough to analyse behaviour later.
5. Add client integrity checks last. They raise the cost of cheating but are not a foundation.
6. Give players a legitimate way to extend the game (add-ons, mods, an API). People who can do what they want within the rules have less reason to go outside them.
