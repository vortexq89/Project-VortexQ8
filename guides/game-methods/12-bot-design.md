# Designing an automation: perception, decision, action

Whatever approach supplies the data (screen, memory, script API or protocol), every game automation has the same three layers. Keeping them apart is what makes a bot survive game updates, because an update normally breaks only the first and last layers.

```text
perception  ->  world model  ->  decision  ->  action
(read game)     (your data)      (logic)       (input, script call, packet)
```

## Perception and the world model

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

## Decision

### Priority list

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
    if rule[2](state) then return rule[1] end
  end
end
```

Published "action priority lists" from theorycrafting tools have exactly this shape, and many rotation add-ons and scripts are generated from them.

### Finite state machine

For activities with phases: `Idle -> MoveToNode -> Gather -> Loot -> Sell -> Idle`. Each state has an enter action, a per-tick action and transitions with conditions. Add a time limit to every state so a stuck bot leaves it.

### Behaviour tree

For larger logic. Three node kinds cover almost everything:

- Sequence: run children in order, fail when one fails.
- Selector: try children in order, succeed when one succeeds.
- Decorators: invert, repeat, time limit, cooldown.

Leaves are conditions and actions. Trees are easy to read, reuse and show on screen, which is why game studios use them for their own non-player characters.

### Utility scoring

Give every candidate action a score from the current state and take the highest. Good when many things compete (which target, which node, flee or fight) and fixed priorities become brittle.

### Planning

Goal-oriented planners search for a sequence of actions whose effects reach a goal. Useful for crafting chains, quest ordering and resource routes.

## Navigation

1. Get walkable geometry. Sources: the game's own collision data extracted from its files, geometry recorded while walking, or a simple grid for 2D games.
2. Build a navigation mesh. Recast turns triangle soup into walkable polygons given an agent radius, height, maximum slope and step height. Large worlds are built as tiles and loaded on demand.
3. Find a path. Detour runs A* over the polygons and then pulls the path tight (the funnel algorithm) to get the corner points.
4. Follow it. Steer toward the next corner, switch to the following one when close, and re-plan when the target moves or you leave the corridor.
5. Handle the rest: dynamic obstacles, doors, jumps and drops (off-mesh links), swimming and flying (3D volumes instead of a surface), and areas with a cost (prefer roads, avoid hostile zones).

The Recast and Detour documentation is in the game modding pack. Baritone (in the Minecraft pack) is a complete open example for a block world, where the "mesh" is the block grid and movement costs include breaking and placing blocks.

Stuck detection is not optional: if position has not changed for a few seconds while moving, try a jump, a strafe, a re-plan, then give up on that goal and blacklist it for a while.

## Action

- Input: key presses and clicks. Simple and limited to what a player can do.
- Script calls: the game's API or an unlocker's functions.
- Direct function calls or packets: the most exact, and the most fragile.

Whatever the method, respect the game's own timing: the global cooldown, cast times, the server's tick, and latency. Sending an action the server will reject wastes a tick and makes state drift. Track "what I asked for" separately from "what the game confirmed" and reconcile them every tick.

## Engineering practice

- Run a fixed tick (10 to 20 times a second is plenty for most games) and measure how long each tick takes.
- Log every decision with the reason. When the bot does something stupid you need to know which rule fired.
- Add watchdogs: stuck, dead, disconnected, bags full, unexpected window, whisper received. Decide what happens for each.
- Keep game-specific data (spell ids, map ids, item ids) in data files, not in code.
- Make profiles: the same engine with different rule files for different classes, routes and goals.
- Write the logic so it runs against recordings. It is the only way to refactor safely.

## Where this is welcome

Automation is normal and encouraged in games built for it: Screeps, Factorio circuits and mods, Minecraft with ComputerCraft or on your own server with Mineflayer, Roblox experiences you build, EVE Online market tools through ESI, programming games such as Bitburner, and bot competitions run by studios and universities. Single-player games are your own business. In competitive and economy-driven online games, automation is against the rules almost everywhere and affects other players. Read "How games detect tools" before deciding where to run anything.
