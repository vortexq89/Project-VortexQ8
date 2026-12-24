<div align="center">

<img src="assets/icon.png" width="96" alt="">

# Project VortexQ8

**Uncensored AI that runs on your own device.**<br>
No account, no subscription, no cloud. What you write never leaves your computer or phone.

[Download](#download) · [What it can do](#what-it-can-do) · [Models](#models) · [Knowledge](#built-in-knowledge) · [Skills](#built-in-skills) · [API](#use-it-from-other-programs) · [Build it](#build-it-yourself)

</div>

![A chat with a formula, step by step](docs/chat-dark.png)

Project VortexQ8 is a free and open source app for Windows, Linux, macOS, Android and iOS. It downloads a model once and then answers without a connection. The models in its list are uncensored: they answer the question instead of refusing it. A library with more than 130,000 pages and 129 expert skills are built in, so even a small model gives good answers.

## Download

| System | File | What it needs |
|--------|------|---------------|
| Windows | [Installer][win-setup] or [portable version][win-zip] | Windows 10 or 11, 64-bit |
| Linux | [.deb package][linux-deb] or [archive][linux-tar] | Ubuntu 24.04, Debian 13, Fedora 40 or anything newer, 64-bit |
| macOS | [App][macos] | macOS 14 or newer |
| Android | [APK][android] | Android 7 or newer, 64-bit |
| iPhone and iPad | [IPA][ios] | iOS 16.4 or newer, and a tool such as AltStore to install it |

[win-setup]: https://github.com/vortexq89/Project-VortexQ8/releases/latest/download/Project-VortexQ8-Windows-Setup.exe
[win-zip]: https://github.com/vortexq89/Project-VortexQ8/releases/latest/download/Project-VortexQ8-Windows-Portable.zip
[linux-deb]: https://github.com/vortexq89/Project-VortexQ8/releases/latest/download/Project-VortexQ8-Linux.deb
[linux-tar]: https://github.com/vortexq89/Project-VortexQ8/releases/latest/download/Project-VortexQ8-Linux.tar.gz
[macos]: https://github.com/vortexq89/Project-VortexQ8/releases/latest/download/Project-VortexQ8-macOS.zip
[android]: https://github.com/vortexq89/Project-VortexQ8/releases/latest/download/Project-VortexQ8-Android.apk
[ios]: https://github.com/vortexq89/Project-VortexQ8/releases/latest/download/Project-VortexQ8-iOS.ipa

The smallest model needs a device with 4 GB of memory. More memory runs better models, and a graphics card makes them much faster.

**The first start.** The app has no paid certificate from Microsoft or Apple, so they warn about it once:
- **Windows** shows "Windows protected your PC". Choose **More info**, then **Run anyway**.
- **macOS** refuses to open it. Go to **System Settings > Privacy & Security** and choose **Open Anyway**.
- **Android** asks whether your browser may install apps. Allow it.

**On Linux**, `sudo apt install ./Project-VortexQ8-Linux.deb` installs the package with everything it needs. The archive runs from any folder: start `project_vortexq8` in it. It needs GTK 3 and libgomp, which most systems have. On Fedora, `sudo dnf install gtk3 libgomp` adds them.

Every [release](https://github.com/vortexq89/Project-VortexQ8/releases) has a `SHA256SUMS.txt`, so you can check that a file arrived unchanged. The builds for macOS, iPhone and iPad are made automatically and have not been tried on a real device yet. If you use one, [tell me how it goes](https://github.com/vortexq89/Project-VortexQ8/issues).

**The first chat.** The app suggests the best model for your device. Download it, and ask something. There is nothing else to set up.

## What it can do

**Chat.** Answers come with colored code, tables and real formulas. Search all your chats, rename them, copy them as Markdown, and give each one its own instructions.

![Code in an answer, in the light theme](docs/chat-light.png)

**Read your files.** Attach notes, code or PDFs to a question. The app reads them on your device.

**Look things up.** Before each answer, the app searches its built-in library and hands the model what it says about your question. You see which passages it used, and can open the whole page. Follow-up questions work too.

![An answer with the passages it used from the library](docs/knowledge-dark.png)

**Answer like an expert.** Skills tell the model how an expert answers a kind of question. The app adds the one that fits, or you type a slash and choose.

**Think first.** Models that can think do it before a hard question, when your device is fast enough. You can read their thoughts.

**Work on a phone.** The same app, made for a small screen.

<p align="center">
  <img src="docs/phone-chat.png" width="30%" alt="A chat on a phone, in the dark theme">
  <img src="docs/phone-models.png" width="30%" alt="The models page on a phone, in the light theme">
  <img src="docs/phone-knowledge.png" width="30%" alt="The knowledge page on a phone, in the dark theme">
</p>

**Use your graphics card.** The app finds a good graphics card by itself, and puts as much of the model on it as fits: with Vulkan on Windows and Linux, and with Metal on Apple devices. On Android you can turn it on in the settings.

**Serve other programs.** Code editors, scripts and chat apps can use the model through an API like the one of OpenAI.

## Models

The Models page looks at the memory and the graphics card of your device, and suggests the model with the best answers for chat, coding, languages and security. All of them are uncensored. For chat it suggests:

| Your device | Model | Download |
|-------------|-------|----------|
| Phone or old computer with 4 GB | LFM3 1.7B Uncensored | 1.1 GB |
| Phone with 6 or 8 GB | Qwen3.5 4B Heresy | 2.7 GB |
| Phone with 12 GB, computer with 8 or 16 GB | Gemma 4 E4B Heretic | 5.3 GB |
| 16 GB and a graphics card with 8 GB | Qwen3.5 9B Heretic | 5.6 GB |
| Computer with 24 GB, or 16 GB and a graphics card with 12 GB | Gemma 4 26B Heretic | 16.8 GB |
| 32 GB and a graphics card, or 16 GB and a graphics card with 16 GB | Qwen4 35B Uncensored | 36 GB |
| Mac with an Apple chip and 8, 16, 24 or 32 GB | Qwen3.5 4B, Gemma 4 12B, Gemma 4 26B or Qwen4 35B | 2.7 to 36 GB |

The order follows the knowledge test of the public [UGI Leaderboard](https://huggingface.co/spaces/DontPlanToEnd/UGI-Leaderboard), and how fast a model runs on your device. Any other model in the GGUF format works as well: add it from a file, a folder or a download link.

A small model makes mistakes, and sounds just as sure when it does. Take the largest one that runs well, and check what matters.

## Built-in knowledge

No model remembers everything, but every model can read. That is why the app comes with a library of openly licensed references, and searches it while you chat. It needs no internet.

| Subject | What is in it |
|---------|---------------|
| General knowledge | 45,000 articles of the English Wikipedia in depth, and 37,000 in simple words |
| Computers | 18,000 articles about programs, languages, file formats, networks and hardware |
| Programming | Python, C#, Rust, Go, Swift and more languages, web development, Node.js and React, databases, APIs, machine learning, and short answers to 180 everyday tasks |
| Systems | Windows, Linux, macOS, FreeBSD and Android, 7,600 commands with examples, PowerShell, containers, networking, electronics |
| Security | Reverse engineering, malware analysis, attack techniques and how to detect them, secure coding, cryptography |
| Games | World of Warcraft addons, Roblox, Minecraft, more games, modding and automation, game engines and scripting |

Turn subjects off, or add your own text files and PDFs on the **Knowledge** page. Each page names its source and license. The texts are on the [knowledge-packs](https://github.com/vortexq89/Project-VortexQ8/tree/knowledge-packs) branch. They are for learning, and for systems that you own or have permission to test.

## Built-in skills

A skill is a short piece of advice on how an expert answers a kind of question. The app reads your question and adds the skill that fits. There are 129 of them:

- **Coding:** a skill for each common language, and for debugging, reviews, tests, databases, web pages and Git
- **Systems:** Windows and Linux problems, networks, servers, containers
- **Games:** addons, mods, Unity, Unreal Engine, Godot, Roblox and Minecraft
- **Writing:** e-mails, letters, essays, stories, translations, summaries
- **Study and science:** explanations, math, history, practice questions
- **Life and work:** cooking, travel, health, money, plans, decisions, presentations

Type `/` in a chat to choose one yourself. On the **Skills** page you can read them, turn them off, and write your own.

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

Chats, settings, documents and models stay in one folder on your device. Nothing is sent anywhere. The app only uses the internet to download the models that you choose.

| System | Folder |
|--------|--------|
| Windows | `%LOCALAPPDATA%\Project VortexQ8` |
| Linux | `~/.local/share/com.vortexq8.app` |
| macOS | `~/Library/Application Support/com.vortexq8.app` |
| Android, iOS | The private storage of the app |

Models are large, the strongest ones have 17 to 36 GB. The **Models** page says where they are kept and how much space is free there. **Change folder** chooses another drive for them, and moves the ones you have if you want. Model files that you already own can stay where they are: add them with **Add your own**.

## Build it yourself

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.41 and the tools it asks for on your system: Visual Studio 2022 with C++ and the Developer Mode of Windows, Xcode on a Mac, the Android SDK for Android, and `clang cmake ninja-build pkg-config libgtk-3-dev` on Linux.

```bash
git clone https://github.com/vortexq89/Project-VortexQ8.git
cd Project-VortexQ8
flutter pub get
flutter run --release -d windows   # or linux, macos, or the name of a phone
```

The first build downloads the engine. The library is too large for the source code, so build it from the texts. Without it, the app starts with an empty library:

```bash
git clone --depth 1 --branch knowledge-packs https://github.com/vortexq89/Project-VortexQ8.git ../knowledge-packs
dart run tool/build_knowledge.dart ../knowledge-packs assets/knowledge/library.vxq
```

The scripts in [`tool`](tool) make the installers.

Before you send a change, `dart format .` and `flutter analyze` have to be clean, and `flutter test` has to pass. `flutter test integration_test -d windows` (or `linux`, `macos`) uses the whole app like a person does, with a small real model of 105 MB. [`integration_test/answers.dart`](integration_test/answers.dart) asks any model a list of questions and writes the answers to a file, to compare models or changes.

## Contributing

Bug reports and pull requests are welcome. For a bug, add your system, the model, and what **Settings > Logs** says. For a larger change, open an issue first, so nobody works on it twice. Add a line to [`CHANGELOG.md`](CHANGELOG.md) with every change that people notice.

## Credits

Made by [VortexQ8](https://github.com/vortexq89).

Project VortexQ8 is based on [Uncensored Local AI Multiplatform](https://github.com/techjarves/Uncensored-Local-AI-Multiplatform) by [Tech Jarves](https://github.com/techjarves), with contributions by [thereisnotime](https://github.com/thereisnotime), [handel22](https://github.com/handel22) and [others](https://github.com/techjarves/Uncensored-Local-AI-Multiplatform/graphs/contributors). Their work is still in the history of this repository.

It stands on [llama.cpp](https://github.com/ggml-org/llama.cpp), which runs the models, [llamadart](https://pub.dev/packages/llamadart), which connects it to the app, and [Flutter](https://flutter.dev). The fonts are Bricolage Grotesque, Instrument Sans and JetBrains Mono. **Settings > Licenses** lists everything in the app.

The models are made by others and have their own licenses, which the Models page names. The same goes for the texts of the library, and each page of it names its source.

## License

[MIT](LICENSE)
