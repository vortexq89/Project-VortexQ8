# Unity games: Mono and IL2CPP

Unity games are written in C#. How that C# is shipped decides how you approach the game.

## Which kind is it

- Mono: `<Game>_Data/Managed/Assembly-CSharp.dll` exists and is a real .NET assembly. The game logic is IL bytecode run by the Mono runtime (`mono-2.0-bdwgc.dll`).
- IL2CPP: there is `GameAssembly.dll` (on Android `libil2cpp.so`) and `<Game>_Data/il2cpp_data/Metadata/global-metadata.dat`. The C# was converted to C++ and compiled to native code.

## Mono games

Open `Assembly-CSharp.dll` in ILSpy or dnSpyEx and you read code close to the original source, with class, method and field names.

Ways to change behaviour:

- Edit the assembly on disk with dnSpyEx. Simple, but every update overwrites it.
- Patch at run time with Harmony. A patch names a target method and adds code before it (prefix), after it (postfix), or rewrites its IL (transpiler). The Harmony documentation in this library covers each kind.
- Load your code with a mod loader: BepInEx (plugins in `BepInEx/plugins`) or MelonLoader (mods in `Mods`). Both use a proxy library to start, bring Harmony along and give you a logger and configuration files.

```csharp
[BepInPlugin("example.fastwalk", "Fast Walk", "1.0.0")]
public class FastWalk : BaseUnityPlugin
{
    void Awake() => new Harmony("example.fastwalk").PatchAll();
}

[HarmonyPatch(typeof(PlayerMovement), "GetSpeed")]
static class SpeedPatch
{
    static void Postfix(ref float __result) => __result *= 1.5f;
}
```

From native code you can drive Mono through its embedding API: `mono_get_root_domain`, `mono_thread_attach`, `mono_class_from_name`, `mono_class_get_method_from_name`, `mono_runtime_invoke`.

## IL2CPP games

The code is native, but Unity needs reflection to work, so the names of every class, method and field are still shipped, in `global-metadata.dat`. The file starts with the bytes `AF 1B B1 FA`.

1. Run Il2CppDumper or Cpp2IL on `GameAssembly.dll` plus the metadata file. You get dummy .NET assemblies that contain every class with its fields and methods, each method annotated with its address, and scripts that apply all the names to IDA or Ghidra.
2. Browse the dummy assemblies in ILSpy to find what you care about, then read the native code of that method at the given address.
3. Some games encrypt or reorder the metadata file. Then the working copy only exists in memory after the game has started. Dump it from the running process, or use a dumper that runs inside the process and asks the runtime for the same information.

Calling into the game uses the IL2CPP runtime API, exported by `GameAssembly.dll`:

```cpp
auto domain = il2cpp_domain_get();
il2cpp_thread_attach(domain);                       // required before any other call from your thread

size_t count = 0;
auto assemblies = il2cpp_domain_get_assemblies(domain, &count);
// find the image you want, usually "Assembly-CSharp"
auto image  = il2cpp_assembly_get_image(assemblies[i]);
auto klass  = il2cpp_class_from_name(image, "", "PlayerMovement");
auto method = il2cpp_class_get_method_from_name(klass, "GetSpeed", 0);

Il2CppException* error = nullptr;
auto boxed = il2cpp_runtime_invoke(method, playerObject, nullptr, &error);
```

Field offsets come from `il2cpp_class_get_field_from_name` and `il2cpp_field_get_offset`, so you never hard-code them. Static fields are read with `il2cpp_field_static_get_value`.

Mod loaders hide all of this. MelonLoader and BepInEx 6 generate proxy assemblies with Il2CppInterop, so you write normal C# and Harmony patches against an IL2CPP game. The Il2CppInterop pages in this library explain class injection and the limits.

## Memory layout of managed objects (64-bit IL2CPP)

| Type | Layout |
|---|---|
| Any object | `0x00` class pointer, `0x08` monitor, fields from `0x10` |
| `string` | `0x10` length (32-bit), `0x14` UTF-16 characters |
| Array `T[]` | `0x10` bounds, `0x18` length, `0x20` first element |
| `List<T>` | `0x10` pointer to the backing array, `0x18` count |
| `Dictionary<K,V>` | `0x18` pointer to the entries array, each entry is hash, next, key, value |

A tool that reads from outside the process follows these by hand: find the class, read its static fields block (the offset of that pointer inside the class structure depends on the Unity version), follow the singleton instance, then walk fields using offsets taken from the dump.

## Finding things at run time

- Singletons. Most managers have a static `Instance` or `instance` field. That is your root.
- `UnityEngine.Object.FindObjectsOfType<T>()` returns every live object of a type. Slow, so call it rarely and cache.
- Every `MonoBehaviour` has a `gameObject` and a `transform`. `transform.position` is the world position.
- `Camera.main.WorldToScreenPoint(position)` does the world-to-screen arithmetic for you.
- UnityExplorer is an in-game inspector for BepInEx and MelonLoader: browse scenes, inspect objects, run C# in a console. Use it before writing any code.

## Assets

Art, levels and tables live in `.assets` files and asset bundles. AssetRipper and AssetStudio extract them. Many games keep balance data in `ScriptableObject` assets or in JSON text assets, which you can read without touching code. Games that download content use Addressables: the catalog file lists every bundle and where it comes from.

## Typical order of work

1. Identify Mono or IL2CPP.
2. Install BepInEx or MelonLoader and UnityExplorer. Look around in the running game.
3. Decompile or dump. Find the classes by the names you saw.
4. Write a small plugin with one Harmony patch that only logs. Confirm it fires.
5. Grow from there.
