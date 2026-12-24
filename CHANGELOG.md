# Changelog

Everything that changes in Project VortexQ8 is written down here, with the newest version first. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [1.0.0] - 2026-12-24

The first release of Project VortexQ8. It is based on [Uncensored Local AI Multiplatform](https://github.com/techjarves/Uncensored-Local-AI-Multiplatform) 2.0.0 by Tech Jarves and contributors, with a new interface, many new features and a long list of fixes. Everything below is compared with that version.

### Added

**Interface**
- A new design for computers, tablets and phones, in a dark and a light theme that can follow the system.
- Its own icon and mark. The mark turns while the model writes, faster for a faster model, and fills up while a model loads.
- A search that looks through every message of every chat.
- Rename a chat, copy a whole chat as Markdown, and give one chat its own instructions.
- "Answer again" for the last answer, and a Continue button when an answer ran out of room.
- Each answer keeps its speed, in tokens a second.
- While the model reads a long message or file, the app shows how much of it is done.
- On a computer, the message field is always ready to type in.

**Knowledge**
- A library with more than 130,000 pages of openly licensed knowledge comes with the app: 82,000 encyclopedia articles, 18,000 more about computers, programming, security and reverse engineering, operating systems, 7,600 commands, networking, electronics, machine learning and games. Nothing has to be downloaded or switched on.
- The app searches the library before each answer, which takes less than a tenth of a second on most computers. It finds the question in a long message, and understands follow-up questions such as "And how do I remove it?" or "How many people live there?". When nothing fits, or a question is only about a file that you attached, the library stays out of the way.
- Each question shows the passages that came with it. One tap opens the whole page, with its source and license.
- Search and read the library yourself, turn subjects off, or add your own text files and PDFs.

**Skills**
- 129 skills tell the model how an expert answers a kind of question: code in many languages, databases, Windows and Linux problems, letters, stories, recipes, travel plans, studying and much more. The app adds the one that fits.
- Type a slash to choose a skill yourself. You can turn skills off, and write your own.

**Answers**
- Models that can think do it before a hard question, when the device is fast enough. You can read their thoughts, and choose to have them always or never.
- New instructions for the model ask for direct, complete and correct answers. It also learns which day it is.
- Code in colors for its language, with a copy button.
- Formulas are drawn, inside a line or on their own.
- Tables fit their columns to the text, and scroll sideways when they are too wide for the screen.

**Files**
- Attach text files, code and PDFs to a message. They are read on the device, and long files are shortened to fit.

**Models**
- A new list of ten uncensored models, from 1.1 GB for phones to 36 GB for strong computers. Public tests of their knowledge and of their willingness to answer decided which ones are in it.
- The app looks at the memory and the graphics card, and suggests the model that gives the best answers on this device. If that one is a long download, a smaller one stands next to it.
- When the device can run a much better model than the ones you have, a new chat says so.
- Filters by purpose, and the size, the memory it needs and the license of each model.
- Add your own models from a file, a folder or a link. On a computer the files stay where they are, and nothing is copied. The address of a file page on Hugging Face works too.
- The Models page says where models are kept, and how much space is free there. Before a download fills the drive, the app asks for a folder on another one. It can move the models that you already have.
- The model from last time loads by itself with the first question.

**Settings**
- The context length, from 2048 to 32768 tokens, or an automatic value for the device.
- The app uses a good graphics card by itself, and puts as much of a model on it as fits. The rest stays with the processor, so models that are larger than the card work too.
- Graphics chips of Apple devices, through Metal.
- The settings name the graphics card that a model uses, and say so when none is found.
- Copied logs begin with the version, the system and the memory, so they can go straight into a bug report. GitHub has forms for bug reports and ideas.

**API**
- A key, which the app makes by itself.
- A page with the address, the key, samples for the terminal, Python and JavaScript, and a test request.
- The first request loads the model from last time, so other programs work right after the app starts.
- Function calling (`tools`, `tool_choice`), so coding agents can read and change files with your model. It uses the chat format of each model, and explains the functions in words to models that never learned it. Tested with OpenCode and the Python library of OpenAI.
- Several questions at the same time. They wait for each other instead of being refused, and hear every few seconds that the answer is coming, so that no program gives up.
- When a program hangs up, the model stops and is free for the next question.
- Token counts at the end of streamed answers (`stream_options.include_usage`), and `finish_reason: "length"` for an answer that was cut.
- A question that is too long gets the error `context_length_exceeded`, which tells a program to shorten its chat.

**Releases**
- An installer and a portable version for Windows, a .deb package and an archive for Linux, an app for macOS, an APK for Android, and an unsigned IPA for iOS.
- GitHub checks and tests every push, and builds every release.
- The .deb package brings every library that the app needs. A test installs it in a clean system and starts the app.
- An automatic test uses the real app on Windows, Linux and macOS: it downloads a small model, chats, looks something up in a document, stops an answer, switches to the graphics chip and asks through the API.

### Changed
- The newest version of the engine, llama.cpp, which runs the models that came out this year.
- The app is named Project VortexQ8 and has its own app id, so it can be installed next to the original.
- Chats, settings and models are no longer in the Documents folder, which OneDrive and iCloud often copy to the cloud. The README says where they are.
- The Android app no longer asks for the right to start together with the phone. It never needed it.
- The Windows version is 576 MB smaller. It came with files for CUDA and OpenBLAS that it never used.
- The number of processor threads follows the device. Leaving one core for drawing made answers 70% faster on a computer with four cores, and larger computers use more of theirs.
- A long answer is drawn less often while it is written, so phones keep up.
- "Answer again" starts at once. Before, the model read the whole chat a second time, which took 20 seconds for 1000 tokens on a computer without a graphics card.
- A computer does not go to sleep while a model downloads, and the screen of a phone may turn off while a model is only loaded.

### Fixed
- Every model was asked in the chat format of one model family. Each model now gets the format it was trained with, which gives better answers.
- The creativity setting had no effect.
- Loading a model could wait forever at about 94%. It now fails with a message that says what to do.
- Choosing another model during a load could leave the app loading forever.
- A model that could not be loaded showed the words of the engine. The message now says what to do.
- On Windows, no model could be loaded when the folder of the app or the name of the user had letters such as é, ß or Arabic ones.
- Starting the app a second time opened an empty window. It now shows the window that is already open.
- The app could close without a message while a model loaded. The next start now says what happened, and goes back to the processor when a graphics chip was in use.
- Answers could repeat their end, or keep running in the background after they were stopped.
- Stop had no effect while the model still read a long message, which can take minutes. It now ends within seconds.
- The chat showed an error while the model answered a program through the API. It now waits for its turn.
- A chat that became longer than the context could not be continued. The oldest messages are now left out.
- Models that think before they answer showed their thoughts as part of the answer.
- The speed counted the time to read the question, so it was too low.
- Two chats that started at the same moment could replace each other.
- An app that was built on Windows did not pick skills for questions, because Git had changed the line ends of their files.
- Importing a model on a computer moved the file out of its folder. It stays there now, and the app reads it from there.
- A download that was refused or cut off could end up as a damaged model, and one could wait forever for a server that went quiet. Downloads now go on by themselves when the connection is back, continue where they stopped, and say what went wrong.
- A link that leads to a web page, for example to a login, no longer ends up as a model.
- Two downloads at the same time could stop each other.
- Android could stop a download in the background after another model was unloaded or the API was turned off. The notification says what the app is doing, and goes away when you close the app.
- Models that you added yourself showed a smaller size than on Hugging Face. Sizes are now the same everywhere.
- Models could not be downloaded on macOS, because the app was not allowed to use the network.
- macOS 10.15 opened the app, but could not run a model. The app now asks for macOS 14, which the engine needs.
- Streamed answers of the API arrived in blocks of about 40 words. Every word is now sent at once.
- The API called its JSON plain text, so the JavaScript library of OpenAI could not use it.
- An answer of the API could not be longer than 4096 tokens, even with a longer context.
- A new API port, and letting other devices connect, had no effect until the next start.

### Security
- The API needs a key. Before, every program and every website that was open in a browser could use the model.
- Other devices always need the key, and websites are refused even when you turn the key off.
- Links in answers only open websites and email addresses, and pictures in answers are not loaded, so an answer cannot send anything out.
- Android no longer copies chats to its cloud backup.

### Removed
- The old models of the list, which the new ones replace. One of them, Phi-3.5 Mini, was not uncensored.
- The web version, which could not run a model.

## Before Project VortexQ8

These notes come from Uncensored Local AI Multiplatform.

### [2.0.0] - 2026-04-23

#### Added
- **Global Loading Overlay**: Real-time feedback during large model imports with dynamic pulse messages.
- **Deduplication Logic**: Prevents duplicate model cards and synchronized loading states for models with the same filename.
- **Log Viewer**: New "Logs" screen accessible from the drawer to track and share system logs for troubleshooting.
- **RAM/Size Validation**: Safety dialogs that warn users before importing or loading models that exceed device resource thresholds.
- **Manual Cache Management**: "Clear Temporary Cache" button in settings to reclaim storage from interrupted imports.

#### Changed
- **Optimized Model Imports**: Switched from slow stream-copying to instantaneous file-renaming (moving) for local file imports.
- **Startup Resilience**: App no longer crashes on splash screen if the Local API port is already in use.
- **UI Improvements**: Hidden '0%' percentage text on local imports for a cleaner indeterminate loading state.
- **Version Bump**: Updated app version to v2.0.0.

#### Fixed
- **Ghost Writing**: Resolved issue where AI generation continued after tapping the "Stop" button.
- **Temporary Cache Bloat**: Automatic cleanup of massive temporary files after successful model imports.
- **Address in Use Error**: Handled socket exceptions in `LocalApiServerService`.
