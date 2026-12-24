# Short answers

Questions that people ask in their own words, each answered on one page: what the thing is, how it works and what to do about it.

## Use-after-free bugs in the Linux kernel

A use-after-free is a bug where code still uses a pointer to memory that was already freed. In the Linux kernel it is one of the most common kinds of memory bug, because kernel objects are shared between many threads, interrupt handlers, timers and work queues, and C does not check whether an object is still alive.

How it happens:

- A missing reference. An object such as a `struct file`, a socket or a network buffer is freed with `kfree()` or `kmem_cache_free()` while another path still holds a pointer to it. Typical causes are a `put` too many, a forgotten `get`, or an error path that frees an object which its caller frees or uses again.
- A race. One processor frees the object while another one is in the middle of using it, because a lock is missing or because an object that readers reach under RCU is freed without waiting for them (`kfree_rcu()` or `call_rcu()` is needed).
- Work that was not cancelled. A timer, a work item or a callback that another subsystem still knows about runs after the object is gone. The same happens when the object stays linked in a list.

Why it is serious: the allocator hands freed memory out again quickly, to an object of about the same size. The stale pointer then reads or changes a different object. The result is a crash (an "oops" or a general protection fault), silent damage to data, or a security hole, because a local attacker who can decide which object takes the freed place may gain kernel rights. Many kernel privilege escalation CVEs are of this kind.

How they are found:

- KASAN, the kernel address sanitizer (`CONFIG_KASAN`), stops at the bad access and prints `BUG: KASAN: slab-use-after-free in function+0x...` (older kernels say `use-after-free`) with three stack traces: the access, where the object was allocated, and where it was freed. It keeps freed objects in a quarantine for a while so that they are not reused at once.
- KFENCE (`CONFIG_KFENCE`) checks a sample of allocations at a cost low enough for production kernels.
- The fuzzer syzkaller with its public service syzbot finds most of them, by calling system calls at random on a kernel with KASAN.
- Debug options show them as well: the boot option `slab_debug` (`slub_debug` on older kernels) fills freed memory with the byte 0x6b, so a pointer such as `6b6b6b6b6b6b6b6b` in an oops means freed memory. `refcount_t` warns "refcount_t: underflow; use-after-free". KCSAN reports the data races that often stand behind them.

How to read a KASAN report: the first trace is the use and the third is the free. Then decide which of the two is wrong: did the user forget to take a reference, or did the free come too early?

How they are fixed:

- Give every holder its own reference (`refcount_t`, `kref_get()` and `kref_put()`), and free the object only in the release function that runs when the count reaches zero.
- Protect the pointer with the lock that its readers take, or with RCU: readers inside `rcu_read_lock()`, the free through `kfree_rcu()`, and `refcount_inc_not_zero()` for a reader that wants to keep the object.
- Before the free, stop what could still run: `timer_shutdown_sync()` or `timer_delete_sync()` for timers, `cancel_work_sync()` for work items, and unregister callbacks.
- Remove the object from lists and tables first, then free it, and let every error path have one owner.

What makes them harder to abuse: `init_on_free` clears freed memory, hardened and randomised free lists (`CONFIG_SLAB_FREELIST_HARDENED`, `CONFIG_SLAB_FREELIST_RANDOM`), random and separate caches (`CONFIG_RANDOM_KMALLOC_CACHES`), memory tagging on Arm processors, and control flow integrity. Kernel code written in Rust cannot have this bug in its safe parts, because the compiler tracks the lifetime of every reference.

A double free, where the same object is freed twice, is a close relative with the same causes and the same tools.

## Why time runs slower for a moving clock (Einstein and time dilation)

Albert Einstein's theory of relativity says that time does not pass at the same rate for everyone. A clock that moves fast, or that sits deep in a field of gravity, runs slower than a clock that does not. This effect is called time dilation. Nobody feels it: your own time always seems normal, and the difference only shows when two clocks are compared.

There are two kinds:

- Speed, from special relativity (1905). A clock that moves at the speed v relative to you ticks slower by the factor sqrt(1 - v²/c²), where c is the speed of light. At a tenth of the speed of light the moving clock loses 0.5 percent. At 87 percent it runs at half speed, and at 99 percent it runs about seven times slower.
- Gravity, from general relativity (1915). A clock near a large mass ticks slower than one far away. A clock at sea level runs a little slower than one on a mountain, and close to a black hole time nearly stops, as seen from far away.

