<div align="center">

<img src="assets/icon.png" width="96" alt="">

# Project VortexQ8

**Uncensored AI that runs on your own device.**<br>
No account, no subscription, no cloud. What you write never leaves your computer or phone.

[Download](#download) · [What it can do](#what-it-can-do) · [Models](#models) · [Knowledge packs](#knowledge-packs) · [API](#use-it-from-other-programs) · [Build it](#build-it-yourself)

</div>

![A chat with a formula, step by step](docs/chat-dark.png)

Project VortexQ8 is a free and open source app for Windows, Linux, macOS, Android and iOS. It downloads an open model once and then answers without a connection. The models in its list are uncensored: they answer the question instead of refusing it.

## Download

| System | File | What it needs |
|--------|------|---------------|
| Windows | [Installer][win-setup] or [portable version][win-zip] | Windows 10 or 11, 64-bit |
| Linux | [.deb package][linux-deb] or [archive][linux-tar] | Ubuntu 24.04, Debian 13, Fedora 40 or anything newer, 64-bit |
| macOS | [App][macos] | macOS 11 or newer |
| Android | [APK][android] | Android 7 or newer, 64-bit |
| iPhone and iPad | [IPA][ios] | iOS 16.4 or newer, and a tool such as AltStore to install it |

[win-setup]: https://github.com/vortexq89/Project-VortexQ8/releases/latest/download/Project-VortexQ8-Windows-Setup.exe
[win-zip]: https://github.com/vortexq89/Project-VortexQ8/releases/latest/download/Project-VortexQ8-Windows-Portable.zip
[linux-deb]: https://github.com/vortexq89/Project-VortexQ8/releases/latest/download/Project-VortexQ8-Linux.deb
[linux-tar]: https://github.com/vortexq89/Project-VortexQ8/releases/latest/download/Project-VortexQ8-Linux.tar.gz
[macos]: https://github.com/vortexq89/Project-VortexQ8/releases/latest/download/Project-VortexQ8-macOS.zip
[android]: https://github.com/vortexq89/Project-VortexQ8/releases/latest/download/Project-VortexQ8-Android.apk
[ios]: https://github.com/vortexq89/Project-VortexQ8/releases/latest/download/Project-VortexQ8-iOS.ipa

The smallest model needs a device with 4 GB of memory. More memory runs better models, and 16 GB is a good size for a computer.

**The first start.** The app has no paid certificate from Microsoft or Apple, so they warn about it once:
- **Windows** shows "Windows protected your PC". Choose **More info**, then **Run anyway**.
- **macOS** refuses to open it. Go to **System Settings > Privacy & Security** and choose **Open Anyway**.
- **Android** asks whether your browser may install apps. Allow it.

**On Linux**, `sudo apt install ./Project-VortexQ8-Linux.deb` installs the package with everything it needs. The archive runs from any folder: start `project_vortexq8` in it. It needs GTK 3 and libgomp, which most systems have. On Fedora, `sudo dnf install gtk3 libgomp` adds them.

Every [release](https://github.com/vortexq89/Project-VortexQ8/releases) has a `SHA256SUMS.txt`, so you can check that a file arrived unchanged. The builds for macOS, iPhone and iPad are made automatically and have not been tried on a real device yet. If you use one, [tell me how it goes](https://github.com/vortexq89/Project-VortexQ8/issues).

**The first chat.** The app suggests a model that fits your device. Download it, and ask something.

## What it can do

**Chat.** Answers come with colored code, tables and real formulas. Search all your chats, rename them, copy them as Markdown, and give each one its own instructions.

![Code in an answer, in the light theme](docs/chat-light.png)

**Read your files.** Attach notes, code or PDFs to a question. The app reads them on your device.

**Look things up.** Add your own documents to the knowledge library, or download ready-made packs. The app searches them before each answer and shows which passages it used, so you can check them. Follow-up questions work too.

![An answer with the passages it used from the knowledge library](docs/knowledge-dark.png)

**Work on a phone.** The same app, made for a small screen.

<p align="center">
  <img src="docs/phone-chat.png" width="30%" alt="A chat on a phone, in the dark theme">
  <img src="docs/phone-models.png" width="30%" alt="The models page on a phone, in the light theme">
  <img src="docs/phone-knowledge.png" width="30%" alt="The knowledge page on a phone, in the dark theme">
</p>

**Use your graphics card.** Settings let you choose the processor or the graphics chip: Vulkan on Windows and Linux, Metal on Apple devices, Vulkan or OpenCL on Android.

**Serve other programs.** Code editors, scripts and chat apps can use the model through an API like the one of OpenAI.

## Models

The Models page looks at the memory of your device and suggests a model for each purpose. All of them are uncensored.

| Memory | Chat | Coding | Languages | Security |
|--------|------|--------|-----------|----------|
| 4 GB | Gemma 2 2B (1.6 GB) | Qwen2.5 Coder 1.5B (1.1 GB) | | |
| 6 GB | Qwen3 4B 2507 (2.5 GB) | Qwen2.5 Coder 1.5B (1.1 GB) | Gemma 4 E2B Heretic (3.4 GB) | Qwen3 4B 2507 (2.5 GB) |
| 8 GB | Gemma 4 E4B Heretic (5.3 GB) | Qwen2.5 Coder 7B (4.7 GB) | Gemma 4 E4B Heretic (5.3 GB) | Gemma 4 E4B Heretic (5.3 GB) |
| 16 GB | Gemma 4 E4B Heretic (5.3 GB) | Qwen2.5 Coder 14B (9 GB) | Gemma 4 E4B Heretic (5.3 GB) | Gemma 4 E4B Heretic (5.3 GB) |
| 24 GB | Gemma 4 26B A4B Heretic (16.8 GB) | Qwen2.5 Coder 14B (9 GB) | Gemma 4 26B A4B Heretic (16.8 GB) | Gemma 4 E4B Heretic (5.3 GB) |
| 32 GB | Gemma 4 26B A4B Heretic (16.8 GB) | Qwen3 Coder 30B A3B (18.6 GB) | Gemma 4 26B A4B Heretic (16.8 GB) | Gemma 4 E4B Heretic (5.3 GB) |

Phones get smaller suggestions, because they may close an app that uses most of the memory. Any other model in the GGUF format works as well: add it from a file, a folder or a download link.

A small model makes mistakes, and sounds just as sure when it does. Check what matters.

## Knowledge packs

A small model cannot remember everything, but it can read. These packs are openly licensed references that the app searches while you chat. One tap on the Knowledge page downloads a pack.

| Subject | Packs |
|---------|-------|
| Security | Reverse engineering, Security, Networking |
| Programming | Programming, Web, APIs |
| Systems | Windows, Linux, macOS |
| Games | World of Warcraft API, Minecraft, Roblox, More games, Game modding and automation, Game tool methods, Retro games and emulators |

What is in each pack, and where it comes from, is on the [knowledge-packs](https://github.com/vortexq89/Project-VortexQ8/tree/knowledge-packs) branch. They are for learning, and for systems that you own or have permission to test.

## Use it from other programs

Turn on the API server on the **API** page and copy the key. Any program that works with the OpenAI API can then use the model:

```python
from openai import OpenAI

client = OpenAI(base_url="http://127.0.0.1:4891/v1", api_key="YOUR_KEY")
answer = client.chat.completions.create(
    model="local",
    messages=[{"role": "user", "content": "Hello!"}],
)
print(answer.choices[0].message.content)
```

| Request | What it does |
|---------|--------------|
| `GET /healthz` | Says whether the server runs. Needs no key |
| `GET /v1/models` | Names the model that answers |
| `POST /v1/chat/completions` | Answers a chat, whole or as a stream (`"stream": true`), and can call functions (`tools`) |

The server only listens on your own device, until you let other devices connect.

### Coding agents

Function calling (`tools`) works too, so a coding agent can read, search and change your files with your own model. For [OpenCode](https://opencode.ai), put this into the `opencode.json` of your project:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "model": "vortexq8/local",
  "provider": {
    "vortexq8": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "Project VortexQ8",
      "options": { "baseURL": "http://127.0.0.1:4891/v1", "apiKey": "YOUR_KEY" },
      "models": {
        "local": { "name": "Loaded model", "limit": { "context": 16384, "output": 4096 } }
      }
    }
  }
}
```

An agent sends thousands of words with every question, so choose a context length of 16384 or more in Settings. A graphics card helps a lot: a processor can need minutes to read the first question. The next ones are quick, because the model remembers what it has read. Gemma 4, Qwen3 and Qwen Coder know how to call functions. The smallest ones do it too, but often miss what matters, so choose the largest model that runs well on your computer.

## Where your data is

Chats, settings, documents and models stay in one folder on your device. Nothing is sent anywhere. The app only uses the internet to download the models and packs that you choose.

| System | Folder |
|--------|--------|
| Windows | `%LOCALAPPDATA%\Project VortexQ8` |
| Linux | `~/.local/share/com.vortexq8.app` |
| macOS | `~/Library/Application Support/com.vortexq8.app` |
| Android, iOS | The private storage of the app |

You can keep the models somewhere else, for example on a larger drive, with **Settings > Models folder**.

## Build it yourself

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.41 and the tools it asks for on your system: Visual Studio 2022 with C++ and the Developer Mode of Windows, Xcode on a Mac, the Android SDK for Android, and `clang cmake ninja-build pkg-config libgtk-3-dev` on Linux.

```bash
git clone https://github.com/vortexq89/Project-VortexQ8.git
cd Project-VortexQ8
flutter pub get
flutter run --release -d windows   # or linux, macos, or the name of a phone
```

The first build downloads the engine. The scripts in [`tool`](tool) make the installers.

Before you send a change, `dart format .` and `flutter analyze` have to be clean, and `flutter test` has to pass. `flutter test integration_test -d windows` (or `linux`, `macos`) uses the whole app like a person does, with a small real model of 105 MB.

## Contributing

Bug reports and pull requests are welcome. For a bug, add your system, the model, and what **Settings > Logs** says. For a larger change, open an issue first, so nobody works on it twice. Add a line to [`CHANGELOG.md`](CHANGELOG.md) with every change that people notice.

## Credits

Made by [VortexQ8](https://github.com/vortexq89).

Project VortexQ8 is based on [Uncensored Local AI Multiplatform](https://github.com/techjarves/Uncensored-Local-AI-Multiplatform) by [Tech Jarves](https://github.com/techjarves), with contributions by [thereisnotime](https://github.com/thereisnotime), [handel22](https://github.com/handel22) and [others](https://github.com/techjarves/Uncensored-Local-AI-Multiplatform/graphs/contributors). Their work is still in the history of this repository.

It stands on [llama.cpp](https://github.com/ggml-org/llama.cpp), which runs the models, [llamadart](https://pub.dev/packages/llamadart), which connects it to the app, and [Flutter](https://flutter.dev). The fonts are Bricolage Grotesque, Instrument Sans and JetBrains Mono. **Settings > Licenses** lists everything in the app.

The models are made by others and have their own licenses, which the Models page names. The same goes for the knowledge packs.

## License

[MIT](LICENSE)
