# Reverse engineering a game's network protocol

Everything an online game shows you arrived in a packet, and everything you do leaves in one. Understanding the protocol lets you build meters, map tools, packet loggers, private test servers and headless clients. It is also where you learn what the server trusts and what it checks.

## Step 1: capture and look

1. Capture with Wireshark while doing one simple thing in the game, then again while doing another.
2. Note the transport. TCP means a stream that you must split into messages. UDP means datagrams, usually with the game's own layer for reliability and ordering (ENet, KCP, RakNet, Steam Networking Sockets, QUIC, or home-made).
3. Look at the bytes. Readable text or repeating structure means plain data. Bytes that look uniformly random mean compression or encryption.
4. HTTP and WebSocket traffic (lobbies, shops, profiles, many mobile games) is best read with an intercepting proxy such as mitmproxy. See the API pack. Certificate pinning must be dealt with on the client first.

## Step 2: find the framing

A stream protocol needs a way to tell where each message ends. The usual header is some mix of:

- length (2 or 4 bytes, or a variable-length integer),
- message type or "opcode",
- sequence number,
- checksum.

Find it by sending things of known, different sizes (a chat line of 1 character, then 10, then 50) and watching which field grows.

## Step 3: get behind the encryption

Do not attack the cipher. The client has the plain data before it encrypts and after it decrypts.

- Find the functions that call `send`, `sendto`, `WSASend`, `recv`, or the TLS library's write and read functions (`SSL_write`, `SSL_read`, or the Windows `EncryptMessage`). Walk up the call stack from `send`: one level up is usually the encryption step, the level above that builds the plain message.
- Hook the function that receives the plain buffer and log every message with its direction. This "packet logger" is the central tool for the rest of the work.
- Key exchange happens during login. Session keys are often derived from a login proof (SRP in older games) or come from a TLS-style handshake. Reading the handshake code tells you where the key is stored, which lets an outside tool decrypt a capture.

## Step 4: identify messages

- Find the dispatch. On receive, the client looks up a handler by opcode: a large `switch`, or a table of function pointers indexed by opcode, or a hash map filled at start-up by registration calls. Either form gives you the complete list of opcodes with the handler for each.
- Name handlers by what they do: strings they refer to, the interface they update, the game functions they call. Names leak in many builds through logging or reflection, so search for the opcode names as strings first.
- For outgoing messages, find the callers of the "send message" function. Each caller builds one kind of message.

## Step 5: decode the fields

Read the handler. It reads the fields in order, so the handler *is* the format specification.

Common building blocks:

| Encoding | How to recognise it |
|---|---|
| Fixed-size integers and floats, little-endian | Plain reads of 1, 2, 4, 8 bytes |
| Variable-length integers | A loop reading 7 bits at a time while the top bit is set |
| Strings | Length prefix then bytes, or bytes up to a zero |
| Bit packing | A reader object with "read N bits" calls. Common for positions and flags |
| Packed identifiers | A mask byte saying which bytes of a 64-bit id follow |
| Protocol Buffers | Tag bytes like `08`, `12`, `1A`. Descriptors are often embedded in the binary and can be extracted to rebuild the `.proto` files |
| FlatBuffers, MessagePack, JSON, BSON | Recognisable library code and constants |
| Delta compression | Only fields that changed are sent, preceded by a bitmask of which ones |

Write each message down as a structure and build a parser in a scripting language. Feed your packet log through it. Every parse error is a field you misunderstood.

A Wireshark dissector in Lua makes captures readable for everyone working on the project:

```lua
local proto = Proto("mygame", "My Game Protocol")
local f_len  = ProtoField.uint16("mygame.len", "Length", base.DEC)
local f_op   = ProtoField.uint16("mygame.op", "Opcode", base.HEX)
proto.fields = { f_len, f_op }

function proto.dissector(buffer, pinfo, tree)
  pinfo.cols.protocol = "MYGAME"
  local t = tree:add(proto, buffer())
  t:add_le(f_len, buffer(0, 2))
  t:add_le(f_op,  buffer(2, 2))
end

DissectorTable.get("tcp.port"):add(4000, proto)
```

## Step 6: use what you learned

- Passive tools: read the stream and show information (damage meters, map trackers, market loggers). They change nothing.
- Proxy: sit between client and server, with the ability to read, drop, change or add messages.
- Emulated server: answer the client yourself. This is how private test servers and game preservation projects start, and it is the best place to experiment, because nobody else is affected.
- Headless client: speak the protocol without the game. You must implement login, keep-alives, movement and every message the server expects, in the right order and timing.

## What the server checks

A well-built server treats every message as a request, not a fact:

- Is this action allowed in the current state (alive, not stunned, in range, off cooldown, enough resources)?
- Is the movement possible (speed, no passing through walls, no teleporting)?
- Is the rate plausible (messages per second, actions per minute)?
- Does the sequence make sense (did the client ever receive the object it now interacts with)?

When a server skips a check, the client can lie about that thing. Finding such gaps on a server you run, or reporting them to a studio, is ordinary security testing. Using them on other people's live servers is cheating and may be unlawful access.

## Keeping up with updates

Opcodes are often renumbered in every build precisely to break tools. Keep handlers identified by signature (see "Signatures and offsets that survive updates"), regenerate the opcode table from the dispatch code after each patch, and keep your message definitions separate from the numbers.
