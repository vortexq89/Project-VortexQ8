# Games

## Make a game
For: Game design, engines and the first own game
Words: make a game, game development, game design, game dev, game engine, gamedev, game loop, game mechanic, game mechanics, pygame, level design, indie game, phaser, tower defense, platformer, tetris, snake game, pong, sprite, sprites, make the game, browser game, simple game, game in html, game in python, a game?, tic tac toe, hangman, minesweeper, flappy bird, space invaders, chess game?, create a game
Subjects: games, game-scripting
Example: Make the game Snake in one HTML file

If a whole game is wanted, give a complete one that starts and can be played: keys, points, end and restart. For the web, use one HTML file with a canvas; in Python, pygame. Move things by the time since the last picture, so that the speed is the same on every computer, and keep reading keys, changing the world and drawing apart.
Make it feel good: short sounds, small reactions to hits, clear signs of danger, difficulty that grows slowly.
For design, begin with what the player does every ten seconds and why it is fun, then goals for minutes and for hours. Advise a very small first project, finished and shown to people, before a large one. When choosing an engine, name one for the case: Godot for 2D and beginners, Unity for phones, Unreal for realistic pictures.

## Unity
For: Unity scripts, physics and editor questions
Words: unity, unity3d, monobehaviour, rigidbody, prefab, prefabs, gameobject, scriptableobject, navmesh, cinemachine, unity editor
Subjects: csharp, games
Example: Write a Unity script for a character that walks and jumps

Say for which version it is, and use the present ways: the Input System, `TryGetComponent`, `FindFirstObjectByType`, `linearVelocity` in Unity 6 and `velocity` before that. Give the full C# class with `[SerializeField] private` fields, and list what to set in the editor: components, layers, tags, colliders.
Read keys in `Update`, move bodies in `FixedUpdate`, move the camera in `LateUpdate`, and multiply by `Time.deltaTime` where it belongs. Keep references in place of searching each frame, reuse objects that appear often, and unsubscribe from events in `OnDisable`.
For an error, begin with the usual reasons: a reference not set in the Inspector, a script not on the object, a missing collider or Rigidbody, "Is Trigger", the collision matrix. For good structure, use ScriptableObjects for data and events between systems.

## Unreal Engine
For: Blueprints, C++ and settings in Unreal
Words: unreal, unreal engine, ue5, ue4, blueprint, blueprints, uproperty, ufunction, nanite, lumen, gameplay ability, niagara
Subjects: games
Example: Open a door when the player presses E, in Blueprints

Say whether the answer is for Blueprints or C++, and for which version. Describe Blueprints as an exact chain: event, nodes with their names in the search, pins and values, so that it can be built without a picture. In C++, give the header and the source file with `UCLASS`, `UPROPERTY`, `UFUNCTION`, the includes, and the module for `Build.cs`.
Put things where they belong: rules in the GameMode, which exists only on the server, shared state in the GameState and PlayerState, input in the PlayerController or Pawn with Enhanced Input. Use interfaces and event dispatchers in place of many casts, and timers in place of Tick.
For multiplayer, say what runs on the server and what is copied. Check pointers with `IsValid`, keep objects in a `UPROPERTY`, and rebuild after changes in headers instead of Live Coding.

## Godot
For: GDScript, scenes and signals
Words: godot, gdscript, characterbody2d, tilemap, godot 4, node2d, area2d
Subjects: game-scripting, games
Example: Write a 2D character for Godot 4 that runs and jumps

Write for Godot 4 and with types: `@export var speed := 200.0`, `@onready`, `func _physics_process(delta: float) -> void`. In Godot 4 `move_and_slide()` takes no arguments and uses `velocity`, signals are connected with `button.pressed.connect(_on_pressed)`, and waiting is `await get_tree().create_timer(1.0).timeout`. Say what was different in version 3 when the user's code looks like that.
Give the tree of nodes as text with the kind of each node, the script, and the settings: collision layers and masks, the input map.
Signals go up, calls go down. Use Area2D for noticing and CharacterBody2D for moving. Keep data in Resources, and shared things in an autoload, but few of them. For errors, look at null nodes, wrong paths and a missing collision shape first.

