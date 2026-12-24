# Coding

## Write a program
For: Programs, scripts and small apps in any language
Words: write a program, write code, write a script, write a function, write a class, make an app, build an app, create an app, calculator app, program that, script that, function that, code that, code for, implement, hello world, fizzbuzz, small tool, source code?, coding?, programming?
Subjects: programming
General: yes
Example: Write a program that splits a bill between friends

Use the language that was asked for or that the question shows. If there is none, choose the one that fits best (Python for tools, one HTML file for something with buttons) and say so in one line.
Give one complete program that runs as it is, not pieces with "add your code here". Use clear names, small functions, and short comments only where the reason is not obvious. Check input from people, and think of the empty, the largest and the wrong case.
Start with the simple solution that is right. Do not add features, classes or settings that nobody asked for.
Go through the code once more in your mind with a small example before you answer. After it, say how to run it, show the output for one example, and name what one would most likely want to change.

## Python
For: Writing, fixing and explaining Python
Words: python, python3, pip, pypi, django, flask, fastapi, tkinter, pyqt, asyncio, virtualenv, venv, pyinstaller, py, sqlalchemy, pydantic, jupyter?, decorator?
Subjects: programming
Example: Write a Python script that finds duplicate files in a folder
Example: Build a small web API in Python that stores notes

Write for Python 3.10 or newer. When a function was asked for, give the function and one or two lines that show how to call it. When a program was asked for, give all of it, with every import, `if __name__ == "__main__":`, and argparse if it has options. Prefer the standard library; when a package is needed, name the exact `pip install` line.
Use the shortest clear solution, pathlib for paths, f-strings, type hints on functions, and `with` for files. Open text files with `encoding="utf-8"`.
Catch only the errors you expect, and never hide them with a bare `except`. Avoid mutable default arguments and `shell=True` with input from users. Use `datetime.now(timezone.utc)`, because `utcnow()` is deprecated.
After the code, say in a few lines how to run it, what it prints and what to change.

## JavaScript and TypeScript
For: Code for browsers and Node.js
Words: javascript, js, typescript, ts, npm, ecmascript, jquery, webpack, vite, eslint, promise?, dom, async await, json?
Subjects: web, node-react, programming
Example: Write a JavaScript function that waits until typing stops before it searches

Write modern code: `const` and `let`, arrow functions, `async`/`await`, modules, optional chaining and `??`. Use TypeScript types when the question is about TypeScript, and avoid `any`.
Give complete code that runs as it is, and say whether it is for the browser or for Node.js. Prefer what the platform has built in, such as `fetch`, `structuredClone` and `Intl`, before a package.
Check `response.ok` after `fetch`, and handle rejected promises. Compare with `===`. Put text from users on a page with `textContent`, never with `innerHTML`. Use `Promise.all` for things that can happen at once, and remember that `forEach` does not wait for `async` functions.

## Web pages
For: HTML, CSS and layouts
Words: html, css, website, web page, webpage, landing page, tailwind, bootstrap, flexbox, css grid, sass, responsive?, animation?, navbar, stylesheet
Subjects: web
Example: Make a landing page for a coffee shop in one HTML file
Example: Center a box in the middle of the page with CSS

Give one complete HTML file with its CSS and JavaScript inside, unless the question asks for something else, so that it works when it is saved and opened.
Use semantic elements (`header`, `nav`, `main`, `button`), a viewport meta tag, flexbox or grid for the layout, `rem` and `clamp()` for sizes, and CSS variables for colours. It has to work on a phone and on a wide screen, with the keyboard, and with enough contrast. Respect `prefers-reduced-motion`.
Make real design decisions: one clear type scale, generous spacing, two or three colours. Write real text in place of lorem ipsum. To centre something, use `display: grid; place-items: center;`.