Why it must be so: the speed of light is the same for every observer. Think of a clock that counts a flash of light bouncing between two mirrors. When the clock flies past you, the light has to travel a longer, slanted path between the mirrors. Its speed cannot change, so each tick takes longer.

How we know it is real:

- Satellite navigation. The clocks of GPS satellites lose about 7 microseconds a day because of their speed and gain about 45 because gravity is weaker up there. The net 38 microseconds a day are corrected, otherwise positions would drift by about 10 kilometres a day.
- Muons. These particles are made high in the atmosphere and live only 2.2 millionths of a second, too short to reach the ground. They arrive anyway, because at their speed their time runs much slower.
- Atomic clocks. In 1971 Hafele and Keating flew atomic clocks around the world in airliners, and they differed from the clocks left at home as predicted. Today's optical clocks measure the difference when one clock is lifted by less than a metre.
- Astronauts. After six months on the International Space Station an astronaut has aged about 0.005 seconds less than people on Earth.

The twin paradox is the best known puzzle: one twin travels to a star at high speed and comes back younger than the twin who stayed at home. It is no contradiction, because the two are not in the same situation. The traveller turns around and so changes from one steady motion to another, and the twin at home does not.

## Tell whether a picture was edited

No single test proves that a picture is original, so combine several clues. Each one is a hint, not a proof.

1. Look closely. Shadows that fall in different directions, reflections that do not match, a halo or an edge that is too sharp around a person, patches that repeat (from the clone tool), straight lines that bend near a body, and parts that are sharper or grainier than the rest all point to an edit. Pictures made by an AI model often fail at hands, teeth, jewellery, text and things in the background.
2. Read the metadata. `exiftool photo.jpg` shows the camera, the dates and the program that saved the file. A `Software` field that names an editor, or a `ModifyDate` later than `DateTimeOriginal`, says the file was saved again. The small preview inside the file can still show the original: `exiftool -b -ThumbnailImage photo.jpg > thumb.jpg`. Missing metadata proves nothing, because chat apps and social networks remove it.
3. Check for Content Credentials. Some cameras, phones, editors and AI image makers sign a record of how the picture was made and changed (the C2PA standard). Open the file at contentcredentials.org/verify or run `c2patool photo.jpg`.
4. Search for the picture. A reverse image search (Google Lens, TinEye, Bing) often finds the original, an older copy or the real context.
5. Look at the compression. Error level analysis saves the picture again at a known quality and shows where the difference is unusual, so a pasted part can stand out. Web tools such as Forensically and FotoForensics do this, and they also find copied areas and show the noise. The result is easy to misread on a picture that was saved many times.
6. Compare with the original when you have one. `magick compare original.png other.png difference.png` from ImageMagick marks every changed pixel, and `sha256sum` tells you whether two files are the very same.

Limits: a careful edit, a screenshot or a photo of a screen leaves few traces, and programs that claim to detect AI pictures are often wrong in both directions. Say "there are signs of editing" rather than "this is fake" unless you found the original.

## Write a GraphQL mutation

A mutation is the GraphQL operation that changes data: it creates, updates or deletes something. A query only reads. A mutation is written like a query with the word `mutation` in front, and it returns data too, so you ask for the fields of the changed object in the same request.

```graphql
mutation CreatePost($input: CreatePostInput!) {
  createPost(input: $input) {
    post {
      id
      title
      author {
        name
      }
    }
  }
}
```

The values travel apart from the text of the operation, as variables:

```json
{ "input": { "title": "Hello", "body": "My first post" } }
```

The server declares its mutations as fields of the type `Mutation` in the schema:

```graphql
type Mutation {
  createPost(input: CreatePostInput!): CreatePostPayload!
  deletePost(id: ID!): Boolean!
}

input CreatePostInput {
  title: String!
  body: String
}

type CreatePostPayload {
  post: Post
}
```

Over HTTP a mutation is a POST request with a JSON body that holds `query` (the text, also for a mutation), `variables` and, when the text has several operations, `operationName`:

