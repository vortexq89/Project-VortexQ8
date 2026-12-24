#!/usr/bin/env python3
"""Writes packs.json: what an app needs to know about every pack in a folder.

Usage: make_manifest.py PACKS_FOLDER SOURCES
PACKS_FOLDER holds the packs and build_packs.py. SOURCES is only passed on
to build_packs.py, which lists the sources of every pack without reading them.
"""
import datetime, hashlib, json, pathlib, re, subprocess, sys

FOLDER = pathlib.Path(sys.argv[1])
# id: (title, description, subject group)
PACKS = {
    'reverse-engineering': ('Reverse engineering', 'Courses, malware analysis, mobile apps, firmware, and guides for Ghidra, radare2, x64dbg, WinDbg, GDB, angr and Frida', 'Security and reverse engineering'),
    'security': ('Security', 'MITRE ATT&CK, web and API security, secure coding and Sigma detection rules', 'Security and reverse engineering'),
    'windows': ('Windows', 'Win32 programming, Windows internals and Sysinternals', 'Operating systems'),
    'linux': ('Linux', 'The Linux kernel documentation', 'Operating systems'),
    'macos': ('macOS', 'The XNU kernel, Apple Silicon internals and macOS security settings', 'Operating systems'),
    'programming': ('Programming', 'Python, Rust, Go, Kotlin, Dart, TypeScript, PowerShell, PostgreSQL and Git', 'Programming'),
    'web': ('Web development', 'HTML, CSS and JavaScript from MDN Web Docs', 'Programming'),
    'networking': ('Networking', 'TCP/IP, routing, DNS, TLS and HTTP, the Wireshark guide and CoreDNS', 'Networks and APIs'),
    'api': ('APIs', 'OpenAPI, gRPC, GraphQL and mitmproxy', 'Networks and APIs'),
    'games': ('Game consoles and emulators', 'Game Boy hardware, the MAME debugger and libretro cores', 'Games'),
    'game-modding': ('Game modding and automation', 'Game hacking course, function hooking, mod loaders, Unity and Unreal tools, Lua, and automation by screen and input', 'Games'),
    'game-methods': ('Game tool methods', 'A guide in 18 chapters to how game tools work, with a practice lab and a table of top games', 'Games'),
    'wow-api': ('World of Warcraft API', 'Addon programming, secure execution and the full API reference', 'Games'),
    'minecraft': ('Minecraft', 'Bedrock add-ons and scripts, Java mods, servers, plugins and bots', 'Games'),
    'roblox': ('Roblox', 'Creator docs, the engine API reference and the Luau language', 'Games'),
    'game-scripting': ('More games', 'Plugin and scripting APIs of Final Fantasy XIV, Counter-Strike 2, Terraria, Stardew Valley, Cyberpunk 2077, EVE Online and Steam', 'Games'),
    'command-line': ('Command line', 'What more than 7,600 commands do, each with examples, on Linux, Windows, macOS, Android and FreeBSD', 'Operating systems'),
    'containers': ('Docker and Kubernetes', 'The Dockerfile and Compose references, the Docker engine and builds, and Kubernetes concepts, tasks, tutorials and glossary', 'Operating systems'),
    'windows-drivers': ('Windows drivers', 'Kernel-mode programming, the Windows Driver Frameworks and file system drivers', 'Operating systems'),
    'freebsd': ('FreeBSD', 'The FreeBSD Handbook, the Architecture Handbook and the Developers Handbook', 'Operating systems'),
    'android': ('Android', 'How GrapheneOS hardens Android, and how boot images, modules and root work with Magisk on your own device', 'Operating systems'),
    'csharp': ('C#', 'The C# language: fundamentals, the language reference, how-to articles, LINQ and asynchronous programming', 'Programming'),
    'node-react': ('Node.js and React', 'The Node.js API reference, and the React guide and reference', 'Programming'),
    'swift': ('Swift', 'The Swift Programming Language: the tour, the language guide and the language reference', 'Programming'),
    'machine-learning': ('Machine learning', 'The scikit-learn user guide, the book Dive into Deep Learning, and running local models with llama.cpp', 'Programming'),
    'electronics': ('Electronics', 'Arduino and Raspberry Pi: electronics basics, programming microcontrollers, the hardware and its configuration', 'Hardware and electronics'),
    'cryptography': ('Cryptography', 'The book Practical Cryptography for Developers: hashes, keys, ciphers, signatures and elliptic curves, with code', 'Security and reverse engineering'),
    'encyclopedia-1': ('Encyclopedia, {a} to {z}', 'General knowledge from Simple English Wikipedia: articles from "{first}" to "{last}"', 'General knowledge'),
    'encyclopedia-2': ('Encyclopedia, {a} to {z}', 'General knowledge from Simple English Wikipedia: articles from "{first}" to "{last}"', 'General knowledge'),
    'encyclopedia-3': ('Encyclopedia, {a} to {z}', 'General knowledge from Simple English Wikipedia: articles from "{first}" to "{last}"', 'General knowledge'),
    'wikipedia-1': ('Encyclopedia in depth, {a} to {z}', 'The most important subjects from the English Wikipedia, each with its lead and the start of its sections: articles from "{first}" to "{last}"', 'General knowledge'),
    'wikipedia-2': ('Encyclopedia in depth, {a} to {z}', 'The most important subjects from the English Wikipedia, each with its lead and the start of its sections: articles from "{first}" to "{last}"', 'General knowledge'),
    'wikipedia-3': ('Encyclopedia in depth, {a} to {z}', 'The most important subjects from the English Wikipedia, each with its lead and the start of its sections: articles from "{first}" to "{last}"', 'General knowledge'),
    'wikipedia-computing': ('Encyclopedia of computing', 'More than 18,000 computing articles from the English Wikipedia of April 2026, the ones that are read most: security, reverse engineering, operating systems, programming languages, file formats, networks, hardware and software', 'General knowledge'),
    'how-to': ('How-to pages', 'Short answers to everyday tasks in Python, JavaScript, Bash, PowerShell, SQL, C, C++, C#, Java, Rust, Git, HTML and CSS, on Linux and with Docker, some common questions explained in plain words, and quick tours of more than 200 languages and tools', 'Programming'),
    'powershell': ('PowerShell', 'The PowerShell language topic by topic, a first course, and sample scripts for administration', 'Programming'),
}