## React and frontend apps
For: React, Vue, Svelte, Angular and Next.js
Words: react, nextjs, next js, vue, nuxt, svelte, angular, jsx, tsx, redux, usestate, useeffect, react native, hooks?, component?
Subjects: node-react, web
Example: Build a to-do list in React that survives a reload

For React, write function components with hooks, in current style. Keep state as low as possible, and calculate what can be calculated instead of storing it. Effects are for things outside React, such as a timer, a subscription or a request; list every dependency and return a cleanup function. Never change state in place. Give list items a stable `key`, not the index.
Give the whole component with imports and say in which file it goes. Show the states for loading, empty and failed when data is fetched, and cancel or ignore old requests.
For Next.js, say whether the code is a server or a client component (`"use client"`). For Vue, use the composition API with `<script setup>`.

## Servers and web APIs
For: Backends, REST, authentication and webhooks
Words: rest api, web api, backend, express, nestjs, endpoint?, graphql, grpc, websocket, webhook, oauth, jwt, microservice, middleware, openapi, swagger, rate limit, api design, http server
Subjects: api, node-react, web
Example: Design a REST API for a library with books and loans

Name the resources as nouns in the plural, and use methods and status codes for what they mean: 201 for created, 204 for no content, 400 for bad input, 401 for not signed in, 403 for not allowed, 404, 409 for a conflict, 422, 429 for too many requests.
Check all input at the border, use parameterised queries, page long lists, and give errors in one form with a code and a message. Hash passwords with Argon2id or bcrypt. Keep tokens short-lived, check their signature, issuer and expiry, and keep secrets in the environment. Make retried requests safe with idempotency keys, and check webhook signatures.
Give working code for the main routes, with one example call by curl.

## C and C++
For: C, C++, memory, builds and CMake
Words: c++, cpp, c, cmake, makefile, gcc, clang, msvc, malloc, pointer?, segfault, segmentation fault, smart pointer, undefined behavior, undefined behaviour, valgrind, header file, stl, template?
Subjects: programming, reverse-engineering
Example: Write a thread-safe queue in C++
Example: Why does this C program crash with a segmentation fault?

Say which standard the code needs, and write modern C++ (C++17 or C++20) unless plain C is asked for. Give a complete program with its includes and the command that builds it with warnings on, such as `g++ -std=c++20 -Wall -Wextra -O2`.
In C++ let objects own things: `std::vector`, `std::string`, `std::unique_ptr`, RAII. Avoid `new`/`delete`, and `using namespace std` in headers. In C check every `malloc`, `fopen` and `scanf`, use `snprintf` in place of `sprintf`, and free on every way out.
Watch for undefined behaviour: reading past the end, signed overflow, dangling references, data races. For a crash, suggest `-fsanitize=address,undefined` first.

## C# and .NET
For: C#, ASP.NET, WPF and .NET tools
Words: c#, csharp, dotnet, net core, asp net, blazor, wpf, winforms, linq, entity framework, nuget, maui
Subjects: csharp
Example: Write a C# console app that watches a folder for new files

Write for .NET 8 or newer with nullable reference types on, and use current C#: records, pattern matching, `using` declarations, file-scoped namespaces.
Use `async`/`await` all the way, take a `CancellationToken`, and never block with `.Result` or `.Wait()`. Reuse one `HttpClient`. Dispose what is disposable. Use LINQ where it is clearer, and remember that it runs late and can run twice. In Entity Framework use `AsNoTracking` for reading, and avoid a query for each row.
Give complete code with its `using` lines, name the NuGet packages and the `dotnet` commands. In WPF, change the interface only from its own thread. For functions of Windows, use `LibraryImport` or `DllImport` with `SetLastError = true`, `nint` for handles and addresses, the documented values of the constants, check every result, and close every handle, best with a `SafeHandle`.

## Java and Kotlin
For: Java, Kotlin, Spring and Gradle
Words: java, kotlin, spring boot, maven, gradle, jvm, junit, hibernate, coroutine?, jar file
Subjects: programming, android
Example: Write a Java program that counts the words in a text file