```bash
curl -X POST https://example.com/graphql \
  -H 'Content-Type: application/json' \
  -H 'Authorization: Bearer YOUR_TOKEN' \
  -d '{"query":"mutation DeletePost($id: ID!) { deletePost(id: $id) }","variables":{"id":"42"}}'
```

```javascript
const response = await fetch('https://example.com/graphql', {
  method: 'POST',
  headers: { 'Content-Type': 'application/json' },
  body: JSON.stringify({
    query: 'mutation CreatePost($input: CreatePostInput!) { createPost(input: $input) { post { id title } } }',
    variables: { input: { title: 'Hello', body: 'My first post' } },
  }),
});
const { data, errors } = await response.json();
```

On the server a resolver does the work, here with Apollo Server or graphql-js:

```javascript
const resolvers = {
  Mutation: {
    createPost: async (_parent, { input }, context) => {
      const post = await context.db.posts.insert({ ...input, authorId: context.user.id });
      return { post };
    },
  },
};
```

Good to know:

- The answer has `data`, and `errors` when something failed. Many servers answer with status 200 even then, so check `errors`.
- Several mutation fields in one request run one after another, in the order written. Query fields may run at the same time. They are not one transaction unless the server makes them one.
- Pass values as variables, never by pasting them into the text. That keeps the types checked and avoids injection.
- One `input` type per mutation and one payload type as the result make it easy to add fields later.
- Send mutations with POST. GET is meant for queries only.

## What a handle is in Windows

A handle is a number that Windows gives a program to refer to an object that the system manages: a file, a process, a thread, a registry key, an event, a mutex, a pipe or a piece of shared memory. The program never touches the object itself. It passes the handle to API functions, and the kernel looks the number up in the handle table of that process, checks the rights that the handle carries and then works on the object.

The main facts:

- The type is `HANDLE`. You get one from functions such as `CreateFile`, `OpenProcess`, `CreateEvent` or `CreateThread`, and you give it back with `CloseHandle`.
- A handle is valid only in the process that owns it. The same number in another process means another object. To share an object, let a child process inherit the handle, copy it with `DuplicateHandle`, or open the object by its name.
- Each handle has an access mask, such as `GENERIC_READ` or `PROCESS_QUERY_LIMITED_INFORMATION`. Windows checks it against the security of the object when the handle is opened, and later calls only check the mask.
- The object lives as long as a handle or a kernel reference to it exists. A program that forgets `CloseHandle` leaks handles: the Handles column in Task Manager keeps growing.
- Failure looks different per function. Most return `NULL`, but `CreateFile`, `FindFirstFile` and `CreateToolhelp32Snapshot` return `INVALID_HANDLE_VALUE`, which is -1. `GetLastError` says why.
- `GetCurrentProcess()` and `GetCurrentThread()` return pseudo handles (-1 and -2) that always mean "myself" and need no closing.
- You can wait on many objects: `WaitForSingleObject(handle, milliseconds)` returns when a process or a thread ends, an event is set or a mutex is free.

```c
#include <windows.h>
#include <stdio.h>

int main(void) {
    HANDLE file = CreateFileW(L"C:\\Temp\\note.txt", GENERIC_READ, FILE_SHARE_READ, NULL,
                              OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    if (file == INVALID_HANDLE_VALUE) {
        printf("CreateFile failed: %lu\n", GetLastError());
        return 1;
    }
    char buffer[256];
    DWORD got = 0;
    if (ReadFile(file, buffer, sizeof buffer, &got, NULL))
        printf("read %lu bytes\n", got);
    CloseHandle(file);
    return 0;
}
```

Other things are called handles too, and they follow their own rules. A window handle (`HWND`) and the handles of drawing objects (`HDC`, `HBITMAP`, `HICON`) belong to the window system and are released with functions such as `DestroyWindow` and `DeleteObject`. An `HMODULE` is the address where a DLL is loaded. A registry key (`HKEY`) is closed with `RegCloseKey`, and a `SOCKET` with `closesocket`.

To see handles: Process Explorer shows the handles of a process in its lower pane, and its Find Handle or DLL search tells you which process keeps a file open. The command line tool `handle.exe` from Sysinternals does the same, Resource Monitor has a search under CPU, Associated Handles, and `(Get-Process -Id 1234).HandleCount` in PowerShell counts them.