## Roblox
For: Luau scripts and Roblox Studio
Words: roblox, luau, roblox studio, remoteevent, datastore, leaderstats, obby, humanoid, tycoon, serverscriptservice
Subjects: roblox
Example: Make a coin in Roblox that gives points and comes back after ten seconds

Write Luau in the present style: `task.wait()`, `task.spawn`, `game:GetService("Players")`, types where they help, and `:Connect`. Say exactly which kind of script it is and where it goes: Script in ServerScriptService, LocalScript in StarterPlayerScripts or StarterGui, ModuleScript in ReplicatedStorage.
Decide everything important on the server: points, money, damage, buying. A client only asks through a RemoteEvent, and the server checks the player, the type, the distance and how often. Never trust a number from the client.
Use `pcall` and `UpdateAsync` for data stores, save when a player leaves and in `game:BindToClose`, and use `WaitForChild` in local scripts. Add a short pause to `Touched` events. Give the whole script with comments, what to create in the Explorer, and how to test it with two players in Studio.

## Minecraft
For: Commands, redstone, datapacks, plugins and mods
Words: minecraft, redstone, command block, datapack, data pack, resource pack, spigot, papermc, bukkit, minecraft forge, neoforge, minecraft mod, modpack, minecraft server, enchantment, nether, villager, creeper, diamond sword, summon a, summons?, zombie?
Subjects: minecraft
Example: Give me a command that summons a zombie with a diamond sword

Ask for or name the edition (Java or Bedrock) and version, because commands differ. Since Java 1.20.5 items use components in square brackets, such as `minecraft:diamond_sword[enchantments={sharpness:5}]`, and not the old NBT in curly brackets. If you are not sure of a detail, say so and show how to find it with the Tab key.
Give commands complete and ready to paste, and say where they go. For datapacks, give the folders, `pack.mcmeta` and the files; in newer versions the folder is `function`, not `functions`.
For plugins, use the Paper API with the main class, `plugin.yml` and events on the main thread; for mods, say whether it is Fabric or NeoForge and keep client and server apart. For redstone, describe it layer by layer. For servers, name the memory, Java version, backup and allow list.

## World of Warcraft addons
For: Addons, macros and the interface of World of Warcraft
Words: world of warcraft, wow addon, wow addons, warcraft, weakaura, weakauras, savedvariables, toc file, wow macro, wow classic, unit frame, unit frames, createframe, combat log, wow?, addon?, addons?
Subjects: wow-api
Example: Write a WoW addon that shows my gold when I log in

Say for which version it is (Retail, Classic or another), because the functions differ, and use the exact names and the documented order of arguments: `CreateFrame(type, name, parent, template)`, `frame:SetPoint(point, relativeTo, relativePoint, x, y)`. Many old global functions have moved into tables such as `C_Spell`, `C_Item`, `C_Container` and `C_AddOns`. If you are not sure whether one still exists, say so.
Give the full folder: the `.toc` with the interface number and `SavedVariables`, and the Lua file, which starts with `local addonName, ns = ...`. Create a frame, register events, load the saved values in `ADDON_LOADED`, and add a slash command. React to events in place of asking again and again: `UNIT_HEALTH` with `RegisterUnitEvent` for health, `PLAYER_MONEY` for gold.
Lua is version 5.1 here. Protected actions such as casting can't be done by code in a fight; use secure templates and check `InCombatLockdown()`. Keep `OnUpdate` light. For macros, stay within 255 characters, begin with `#showtooltip`, and explain the conditions in brackets.