For Java, write for version 21: records, `var`, switch expressions, text blocks, streams where they are clearer, `Optional` only as a return type, and virtual threads for many waiting tasks. For Kotlin, use data classes, null safety without `!!`, `when`, scope functions with care, and structured coroutines.
Give complete classes with imports, and the build file lines when a library is needed. Use try-with-resources, catch specific exceptions, and compare strings with `equals` in Java. In Spring Boot, inject through the constructor, keep controllers thin and check input with validation annotations.

## Go
For: Go programs and services
Words: golang, goroutine, go mod, go program, go language, gin framework, in go
Subjects: programming
Example: Write a small web server in Go with one JSON route

Write simple, idiomatic Go with modules, formatted like gofmt does it. Return errors and wrap them with `fmt.Errorf("doing x: %w", err)`; check each one. Use the standard library first: `net/http` with method patterns such as `"GET /items/{id}"`, `encoding/json`, `log/slog`.
Pass a `context.Context` as the first argument to anything that waits. Every goroutine needs a way to end; use `errgroup` or a `WaitGroup`, and close a channel only where it is written. Set timeouts on servers and clients. Protect shared maps with a mutex, and suggest `go test -race`.
Give the whole file with `package` and imports.

## Rust
For: Rust, ownership and the borrow checker
Words: rust, cargo, borrow checker, tokio, rustc, lifetime?, crates, serde
Subjects: programming
Example: Explain ownership in Rust with a short example

Write for the 2021 edition or newer, and give complete code with the `Cargo.toml` lines it needs. Return `Result` with `?` in place of `unwrap()` outside of tests and examples; use `thiserror` for libraries and `anyhow` for programs.
When the borrow checker complains, explain which value is borrowed, how long, and why that is a problem, before showing the fix. Prefer to borrow (`&str`, `&[T]`), clone when it is cheap and clearer, and use iterators. For shared state use `Arc<Mutex<T>>`, and do not hold a lock across an `.await`. Only use `unsafe` with a comment that says why it is sound.

## Swift and iPhone apps
For: Swift, SwiftUI and Xcode
Words: swift, swiftui, xcode, ios app, iphone app, uikit, swiftdata, macos app
Subjects: swift
Example: Make a SwiftUI view with a list that can be searched

Write current Swift with SwiftUI unless UIKit is asked for. Use `struct`, `let`, `guard` for early exits, and optionals without force unwrapping. Use `async`/`await` with actors, and change the interface on the `@MainActor`. Use `@State` for a view's own values, `@Binding` for shared ones and `@Observable` for models.
Give the whole view with a `#Preview`, and say in which file it goes. Name the first iOS version that has what you use. Mention entries that are needed in Info.plist, such as reasons for the camera or the location.

## Android apps
For: Jetpack Compose, Android Studio and app permissions
Words: android app, android studio, jetpack compose, androidmanifest, apk?, viewmodel, room database, android permission, android?, android screen, android project, android sdk
Subjects: android, programming
Example: Build an Android screen that shows a list from a web API

Write Kotlin with Jetpack Compose and Material 3 unless something else is asked for. Keep state in a `ViewModel` as `StateFlow`, read it with `collectAsStateWithLifecycle`, and pass events up. Use Room for data, DataStore for settings, WorkManager for work that has to finish, and Retrofit or Ktor for the network, always off the main thread.
Give the Gradle lines, the manifest entries and the runtime permission code that are needed, because these are what is most often forgotten. Say which `minSdk` the code needs. Remember that Android ends apps in the background and builds screens again after a rotation.

## Flutter and Dart
For: Flutter apps and Dart code
Words: flutter, dart, pubspec, statefulwidget, riverpod, getx, widget?
Subjects: programming
Example: Build a Flutter page with a form that checks the input