listed = json.loads(subprocess.run([sys.executable, FOLDER / 'build_packs.py', sys.argv[2], FOLDER, '--sources'], capture_output=True, text=True, check=True).stdout)
packs = []
for name, (title, description, group) in PACKS.items():
    path = FOLDER / f'{name}.md'
    if not path.exists(): continue
    data = path.read_bytes()
    about = data[:200000].decode(errors='replace').split('\n# ', 1)[0]
    sources = []
    for source in listed[name]:
        line = re.search(r'(?m)^- ' + re.escape(source['name']) + r': .*? From (https?://\S+) \(', about)
        if not line: sys.exit(f'{name}: the pack does not name the source {source["name"]}')
        sources.append({'name': source['name'], 'address': line[1], 'license': source['license'].replace(', text below', ''), 'credit': 'Copyright ' + source['holder']})
    if '{first}' in description:  # the encyclopedias are cut by the alphabet: name the first and the last article
        names = [re.sub(r' \((?:also )?[^()]*\)$', '', t.split(': ', 1)[-1]) for t in re.findall(r'(?m)^# (?!About this pack)(.+)$', data.decode(errors='replace'))]
        letters = [n[:2].capitalize() for n in names if re.match(r'[A-Za-z]{2}', n)]
        number, count = int(name[-1]), sum(1 for other in PACKS if other[:-1] == name[:-1])
        title = title.format(a='A' if number == 1 else letters[0], z='Z' if number == count else letters[-1])
        lettered = [n for n in names if re.match(r'[A-Za-z]', n)]  # names with a figure or a sign first stand before and after them
        description = description.format(first=lettered[0], last=lettered[-1])
    packs.append({'id': name, 'file': path.name, 'title': title, 'description': description, 'group': group,
                  'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest(), 'sources': sources})
missing = sorted(p.stem for p in FOLDER.glob('*.md') if p.stem not in PACKS and p.name != 'README.md')
if missing: sys.exit('No title and description for: ' + ', '.join(missing))
(FOLDER / 'packs.json').write_text(json.dumps({'version': 1, 'generated': datetime.date.today().isoformat(), 'total_bytes': sum(p['bytes'] for p in packs), 'packs': packs}, indent=1, ensure_ascii=False) + '\n')
print(len(packs), 'packs,', sum(p['bytes'] for p in packs) // 10**6, 'MB')
