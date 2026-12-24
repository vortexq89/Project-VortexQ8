# Unreal Engine games: names, objects and reflection

Unreal Engine keeps a description of every class, property and function available at run time, because its editor, Blueprint scripting, networking and save system all depend on it. Shipped games still contain it. Once you find three global tables you can list every class in the game with every field offset, without reversing each class by hand.

## The three roots

| Root | What it is | What it gives you |
|---|---|---|
| Name pool (`GNames`, `FNamePool`) | Every identifier used by the engine, stored once | Turns the number inside an `FName` into text |
| Object array (`GUObjectArray`, `GObjects`) | Every live `UObject` | Enumerate all objects, classes and functions |
| World (`GWorld`) | Pointer to the current `UWorld` | The level, its actors and the players |

They are globals in the game executable. Tools find them by signature (see "Signatures and offsets that survive updates") or by strings near the code that uses them. The engine version is in the executable's file properties and decides the exact layouts below.

## The memory layout of a `UObject`

Every engine object starts with the same header (64-bit, Unreal Engine 4 and 5):

```text
0x00  pointer to the virtual function table
0x08  ObjectFlags      (32-bit)
0x0C  InternalIndex    (32-bit, position in the object array)
0x10  ClassPrivate     (UClass*, the object's class)
0x18  NamePrivate      (FName: 32-bit index into the name pool, 32-bit number)
0x20  OuterPrivate     (UObject*, the object that contains this one)
```

An object's full name is its class name followed by the chain of outers: `BlueprintGeneratedClass /Game/Characters/BP_Player.BP_Player_C`.

## Names

- Engine 4.23 and later: the pool is a set of large blocks. An `FName` index encodes a block number in its upper 16 bits and an offset inside the block in its lower 16 bits (multiplied by the entry alignment, normally 2). Each entry has a 2-byte header with a "wide characters" flag and the length, followed by the characters with no terminator.
- Earlier versions: an array of chunks holding pointers to entries, each entry with an index and a null-terminated string.

Some games change the header bit layout or scramble the characters. The function that turns an `FName` into a string (`FName::ToString` or `FNameEntry::GetPlainNameString`) always contains the true logic, so read it when names come out as nonsense.

## The object array

`FUObjectArray` holds a chunked array: a pointer to an array of chunk pointers, with 65,536 items per chunk, plus the number of elements. Each item is 24 bytes: the object pointer, flags, a cluster index and a serial number. Walk every item, skip null pointers, and you have visited every object.

## Reflection: classes, properties, functions

- A `UClass` is itself a `UObject`. Through its base `UStruct` it has `SuperStruct` (the parent class), `ChildProperties` (a linked list of `FProperty`, since 4.25; earlier versions kept properties as `UProperty` objects in `Children`), `Children` (a linked list of `UFunction`) and `PropertiesSize` (the size of an instance).
- An `FProperty` has a name, `Offset_Internal` (where the field sits inside the object), `ElementSize`, `ArrayDim` and flags. Its class tells you the type: `FloatProperty`, `ObjectProperty`, `StructProperty`, `ArrayProperty` and so on.
- A `UFunction` has flags, the size of its parameter block, and for native functions a pointer to the code.

Walking this data for every class and writing it out as C++ headers is what an SDK generator does. Dumper-7 and UE4SS do it from inside the game with no configuration for most titles. After every patch you regenerate, and all offsets are current again.

## Calling functions with `ProcessEvent`

`UObject::ProcessEvent(UFunction* function, void* parameters)` is a virtual function every object has. To call a function in Unreal Engine by name you find its `UFunction` and pass it to `ProcessEvent`, which runs any reflected function, native or Blueprint. The parameter block is a structure laid out exactly as the function's properties describe, with the return value inside it.

```cpp
struct SetHealthParams { float NewHealth; };

UFunction* fn = character->Class->FindFunction("SetHealth");   // from your generated SDK
SetHealthParams params{ 100.0f };
character->ProcessEvent(fn, &params);
```

Hooking `ProcessEvent` shows every Blueprint-visible call in the game with its object and function name. It is the best single place to learn how a game works: log the names for a minute of play and you have a map of its logic. Filter early, because it is called a great deal.

Other useful entry points: `StaticFindObject` (find an object by name), `StaticConstructObject_Internal` (create one), and the console. Shipping builds remove the console object but keep most commands. UE4SS recreates it.

## From the world to the player

```text
GWorld -> UWorld
  PersistentLevel -> ULevel -> Actors (array of AActor*)
  OwningGameInstance -> UGameInstance
    LocalPlayers[0] -> ULocalPlayer
      PlayerController -> APlayerController
        AcknowledgedPawn (or Pawn) -> the character you control
        PlayerCameraManager -> camera location, rotation and field of view
AActor
  RootComponent -> USceneComponent -> RelativeLocation, RelativeRotation
```

Containers: `TArray<T>` is a data pointer, a 32-bit count and a 32-bit capacity. `FString` is a `TArray` of UTF-16 characters. In Unreal Engine 5 an `FVector` is three doubles (24 bytes). In Unreal Engine 4 it is three floats (12 bytes).

World to screen in Unreal is usually computed from the camera's location, rotation and field of view rather than from a matrix: build the three axis vectors from the rotation, take the dot product of each with (target minus camera), then divide by the forward distance and scale by `screen_width / 2 / tan(fov / 2)`.

## Scripting and mods without C++

- UE4SS adds Lua scripting on top of the reflection system: `FindFirstOf("PlayerController")`, `RegisterHook("/Script/Engine.PlayerController:ClientRestart", function(self) ... end)`, property access by name. The UE4SS documentation in this library lists the API.
- Blueprint mods: build new Blueprint assets in the Unreal Editor of the matching engine version, package them into a pak file and let a loader spawn them.
- Many games now ship official mod support through mod.io or their own editor. Prefer it when it exists.

## Game files

- `.pak` archives, and from 4.25 onwards the IoStore pair `.utoc` and `.ucas`, hold cooked assets. Tools: `UnrealPak` from the engine itself, repak, retoc, FModel to browse and export, UAssetGUI to edit single assets.
- Archives can be AES-encrypted. The game must hold the key to read its own files.
- Mods usually load as extra archives placed in `Content/Paks/~mods` with a name ending in `_P`, which marks a patch archive that overrides the originals.
- Data tables and curve tables hold most balance numbers and are exported as JSON by FModel.

## Typical order of work

1. Note the engine version.
2. Install UE4SS, open its live view and look around: objects, properties, function calls.
3. Dump an SDK.
4. Prototype in Lua with hooks on reflected functions.
5. Move to C++ against the generated SDK only when Lua is too slow or cannot reach what you need.
