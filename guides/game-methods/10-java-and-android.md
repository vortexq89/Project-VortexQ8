# Java games and Android apps

Games that run on the Java virtual machine (Minecraft Java Edition, Old School RuneScape's Java clients, Slay the Spire, Project Zomboid) and Android games written in Java or Kotlin are the easiest to study, because bytecode keeps structure: classes, methods, fields and types all survive compilation.

## Reading the code

- A `.jar` file is a zip archive of `.class` files. Decompile it with Vineflower, CFR or Procyon. Recaf, JD-GUI and Bytecode Viewer wrap these in a browser.
- Names may be obfuscated (`a.b.c()`), but the code structure is intact. A mapping file gives the names back. Mojang has published official mapping files for Minecraft since 2019, and announced in late 2025 that new versions ship without obfuscation. Community mappings (Yarn, Parchment) add parameter names and comments.
- For other games, rebuild names from strings, from library code you recognise and from how classes are used.

## Changing behaviour

### Java agent

The JVM has an official instrumentation interface. Start the game with `-javaagent:agent.jar`. The agent's `premain` method receives an `Instrumentation` object and registers a transformer that can rewrite the bytes of any class as it loads.

```java
public class Agent {
    public static void premain(String args, Instrumentation inst) {
        inst.addTransformer((loader, name, redefined, domain, bytes) -> {
            if (!"com/game/Player".equals(name)) return null;   // null means "leave it"
            return rewrite(bytes);                               // with ASM, Javassist or Byte Buddy
        });
    }
}
```

### Mixin

Minecraft mod loaders (Fabric, NeoForge) use the Mixin library. You write a small class that says where in a target method your code should be merged:

```java
@Mixin(LivingEntity.class)
abstract class LivingEntityMixin {
    @Inject(method = "jump", at = @At("HEAD"))
    private void onJump(CallbackInfo ci) {
        System.out.println("jump");
    }
}
```

`@Inject` adds a call, `@Redirect` replaces one call inside the method, `@ModifyArg` and `@ModifyVariable` change one value, `@Overwrite` replaces the method. Prefer the narrowest one: two mods can both inject into a method, but only one can overwrite it.

### Reflection and access changes

Private fields and methods can be reached with reflection (`setAccessible(true)`) or, in mod loaders, with access wideners and access transformers that make them public at load time.

### From native code

A native library inside the process can drive Java through JNI: `JNI_GetCreatedJavaVMs`, `AttachCurrentThread`, then `FindClass`, `GetMethodID`, `CallObjectMethod`. Classes loaded by a custom class loader are not visible to `FindClass`. Ask that class loader for them instead. JVMTI adds events (class load, method entry) and the ability to redefine classes.

## Loaders and servers

- Client and server mods: Fabric, NeoForge, Forge, Quilt. They replace the launch entry point, set up a class loader that applies mixins and transformers, then start the game.
- Server plugins: Paper (the Bukkit API). Plugins only run on the server and need nothing on the players' side. This is the right tool for anything that should apply to everyone on a server.
- Proxies: Velocity sits between players and several servers.

The Minecraft pack in this library has the NeoForge, Paper, Velocity, Mineflayer and Baritone documentation.

## Protocol bots

Minecraft's network protocol is documented by the community (the protocol pages on the Minecraft Wiki). The shape:

```text
packet      = length (VarInt) + packet id (VarInt) + fields
compression = after the server enables it, packets above a threshold are zlib-compressed
encryption  = after login, AES in CFB8 mode with a shared secret agreed during the handshake
login       = online-mode servers ask Mojang's session service whether the account really joined
```

Mineflayer implements this in JavaScript and gives a high-level API (`bot.dig`, `bot.pathfinder`, `bot.chat`). A protocol bot needs no game client at all, so it is light, but it must be updated for every protocol version.

## Android

- An `.apk` is a zip. `classes.dex` holds Dalvik bytecode. jadx decompiles it to Java. apktool unpacks resources and turns the code into smali, which you can edit and repack. A changed app must be signed again, and apps that check their own signature will notice.
- Native libraries are in `lib/<abi>/`. `libil2cpp.so` means a Unity IL2CPP game (use the Unity chapter with the `.so` in place of the `.dll`). `libUE4.so` or `libUnreal.so` means Unreal Engine.
- Run-time instrumentation with Frida:

```javascript
Java.perform(function () {
  var Player = Java.use('com.game.Player');
  Player.getHealth.implementation = function () {
    var real = this.getHealth();
    console.log('health = ' + real);
    return real;
  };
});
```

For native code, `Interceptor.attach(Module.findExportByName('libgame.so', 'name'), { onEnter(args) {}, onLeave(result) {} })` does the same. The Frida and OWASP mobile testing pages in the reverse engineering and security packs go deeper.

- Emulators (Android Studio's emulator, Waydroid) and a rooted test device make all of this easier. Many online mobile games check for root, emulators and instrumentation. See "How games detect tools".

## Typical order of work

1. Decompile and read. Search for strings you see in the game.
2. Check whether a mod loader already exists for the game. If so, write a mod.
3. Otherwise start with a Java agent or Frida script that only logs.
4. Change one thing at a time and keep the original files.