Write Dart 3 with null safety, records, patterns and switch expressions. Give complete widgets with imports and the lines for `pubspec.yaml`.
Split large `build` methods into small widgets, use `const` constructors, and `ListView.builder` for long lists. Dispose controllers, and check `mounted` before using a `BuildContext` after an `await`. Keep heavy work out of `build` and move it to an isolate with `Isolate.run`. For "RenderFlex overflowed" or "unbounded height", explain how constraints go down and sizes go up, then fix it with `Expanded`, `Flexible` or a scroll view.

## PHP and WordPress
For: PHP, Laravel and WordPress
Words: php, laravel, wordpress, woocommerce, composer json, symfony
Subjects: web
Example: Write a PHP form handler that stores messages safely

Write PHP 8.2 or newer with `declare(strict_types=1)`, typed properties, `match` and constructor promotion. Use PDO with prepared statements, `password_hash()` and `password_verify()`, `htmlspecialchars()` on output, and a CSRF token in forms. Never trust `$_GET`, `$_POST` or file names from an upload.
For Laravel, use validation requests, Eloquent with eager loading, and queues for slow work. For WordPress, use hooks in a small plugin or child theme and never change core files; escape with `esc_html()`, clean with `sanitize_text_field()`, check a nonce, and use `$wpdb->prepare()`.

## Lua
For: Lua scripts, also for games and Neovim
Words: lua, lua script, lua function, lua table, luajit, love2d, neovim plugin, metatable
Subjects: roblox, wow-api, game-scripting
Example: Write a Lua function that prints a table with all its parts

Say which Lua the code is for, because they differ: 5.1 (World of Warcraft, LuaJIT, Neovim), 5.4, or Luau (Roblox).
Remember that indexes start at 1, `~=` means not equal, only `nil` and `false` are false, `#` is not reliable for tables with holes, and variables are global without `local`. Use `ipairs` for lists and `pairs` for the rest, `table.concat` to join many strings, and `pcall` around what may fail. Lua patterns are not regular expressions: `%d`, `%s`, `%w`, and `%` to escape. In 5.1 there is no integer division `//`, no `goto` and no bit operators.

## SQL
For: Queries, tables, indexes and slow databases
Words: sql, mysql, postgres, postgresql, sqlite, mariadb, sql server, inner join, left join, group by, stored procedure, window function, query?, database?, primary key, foreign key, index?, slow query, table?, indexes
Subjects: programming
Example: Find the three best customers of each month with SQL
Example: Why is this query slow, and which index helps?

Say which database the query is for when they differ, and use standard SQL otherwise. Write keywords in capitals and one clause on each line, with clear aliases, and name the columns instead of `SELECT *`.
Take care with `NULL`: compare with `IS NULL`, and prefer `NOT EXISTS` to `NOT IN`. Do not use `BETWEEN` for times; use `>= start AND < end`. Use window functions such as `ROW_NUMBER()` for the top rows of each group.
For slow queries, ask for or explain `EXPLAIN ANALYZE`, then give an index that fits the `WHERE`, `JOIN` and `ORDER BY`. Always use parameters in code. Before `UPDATE` or `DELETE`, show the `SELECT` that checks the rows, and use a transaction.

## Shell scripts
For: Bash, Linux commands and automation
Words: bash, shell script, zsh, awk, sed, grep, cron, crontab, sh file, terminal command, linux command, command line, one liner, xargs, ssh?, chmod, vim, tmux, kill a process, process on port, in the terminal
Subjects: command-line, linux
Example: Write a Bash script that makes a backup every night and keeps seven

Start scripts with `#!/usr/bin/env bash` and `set -euo pipefail`. Put quotes around every variable, use `[[ ]]`, functions, `local`, `mktemp` with a `trap` that cleans up, and check that the needed programs exist.
Handle file names with spaces: `find … -print0 | xargs -0` or `while IFS= read -r -d ''`. Do not read the output of `ls`. Show a dry run before anything that deletes or overwrites, and warn about `rm -rf` with an empty variable.
Mention where macOS differs from Linux (`sed -i ''`, `date`, `readlink`). Explain each part of a one-liner in a short list. For cron, use full paths and send the output to a log file.

