# Knowledge packs

The texts that [Project VortexQ8](https://github.com/vortexq89/Project-VortexQ8) looks things up in. They come with the app, so there is nothing to download. Here are the 36 text files that its library is built from, 397 MB together, for everyone who wants to read them, check them or use them elsewhere. Each pack is one Markdown file, made from openly licensed references.

## General knowledge

| Pack | Size | What is in it |
|------|------|---------------|
| [Encyclopedia, A to Fi](encyclopedia-1.md) | 30.0 MB | General knowledge from Simple English Wikipedia: articles from "A" to "First-past-the-post voting" |
| [Encyclopedia, Fi to Ol](encyclopedia-2.md) | 30.0 MB | General knowledge from Simple English Wikipedia: articles from "First-wave feminism" to "Olaf Scholz" |
| [Encyclopedia, Ol to Z](encyclopedia-3.md) | 30.0 MB | General knowledge from Simple English Wikipedia: articles from "Olaf Tryggvason" to "Zürich Wilderness Park" |
| [Encyclopedia in depth, A to Ga](wikipedia-1.md) | 30.1 MB | The most important subjects from the English Wikipedia, each with its lead and the start of its sections: articles from "A Bar at the Folies-Bergère" to "Gaia hypothesis" |
| [Encyclopedia in depth, Ga to Or](wikipedia-2.md) | 30.1 MB | The most important subjects from the English Wikipedia, each with its lead and the start of its sections: articles from "Gail Dines" to "Organic farming" |
| [Encyclopedia in depth, Or to Z](wikipedia-3.md) | 30.1 MB | The most important subjects from the English Wikipedia, each with its lead and the start of its sections: articles from "Organic geochemistry" to "Zürich" |
| [Encyclopedia of computing](wikipedia-computing.md) | 31.4 MB | More than 18,000 computing articles from the English Wikipedia of April 2026, the ones that are read most: security, reverse engineering, operating systems, programming languages, file formats, networks, hardware and software |

## Security and reverse engineering

| Pack | Size | What is in it |
|------|------|---------------|
| [Reverse engineering](reverse-engineering.md) | 21.2 MB | Courses, malware analysis, mobile apps, firmware, and guides for Ghidra, radare2, x64dbg, WinDbg, GDB, angr and Frida |
| [Security](security.md) | 17.9 MB | MITRE ATT&CK, web and API security, secure coding and Sigma detection rules |
| [Cryptography](cryptography.md) | 0.4 MB | The book Practical Cryptography for Developers: hashes, keys, ciphers, signatures and elliptic curves, with code |

## Programming

| Pack | Size | What is in it |
|------|------|---------------|
| [Programming](programming.md) | 30.6 MB | Python, Rust, Go, Kotlin, Dart, TypeScript, PowerShell, PostgreSQL and Git |
| [Web development](web.md) | 19.5 MB | HTML, CSS and JavaScript from MDN Web Docs |
| [C#](csharp.md) | 4.2 MB | The C# language: fundamentals, the language reference, how-to articles, LINQ and asynchronous programming |
| [Node.js and React](node-react.md) | 7.1 MB | The Node.js API reference, and the React guide and reference |
| [Swift](swift.md) | 1.2 MB | The Swift Programming Language: the tour, the language guide and the language reference |
| [Machine learning](machine-learning.md) | 3.7 MB | The scikit-learn user guide, the book Dive into Deep Learning, and running local models with llama.cpp |
| [How-to pages](how-to.md) | 5.0 MB | Short answers to everyday tasks in Python, JavaScript, Bash, PowerShell, SQL, C, C++, C#, Java, Rust, Git, HTML and CSS, on Linux and with Docker, some common questions explained in plain words, and quick tours of more than 200 languages and tools |
| [PowerShell](powershell.md) | 2.5 MB | The PowerShell language topic by topic, a first course, and sample scripts for administration |

## Operating systems

| Pack | Size | What is in it |
|------|------|---------------|
| [Windows](windows.md) | 7.1 MB | Win32 programming, Windows internals and Sysinternals |
| [Linux](linux.md) | 14.2 MB | The Linux kernel documentation |
| [macOS](macos.md) | 1.4 MB | The XNU kernel, Apple Silicon internals and macOS security settings |
| [Command line](command-line.md) | 4.1 MB | What more than 7,600 commands do, each with examples, on Linux, Windows, macOS, Android and FreeBSD |
| [Docker and Kubernetes](containers.md) | 6.8 MB | The Dockerfile and Compose references, the Docker engine and builds, and Kubernetes concepts, tasks, tutorials and glossary |
| [Windows drivers](windows-drivers.md) | 4.8 MB | Kernel-mode programming, the Windows Driver Frameworks and file system drivers |
| [FreeBSD](freebsd.md) | 2.5 MB | The FreeBSD Handbook, the Architecture Handbook and the Developers Handbook |
| [Android](android.md) | 0.4 MB | How GrapheneOS hardens Android, and how boot images, modules and root work with Magisk on your own device |

## Networks and APIs

| Pack | Size | What is in it |
|------|------|---------------|
| [Networking](networking.md) | 1.9 MB | TCP/IP, routing, DNS, TLS and HTTP, the Wireshark guide and CoreDNS |
| [APIs](api.md) | 1.2 MB | OpenAPI, gRPC, GraphQL and mitmproxy |

## Hardware and electronics

| Pack | Size | What is in it |
|------|------|---------------|
| [Electronics](electronics.md) | 1.8 MB | Arduino and Raspberry Pi: electronics basics, programming microcontrollers, the hardware and its configuration |

## Games

| Pack | Size | What is in it |
|------|------|---------------|
| [Game consoles and emulators](games.md) | 1.8 MB | Game Boy hardware, the MAME debugger and libretro cores |
| [Game modding and automation](game-modding.md) | 2.4 MB | Game hacking course, function hooking, mod loaders, Unity and Unreal tools, Lua, and automation by screen and input |
| [Game tool methods](game-methods.md) | 0.1 MB | A guide in 18 chapters to how game tools work, with a practice lab and a table of top games |
| [World of Warcraft API](wow-api.md) | 3.5 MB | Addon programming, secure execution and the full API reference |
| [Minecraft](minecraft.md) | 6.1 MB | Bedrock add-ons and scripts, Java mods, servers, plugins and bots |
| [Roblox](roblox.md) | 8.5 MB | Creator docs, the engine API reference and the Luau language |
| [More games](game-scripting.md) | 3.1 MB | Plugin and scripting APIs of Final Fantasy XIV, Counter-Strike 2, Terraria, Stardew Valley, Cyberpunk 2077, EVE Online and Steam |

## Build the library

In the source code of the app, with this branch in a folder next to it:

```bash
git clone --depth 1 --branch knowledge-packs https://github.com/vortexq89/Project-VortexQ8.git ../knowledge-packs
dart run tool/build_knowledge.dart ../knowledge-packs
```

The packs are plain text, so other programs that search documents can use them as well. Your own files can be added on the **Knowledge** page of the app.

## Sources and licenses

Every pack starts with a list of its sources, their copyright holders, licenses and versions, and each page names its source. The pages stay under the license of their source, so check it before you reuse them. The full license texts are in the packs or in [licenses](licenses). Headings were moved, and pictures and page settings were removed. None of the sources endorses this collection.

Use what you learn only on systems that you own or have permission to test.

<details><summary>Encyclopedia, A to Fi</summary>

- [Simple English Wikipedia](https://simple.wikipedia.org). Copyright the Wikipedia contributors. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) (the license of Wikipedia text; the dataset card also names CC BY-SA 3.0 and the GFDL)

</details>

<details><summary>Encyclopedia, Fi to Ol</summary>

- [Simple English Wikipedia](https://simple.wikipedia.org). Copyright the Wikipedia contributors. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) (the license of Wikipedia text; the dataset card also names CC BY-SA 3.0 and the GFDL)

</details>

<details><summary>Encyclopedia, Ol to Z</summary>

- [Simple English Wikipedia](https://simple.wikipedia.org). Copyright the Wikipedia contributors. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) (the license of Wikipedia text; the dataset card also names CC BY-SA 3.0 and the GFDL)

</details>

<details><summary>Encyclopedia in depth, A to Ga</summary>

- [English Wikipedia](https://en.wikipedia.org). Copyright the Wikipedia contributors. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) (the license of Wikipedia text)

</details>

<details><summary>Encyclopedia in depth, Ga to Or</summary>

- [English Wikipedia](https://en.wikipedia.org). Copyright the Wikipedia contributors. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) (the license of Wikipedia text)

</details>

<details><summary>Encyclopedia in depth, Or to Z</summary>

- [English Wikipedia](https://en.wikipedia.org). Copyright the Wikipedia contributors. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) (the license of Wikipedia text)

</details>

<details><summary>Encyclopedia of computing</summary>

- [English Wikipedia](https://en.wikipedia.org). Copyright the Wikipedia contributors. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) (the license of Wikipedia text)

</details>

<details><summary>Reverse engineering</summary>

- [Reversing for Everyone (course)](https://github.com/mytechnotalent/reverse-engineering-tutorial). Copyright Kevin Thomas. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [Embedded Hacking (course)](https://github.com/mytechnotalent/embedded-hacking). Copyright Kevin Thomas. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [Hacking Windows (course)](https://github.com/mytechnotalent/hacking-windows). Copyright Kevin Thomas. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [Computing 101 (assembly course)](https://github.com/pwncollege/computing-101). Copyright pwn.college. BSD 2-Clause
- [Firmware workshop](https://github.com/emproof-com/workshop_firmware_reverse_engineering). Copyright emproof. GPL 2.0
- [Time travel debugging (FLARE)](https://github.com/mandiant/flare-learning-hub). Copyright Mandiant. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [Malware analysis notes (OALABS)](https://github.com/oalabs/research). Copyright OALABS. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [Testing handbook](https://github.com/trailofbits/testing-handbook). Copyright Trail of Bits. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [OWASP MASTG](https://github.com/owasp/mastg). Copyright The OWASP Foundation. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)
- [radare2 book](https://github.com/radareorg/radare2-book). Copyright The radare2 book authors. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)
- [Ghidra](https://github.com/nationalsecurityagency/ghidra). Copyright National Security Agency. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [WinDbg](https://github.com/microsoftdocs/windows-driver-docs). Copyright Microsoft. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [angr](https://github.com/angr/angr). Copyright The Regents of the University of California and others. BSD 2-Clause
- [Frida](https://github.com/frida/frida-website). Copyright Ole André Vadla Ravnås and others. MIT
- [OWASP FSTM (firmware)](https://github.com/scriptingxss/owasp-fstm). Copyright Aaron Guzman and the OWASP Foundation. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)
- [x64dbg](https://github.com/x64dbg/docs). Copyright x64dbg. MIT
- [Rizin book](https://github.com/rizinorg/book). Copyright The Rizin book authors. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [Binary Ninja](https://github.com/vector35/binaryninja-api). Copyright Vector 35 Inc. MIT
- [GEF](https://github.com/hugsy/gef). Copyright crazy rabbidz. MIT
- [jadx](https://github.com/skylot/jadx). Copyright skylot. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [capa](https://github.com/mandiant/capa). Copyright Mandiant. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [FLOSS](https://github.com/mandiant/flare-floss). Copyright Mandiant. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [Go internals](https://github.com/golang/go). Copyright The Go Authors. BSD 3-Clause
- [Delve (Go debugger)](https://github.com/go-delve/delve). Copyright Derek Parker and contributors. MIT
- [binwalk (firmware)](https://github.com/refirmlabs/binwalk). Copyright ReFirmLabs. MIT
- [unsquashfs and mksquashfs](https://github.com/plougher/squashfs-tools). Copyright Phillip Lougher. GPL 2.0
- [UBI Reader (firmware)](https://github.com/onekey-sec/ubi_reader). Copyright Jason Pruitt and contributors. [GPL 3.0](https://www.gnu.org/licenses/gpl-3.0.txt)
- [GoReSym (Go programs)](https://github.com/mandiant/goresym). Copyright Mandiant. MIT
- [Speakeasy](https://github.com/mandiant/speakeasy). Copyright FireEye, Inc. MIT
- [unblob (firmware extraction)](https://github.com/onekey-sec/unblob). Copyright ONEKEY GmbH. MIT
- [Time travel debugging API](https://github.com/microsoft/windbg-samples). Copyright Microsoft. MIT
- [Arm ABI](https://github.com/arm-software/abi-aa). Copyright Arm Limited and its affiliates. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)
- [LIEF (executable formats)](https://github.com/lief-project/lief). Copyright Romain Thomas and others. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [YARA](https://github.com/virustotal/yara). Copyright The YARA Authors. BSD 3-Clause
- [pwndbg](https://github.com/pwndbg/pwndbg). Copyright Dominik Czarnota and others. MIT
- [RISC-V instruction set](https://github.com/riscv/riscv-isa-manual). Copyright RISC-V International and contributors. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [capa rule (program capabilities)](https://github.com/mandiant/capa-rules). Copyright Mandiant and the authors named in each rule. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [MITRE MBC (malware behavior)](https://github.com/mbcproject/mbc-markdown). Copyright The MITRE Corporation. MBC terms of use

</details>

<details><summary>Security</summary>

- [MITRE ATT&CK](https://github.com/mitre-attack/attack-stix-data). Copyright The MITRE Corporation. ATT&CK terms of use
- [OWASP WSTG](https://github.com/owasp/wstg). Copyright The OWASP Foundation. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)
- [OWASP Cheat Sheet](https://github.com/owasp/cheatsheetseries). Copyright The OWASP Foundation. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)
- [OWASP ASVS](https://github.com/owasp/asvs). Copyright The OWASP Foundation. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)
- [OWASP API Security](https://github.com/owasp/api-security). Copyright The OWASP Foundation. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)
- [Sigma detection rule](https://github.com/sigmahq/sigma). Copyright the author named in each rule. [Detection Rule License 1.1](https://github.com/SigmaHQ/Detection-Rule-License)

</details>

<details><summary>Cryptography</summary>

- [Practical Cryptography for Developers](https://github.com/nakov/practical-cryptography-for-developers-book). Copyright Svetlin Nakov. MIT

</details>

<details><summary>Programming</summary>

- [Python](https://github.com/python/cpython). Copyright Python Software Foundation. PSF License
- [Rust book](https://github.com/rust-lang/book). Copyright The Rust Project Developers. MIT
- [Rust reference](https://github.com/rust-lang/reference). Copyright The Rust Project Developers. MIT
- [Go](https://github.com/golang/website). Copyright The Go Authors. BSD 3-Clause
- [Kotlin](https://github.com/jetbrains/kotlin-web-site). Copyright JetBrains and contributors. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [Dart](https://github.com/dart-lang/site-www). Copyright The Dart project authors. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) code BSD 3-Clause
- [TypeScript](https://github.com/microsoft/typescript-website). Copyright Microsoft. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [PowerShell](https://github.com/microsoftdocs/powershell-docs). Copyright Microsoft. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [PostgreSQL](https://github.com/postgres/postgres). Copyright PostgreSQL Global Development Group. PostgreSQL License
- [Git](https://github.com/git/git). Copyright The Git authors. GPL 2.0

</details>

<details><summary>Web development</summary>

- [MDN Web Docs](https://github.com/mdn/content). Copyright Mozilla Contributors. [CC BY-SA 2.5](https://creativecommons.org/licenses/by-sa/2.5/)

</details>

<details><summary>C#</summary>

- [C# documentation](https://github.com/dotnet/docs). Copyright Microsoft and the .NET contributors. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

</details>

<details><summary>Node.js and React</summary>

- [Node.js API](https://github.com/nodejs/node). Copyright the Node.js contributors. [MIT](https://github.com/nodejs/node/blob/main/LICENSE)
- [React](https://github.com/reactjs/react.dev). Copyright Meta Platforms, Inc. and affiliates. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

</details>

<details><summary>Swift</summary>

- [The Swift Programming Language](https://github.com/swiftlang/swift-book). Copyright Apple Inc. and the Swift project authors. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)

</details>

<details><summary>Machine learning</summary>

- [scikit-learn user guide](https://github.com/scikit-learn/scikit-learn). Copyright the scikit-learn developers. BSD 3-Clause
- [Dive into Deep Learning](https://github.com/d2l-ai/d2l-en). Copyright Aston Zhang, Zachary C. Lipton, Mu Li and Alexander J. Smola. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)
- [llama.cpp](https://github.com/ggml-org/llama.cpp). Copyright the ggml authors. MIT

</details>

<details><summary>How-to pages</summary>

- [Everyday programming tasks](https://github.com/vortexq89/Project-VortexQ8/tree/knowledge-packs/guides/everyday-tasks). Copyright VortexQ8. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [Short answers](https://github.com/vortexq89/Project-VortexQ8/tree/knowledge-packs/guides/short-answers). Copyright VortexQ8. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [30 seconds of code](https://github.com/chalarangelo/30-seconds-of-code). Copyright Angelos Chalaris and contributors. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [Learn X in Y minutes](https://github.com/adambard/learnxinyminutes-docs). Copyright Adam Bard and the contributors, who are named at https://github.com/adambard/learnxinyminutes-docs. [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/)
- [pure bash bible](https://github.com/dylanaraps/pure-bash-bible). Copyright Dylan Araps. MIT
- [git tips](https://github.com/git-tips/tips). Copyright Hemanth.HM and contributors. MIT
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line). Copyright Joshua Levy and contributors. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)

</details>

<details><summary>PowerShell</summary>

- [PowerShell documentation](https://github.com/microsoftdocs/powershell-docs). Copyright Microsoft Corporation. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

</details>

<details><summary>Windows</summary>

- [Win32](https://github.com/microsoftdocs/win32). Copyright Microsoft. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [Sysinternals](https://github.com/microsoftdocs/sysinternals). Copyright Microsoft. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

</details>

<details><summary>Linux</summary>

- [Linux kernel](https://github.com/torvalds/linux). Copyright The Linux kernel authors. GPL 2.0

</details>

<details><summary>macOS</summary>

- [Asahi Linux (Apple Silicon)](https://github.com/asahilinux/docs). Copyright The Asahi Linux contributors. [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)
- [XNU kernel](https://github.com/apple-oss-distributions/xnu). Copyright Apple Inc. Apple Public Source License 2.0
- [macOS Security Compliance Project](https://github.com/usnistgov/macos_security). Copyright NIST and contributors. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [Santa](https://github.com/northpolesec/santa). Copyright North Pole Security and Google. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [macOS Security and Privacy Guide](https://github.com/drduh/macos-security-and-privacy-guide). Copyright drduh. MIT

</details>

<details><summary>Command line</summary>

- [tldr pages](https://github.com/tldr-pages/tldr). Copyright the tldr-pages team and contributors. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

</details>

<details><summary>Docker and Kubernetes</summary>

- [Docker](https://github.com/docker/docs). Copyright Docker, Inc. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [Kubernetes](https://github.com/kubernetes/website). Copyright The Kubernetes Authors. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

</details>

<details><summary>Windows drivers</summary>

- [Windows driver documentation](https://github.com/microsoftdocs/windows-driver-docs). Copyright Microsoft Corporation. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

</details>

<details><summary>FreeBSD</summary>

- [FreeBSD Handbook](https://github.com/freebsd/freebsd-doc). Copyright The FreeBSD Project. FreeBSD Documentation License
- [FreeBSD Architecture Handbook](https://github.com/freebsd/freebsd-doc). Copyright The FreeBSD Project. FreeBSD Documentation License
- [FreeBSD Developers Handbook](https://github.com/freebsd/freebsd-doc). Copyright The FreeBSD Project. FreeBSD Documentation License

</details>

<details><summary>Android</summary>

- [GrapheneOS](https://github.com/grapheneos/grapheneos.org). Copyright GrapheneOS. MIT
- [Magisk](https://github.com/topjohnwu/magisk). Copyright John Wu and the Magisk contributors. GPL 3.0

</details>

<details><summary>Networking</summary>

- [Computer Networking: Principles, Protocols and Practice](https://github.com/cnp3/ebook). Copyright Olivier Bonaventure. [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/)
- [Wireshark User Guide](https://github.com/wireshark/wireshark). Copyright Wireshark contributors. GPL 2.0
- [CoreDNS (DNS server)](https://github.com/coredns/coredns). Copyright The CoreDNS Authors. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)

</details>

<details><summary>APIs</summary>

- [OpenAPI Specification](https://github.com/oai/openapi-specification). Copyright The Linux Foundation. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [gRPC](https://github.com/grpc/grpc.io). Copyright The gRPC Authors. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [GraphQL specification](https://github.com/graphql/graphql-spec). Copyright the GraphQL contributors. [Open Web Foundation Agreement 1.0](https://www.openwebfoundation.org/the-agreements)
- [mitmproxy (inspecting and changing HTTPS traffic)](https://github.com/mitmproxy/mitmproxy). Copyright Aldo Cortesi and the mitmproxy contributors. MIT

</details>

<details><summary>Electronics</summary>

- [Arduino documentation](https://github.com/arduino/docs-content). Copyright Arduino. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)
- [Raspberry Pi documentation](https://github.com/raspberrypi/documentation). Copyright Raspberry Pi Ltd. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)

</details>

<details><summary>Game consoles and emulators</summary>

- [Pan Docs (Game Boy hardware)](https://github.com/gbdev/pandocs). Copyright gbdev contributors. [CC0 1.0 (public domain)](https://creativecommons.org/publicdomain/zero/1.0/)
- [MAME (arcade emulator)](https://github.com/mamedev/mame). Copyright MAMEdev. GPL 2.0
- [libretro and RetroArch](https://github.com/libretro/docs). Copyright libretro. MIT

</details>

<details><summary>Game modding and automation</summary>

- [Game Hacking Academy](https://github.com/gamehackingacademy/gamehackingacademy.github.io). Copyright attilathedud. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [UE4SS (Lua scripting for Unreal Engine games)](https://github.com/ue4ss-re/re-ue4ss). Copyright Narknon and the UE4SS contributors. MIT
- [Harmony (patching .NET and Unity methods at runtime)](https://github.com/pardeike/harmony). Copyright Andreas Pardeike. MIT
- [Reloaded-II (mod loader)](https://github.com/reloaded-project/reloaded-ii). Copyright Sewer56. GPL 3.0
- [Reloaded.Hooks (function hooking for .NET)](https://github.com/reloaded-project/reloaded.hooks). Copyright Sewer56. LGPL 3.0
- [Microsoft Detours (function interception)](https://github.com/microsoft/detours/wiki). Copyright Microsoft Corporation. MIT
- [MinHook (API hooking library)](https://github.com/tsudakageyu/minhook). Copyright Tsuda Kageyu. BSD 2-Clause
- [SafetyHook (hooking library)](https://github.com/cursey/safetyhook). Copyright cursey. Boost Software License 1.0
- [PolyHook 2 (hooking library)](https://github.com/stevemk14ebr/polyhook_2_0). Copyright Stephen Eckels. MIT
- [ReClass.NET (memory structure viewer)](https://github.com/reclassnet/reclass.net). Copyright the ReClass.NET authors. MIT
- [scanmem and GameConqueror (memory scanner)](https://github.com/scanmem/scanmem). Copyright the scanmem authors. GPL 3.0
- [Il2CppDumper (Unity IL2CPP)](https://github.com/perfare/il2cppdumper). Copyright Perfare. MIT
- [MelonLoader (Unity mod loader)](https://github.com/lavagang/melonloader). Copyright Lava Gang. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [REFramework (scripting for RE Engine games)](https://github.com/praydog/reframework). Copyright praydog. MIT
- [Il2CppInterop (Unity IL2CPP from .NET)](https://github.com/bepinex/il2cppinterop). Copyright the BepInEx team. LGPL 3.0
- [Cpp2IL (Unity IL2CPP)](https://github.com/samboycoding/cpp2il). Copyright Sam Byass. MIT
- [Godot RE Tools](https://github.com/gdretools/gdsdecomp). Copyright bruvzg and the GDRE Tools contributors. MIT
- [decomp-toolkit (GameCube and Wii decompilation)](https://github.com/encounter/decomp-toolkit). Copyright Luke Street. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [splat (splitting console game binaries)](https://github.com/ethteck/splat). Copyright Ethan Roseman. MIT
- [Recast and Detour (navigation meshes)](https://github.com/recastnavigation/recastnavigation). Copyright Mikko Mononen. zlib license
- [Lua 5.1](https://github.com/luadist/lua). Copyright Lua.org, PUC-Rio. MIT
- [LuaJIT](https://github.com/luajit/luajit). Copyright Mike Pall. MIT
- [PyAutoGUI (mouse, keyboard and screen automation)](https://github.com/asweigart/pyautogui). Copyright Al Sweigart. BSD 3-Clause
- [Airtest (image-based automation for games and apps)](https://github.com/airtestproject/airtest). Copyright NetEase. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [Poco (UI automation for game engines)](https://github.com/airtestproject/poco). Copyright NetEase. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)
- [MaaFramework (automation by image recognition)](https://github.com/maaxyz/maaframework). Copyright MaaXYZ. LGPL 3.0

</details>

<details><summary>Game tool methods</summary>

- [Game tool methods](https://github.com/vortexq89/Uncensored-Local-AI-Multiplatform/tree/knowledge-packs/guides/game-methods). Copyright VortexQ8. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

</details>

<details><summary>World of Warcraft API</summary>

- [Warcraft Wiki](https://warcraft.wiki.gg). Copyright the Warcraft Wiki contributors. [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)
- [WoW API](https://github.com/ketho/vscode-wow-api). Copyright Ketho. MIT

</details>

<details><summary>Minecraft</summary>

- [Minecraft Creator (Bedrock add-ons, commands and scripting)](https://github.com/microsoftdocs/minecraft-creator). Copyright Microsoft Corporation. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [NeoForge (Java Edition mods)](https://github.com/neoforged/documentation). Copyright the NeoForged project. MIT
- [Paper, Folia and Velocity (servers and plugins)](https://github.com/papermc/docs). Copyright PaperMC. BSD 2-Clause
- [Mineflayer (bots that play over the network)](https://github.com/prismarinejs/mineflayer). Copyright Andrew Kelley and the PrismarineJS contributors. MIT
- [Baritone (pathfinding bot)](https://github.com/cabaletta/baritone). Copyright the Baritone contributors. LGPL 3.0

</details>

<details><summary>Roblox</summary>

- [Roblox Creator Docs](https://github.com/roblox/creator-docs). Copyright Roblox Corporation. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [Roblox engine API](https://github.com/roblox/creator-docs). Copyright Roblox Corporation. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [Luau](https://github.com/luau-lang/site). Copyright Roblox Corporation. MIT

</details>

<details><summary>More games</summary>

- [Dalamud (Final Fantasy XIV plugins)](https://github.com/goatcorp/dalamud-docs). Copyright Goat Systems Interactive. MIT
- [FFXIVClientStructs (Final Fantasy XIV client structures)](https://github.com/aers/ffxivclientstructs). Copyright aers. MIT
- [CounterStrikeSharp (Counter-Strike 2 server plugins)](https://github.com/roflmuffin/counterstrikesharp). Copyright Roflmuffin. GPL 3.0
- [Source 2 Viewer (files of Counter-Strike 2, Dota 2 and Deadlock)](https://github.com/valveresourceformat/valveresourceformat). Copyright ValveResourceFormat Contributors. MIT
- [tModLoader (Terraria mods)](https://github.com/tmodloader/tmodloader/wiki). Copyright tModLoader Team. MIT
- [SMAPI (Stardew Valley mods)](https://github.com/pathoschild/smapi). Copyright Pathoschild. LGPL 3.0
- [redscript (Cyberpunk 2077 scripts)](https://github.com/jac3km4/redscript). Copyright jac3km4. MIT
- [EVE Online API (ESI)](https://github.com/esi/esi-docs). Copyright CCP hf. MIT
- [ArchiSteamFarm (Steam automation)](https://github.com/justarchinet/archisteamfarm/wiki). Copyright JustArchiNET. [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0)

</details>