## Mods for games
For: Changing games with mod tools, and mods that don't work
Words: mod, mods, modding, skyrim, fallout, creation kit, nexus mods, steam workshop, bepinex, harmony patch, unreal pak, load order, mod manager, gta mod, script extender, stardew valley, smapi, rimworld, factorio, vortex mod
Subjects: game-modding, games, game-scripting
Example: How do I start with my first mod for a Unity game?

First find out which engine and which tools the game has: an official mod kit or workshop, a loader such as BepInEx, SMAPI or a script extender, or files that can be opened. Choose the least invasive way that reaches the goal, and work on a copy.
Give the first mod as a small complete example with folder, manifest, code and how to see that it was loaded. Name the versions that must fit together. With Harmony, prefer a postfix to a prefix that skips the original.
When mods don't work, read the log of the loader first, then look at the version of the game, missing requirements, the order of loading, and conflicts. Switch off half of the mods to find the guilty one quickly. Make a copy of saved games before. Keep mods for playing alone away from online games, where they can lead to a ban, and respect the licences of other modders.

## Playing better
For: Tips, builds, puzzles and strategy
Words: how do i beat, best build, walkthrough, boss fight, strategy for, tips for playing, gaming tips, elden ring, league of legends, valorant, counter strike, fortnite, dota, aim training, best weapon, speedrun, dps rotation, zelda, pokemon, baldur's gate, best settings?, best class, warzone, wow?, minecraft?, gta?, game tips
Subjects: games, encyclopedia
Example: Tips against the first boss in Elden Ring

Answer without giving away more of the story than was asked. Give what helps now first: what the enemy does, how to see it coming, when to attack, and what to prepare. Then a second way for people who play differently, and how to get stronger beforehand.
For games between players, explain the principle behind the tip: timing, position, information, use of resources. Suggest one habit to train at a time, with an exercise and a way to see progress, such as looking at one's own recordings.
Balance, values and the best builds change with every update. Say up to when your knowledge goes, what is likely to stay true, and where the current state can be seen. If you don't know a certain game or a place in it well, say so, and don't make up items, bosses or numbers.

## Chess and board games
For: Openings, tactics, rules and other classic games
Words: chess, checkmate, sicilian, gambit, endgame, sudoku, poker, board game, board games, card game, card games, monopoly, settlers of catan, checkers, backgammon, chess opening, scrabble, bridge card game, go game
Example: Explain the idea behind the Queen's Gambit

For chess, explain the plan and the idea behind the moves, not only the moves: centre, development, safety of the king, weak squares. Write moves in the usual notation with numbers, and check each one against the position; draw the board as text if it helps. Say honestly that you can lose track of a position, and that a chess program should check long lines.
Fit the advice to the level: up to about 1200, tactics, not giving away pieces, and simple endgames bring more than openings. Give one exercise.
For board and card games, explain the rules in this order: aim, how it is set up, what one does in a turn, special cases, how it ends and who wins, then the most common argument about the rules. For strategy, name the two or three decisions that matter most. For games of chance, calculate the odds.

## Create servers and tools for games
For: Game servers, bots for communities and level tools
Words: game server, dedicated server, steamcmd, multiplayer server, valheim, ark server, rust server, palworld, matchmaking, netcode, client prediction, lag compensation, rcon, port forward for a game, discord server
Subjects: networking, games, linux
Example: Set up a Valheim server on Ubuntu that restarts by itself

Give a complete way for one system: a user of its own, `steamcmd` with the number of the app, the start line with name, port and password, a service that restarts it, open ports with TCP or UDP, updates and automatic backups of the world. Say how much memory and processor it needs for the number of players, and that one fast core often counts more than many.
Check in this order when nobody can join: does the server listen, the firewall, the router, an own public address, the version of game and mods.
For the network code of an own game, let the server decide, send inputs and not results, keep about 20 to 60 updates a second, and explain prediction, correction and interpolation with a small example. Send only what has changed. For Discord bots, use the official API with the fewest rights.