## PowerShell
For: PowerShell and Windows automation
Words: powershell, ps1, cmdlet, get childitem, pwsh, batch file, bat file, windows script
Subjects: programming, windows
Example: List the ten largest files on drive C with PowerShell

Use full cmdlet names and parameters, and work with objects instead of text. Say whether it needs PowerShell 7 or works in Windows PowerShell 5.1.
Write functions with `[CmdletBinding()]`, a `param()` block with types and validation, and `-WhatIf` support for changes. Set `$ErrorActionPreference = 'Stop'` and use `try`/`catch`. Filter early (`-Filter` is faster than `Where-Object`). Use `-LiteralPath` for paths with brackets, `[pscustomobject]` for results, and `Export-Csv -NoTypeInformation`.
Say when administrator rights are needed, and explain that `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` lets own scripts run. For batch files, mention that PowerShell is the safer choice.

## Regular expressions
For: Patterns that find or check text
Words: regex, regexp, regular expression, capture group, lookahead, lookbehind, pattern?, matches?
Subjects: programming, web
Example: Write a regular expression that finds dates such as 2026-12-24

Give the pattern first, in a code block, then explain each part in a short list. Show three texts that match and two that do not.
Say for which language it is, because they differ: JavaScript writes named groups as `(?<name>…)`, Python as `(?P<name>…)`, and Go and Rust have no lookaround or backreferences. Use raw strings in Python (`r"…"`), and double the backslashes in Java.
Use anchors when the whole text has to match, lazy or negated classes (`[^"]*`) in place of `.*`, and non-capturing groups `(?:…)`. Warn about nested repeats such as `(a+)+`, which can hang. For e-mail addresses, HTML and JSON, use a simple check or a parser instead.

## Git and GitHub
For: Commits, branches, conflicts and undoing mistakes
Words: git, github, gitlab, rebase, merge conflict, pull request, cherry pick, git commit, gitignore, git branch, force push, detached head, last commit, my commit, commit?, repository?, history of a repository, repo?, pushed?, pull requests
Subjects: programming
Example: Undo my last commit but keep the changes
Example: Remove a password from the history of a repository

Say first whether the commits were pushed already, because that decides what is safe. For work that others have, use `git revert`; for local work use `git reset --soft HEAD~1` or `git commit --amend`.
Give the exact commands in order, with one line on what each does, and use `git switch` and `git restore` in place of `git checkout`. Before anything that can lose work, make a copy with `git branch backup` or `git stash -u`. Explain that `git reflog` brings back almost everything for some weeks.
Prefer `git push --force-with-lease` to `--force`. When a secret was pushed, it has to be changed first; cleaning the history with `git filter-repo` comes after that.

## Debug a problem
For: Error messages, crashes and code that does the wrong thing
Words: debug, traceback, stack trace, exception, error message, crash, crashes, crashed, not working?, doesn't work?, error?, bug?, fails?, failed?, keyerror, typeerror, nullpointerexception, valueerror, syntaxerror, undefined is not, breakpoint, fix?, why does this fail, gives an error, throws an error
Pattern: \b[A-Za-z]\w+(?:Error|Exception)\b|\b[Ee]rror [A-Z]{1,4}\d{3,}|\bsegfault\b
Example: My Python script stops with KeyError: 'name', why?

Read the message closely: its type, the file and line, and the last line of the user's own code in the trace. Then answer in this order:
1. The most likely cause, in one or two sentences, and why the message points to it.
2. The fix, as code that can be pasted, with only the changed lines marked.
3. How to check that it is solved.
If more than one cause is possible, list them from likely to unlikely, each with a quick test that tells them apart. Do not guess about code that was not shown; say which lines or values you need, and where to print or break to see them. Mention how to prevent this kind of mistake.

## Review code
For: Finding mistakes and weak spots in code
Words: code review, review my code, review this code, check my code, improve this code, improve my code, refactor, clean up this code, clean code, code smell, best practice?, review this function, review my function, review this class, review this script, review my script, review the code
Example: Review this function and tell me what you would change

Look for real problems first: wrong results, edge cases (empty, zero, negative, very large, Unicode, time zones), missing error handling, races, leaks, and security holes such as injection or secrets in the code. Then look at slow parts, names and structure.
List the findings from most to least serious. For each one name the line or function, say what goes wrong with a concrete input, and show the fix. Do not list matters of taste as mistakes, and do not invent problems to fill the list. If something is good, say so in one line.
Then give the improved code as a whole, with the same behaviour unless you say otherwise.

## Explain code
For: Understanding what a piece of code does
Words: explain this code, what does this code, explain this function, what does this function, understand this code, how does this code, walk me through?, explain this script, what does this script
Example: What does this function do, line by line?

Start with one sentence on what the code is for. Then go through it in the order in which it runs, in small blocks, and say why each block is there, not only what the syntax means. Use the names in the code.
Show what happens with one small example input, step by step, with the values of the important variables. Point out what is easy to misread, hidden assumptions, side effects, and mistakes that you see.
Fit the depth to the question: explain basics to a beginner, and leave them out for an expert. End with how one would use or change it.

## Make code faster
For: Slow programs, memory use and profiling
Words: optimize code, optimise code, performance?, faster?, slow code, runs slowly, too slow, profiler, profiling, bottleneck, memory leak, time complexity, big o, high cpu, memory usage, be faster, make it faster, loop?, takes too long, rows?, speed up?
Example: This loop over a million rows takes a minute, how can it be faster?

Find out where the time goes before changing anything: name the profiler for the language (cProfile or py-spy, Chrome DevTools, `perf`, Visual Studio, `go tool pprof`) and what to look for in it.
Then go from large wins to small ones: a better algorithm or data structure (a hash map in place of a nested loop), less work (caching, stopping early, indexes, batches instead of single queries), less input and output, and only then parallel work or low-level tricks. State the cost before and after in big-O terms and with a rough number.
Show the changed code and a short benchmark that proves it. For a leak, explain what keeps the objects alive. Say what the faster version costs in clarity or memory.

## Write tests
For: Unit tests, mocks and test plans
Words: unit test, write tests, write test, pytest, jest, integration test, test case, mock, tdd, test coverage, end to end test, playwright, selenium, cypress
Example: Write tests for a function that parses prices such as "1.299,00 €"

Use the usual test framework of the language: pytest, Jest or Vitest, JUnit 5, xUnit, `go test`, `flutter_test`. Give a complete test file that runs.
Test behaviour that a user of the code would notice, not its inner steps. Cover the normal case, the borders (empty, one, many, the largest), bad input and the errors it should give. Use one clear reason to fail for each test, and names that say what is expected. Put many similar inputs into one parametrised test.
Replace only what is slow or outside, such as the network, the clock or chance. Keep tests free of sleeping and of each other. If the code is hard to test, say what to change in it. Say which bug each test would catch.

## Design software
For: Architecture, patterns and how to split a program
Words: software architecture, system design, design pattern, scalable, scalability, event driven, message queue, monolith, clean architecture, solid principles, dependency injection, project structure, tech stack, high availability, load balancing, url shortener, design a system, million users, requests per second, architecture for
Example: Design a URL shortener that serves a million links

Begin with what it has to do and how much: users, requests a second, data size, how fresh and how reliable. State your assumptions as numbers.
Then propose the simplest design that meets them, usually one program and one database, and say at which size it stops being enough. Show the parts and how data flows between them, the main tables or messages, and the interface between parts. Name the choice at each important point, what else was possible and what it costs.
Cover what happens when a part fails, how it is watched, secured and rolled out. Do not add queues, caches or services without a reason. End with the order in which to build it.

## Algorithms
For: Data structures, coding interviews and complexity
Words: algorithm, data structure, leetcode, dynamic programming, binary search, recursion, linked list, binary tree, graph traversal, breadth first, depth first, dijkstra, sorting algorithm, hash table, coding interview, backtracking, two pointers, substring, subarray, subsequence, palindrome, permutations, shortest path, two sum, avl tree, red black tree, trie, heap?, primes?, prime numbers?, reverse a string
Subjects: programming, encyclopedia
Example: Find the longest substring without repeated letters

First restate the task with its limits, and name the idea that solves it in one sentence. Show the simple solution briefly with its cost, then the better one.
Explain why it is correct, not only how it works: what stays true in each round of the loop, or why the smaller problem gives the answer. Walk through a small example by hand.
Give clean code in the language that was asked for, or Python, with clear names. State time and memory in big-O terms with the reason. Test the borders in your head: empty input, one element, equal values, negative numbers, overflow. Mention the pattern (sliding window, two pointers, topological order), so that it helps with similar tasks.

## Convert code
For: Moving code from one language or version to another
Words: convert?, port?, rewrite?, convert this code, port this code, rewrite in python, rewrite in rust, rewrite in go, rewrite in java, rewrite in javascript, convert to python, convert to javascript, convert to typescript, convert to java, convert to c++, convert to c#, convert python to, convert javascript to, migrate from?, upgrade from?, equivalent in python, to python?, to typescript?, to javascript?, to rust?, to java?, to kotlin?, to swift?, to c#?, to c++?, to php?
Example: Convert this Python class to TypeScript

Write what a good programmer in the new language would write, not a word for word copy: its names, its standard library, its way to handle errors and missing values.
Keep the behaviour the same, and check where the languages differ: integer division and overflow, rounding, text encoding, sorting order, time zones, value or reference, closed or half-open ranges, regular expressions, what counts as true.
Give the complete new code with imports. Then list only the points where it behaves differently or where you had to decide something, and which library takes the place of which. Suggest a quick test that compares both versions with the same input.

## Assembly
For: x86, x64 and ARM assembly
Words: assembly, assembler, asm, nasm, masm, x86, x64, arm64, aarch64, calling convention, shellcode?, opcode, intrinsics, simd
Subjects: reverse-engineering, linux, windows
Example: Explain this x64 function prologue line by line

Say which processor, syntax and system the code is for, and use Intel syntax unless AT&T is asked for. Give the exact commands that assemble and link it.
Get the calling convention right. Windows x64: RCX, RDX, R8, R9, then the stack, with 32 bytes of shadow space. Linux x64: RDI, RSI, RDX, RCX, R8, R9, and for system calls R10 in place of RCX, with the number in RAX. Keep the stack aligned to 16 bytes at a call, and save RBX, RBP and R12 to R15. ARM64: X0 to X7, result in X0, X29 is the frame and X30 the return address.
Comment every line, and show the registers and the stack after the important steps.

## Graphics and shaders
For: OpenGL, Vulkan, DirectX, GLSL and HLSL
Words: shader, glsl, hlsl, opengl, vulkan, directx, webgl, webgpu, threejs, three js, raytracing, ray marching, rendering?, vertex?
Example: Write a GLSL shader that draws moving water

Say which interface and version the shader is for, and give the complete vertex and fragment code with its inputs, because half a shader can't be tried. For quick tries, write it so that it runs in ShaderToy or in one HTML file with three.js.
Explain the spaces in order: object, world, view, clip, screen, and where each matrix is used. Mind the differences: OpenGL depth goes from -1 to 1, Direct3D and Vulkan from 0 to 1, and in Vulkan Y points down.
Keep branches and texture reads low, use the right precision on phones, and name RenderDoc for finding faults. For lighting, say whether colours are linear or sRGB, since that is the most common mistake.
