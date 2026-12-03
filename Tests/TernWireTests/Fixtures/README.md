# Recordings

What a program on Tern's TypeScript SDK 0.2.0 sent a terminal over the Tern Surface Protocol: the elements program, which sends every element of the reference, a page a recording.

| Recording | What happens |
| --- | --- |
| `tern-sdk-0.2.0-elements-<page>` | Every element of the reference's page `elements/<page>.md` (`chrome`, `data`, `el`, `input`, `layout`, `lists`, `motion`, `text`, `work`) with every prop the page lists, sample data under a `rule` per screen. |

Each recording is two files:

- `<name>.raw`: every byte the program wrote to the pty, in order, the protocol's messages among the other terminal output.
- `<name>.jsonl`: one JSON object per protocol message, in order, a chunked message as one object with its chunks joined. `verb` is the message's verb, `params` its parameters other than the chunking ones, `bytes` the length of its body, `body` the body parsed, and `t` the seconds since the program started. A line with `verb` `e` is an event the terminal sent, and one with `verb` `r` a reply; every other line is a message the program sent.

The program opened one surface for the page, sent the sample blobs the page names, then a frame for each screen under a `rule` naming it. A stand-in terminal answered `hello` with every feature Tern 0.4.3 lists (`blobs`, `settle`, `adopt`, `dock`, `reduce-motion`, `aside`, `scroll`, `styles`, `flow` and `font`), and acknowledged each frame as it drew it.

- The `.jsonl` lists the stand-in's `hello` reply, as an `r` line, and each `ack`, as an `e` line right after its frame.
- `t` is a step clock: 0.25 s for each message the program wrote before the line, so a run that sends the same messages gives the same files.

The sample data is our own: the reference's pages give its shapes, not its text. Nothing in the recordings comes from a person: the names, paths and numbers are sample data. The SDK is MIT (see `THIRD_PARTY_NOTICES.md`).

## JSONTestSuite

`JSONTestSuite/` holds the 318 parsing cases of [JSONTestSuite](https://github.com/nst/JSONTestSuite) at commit `1ef36fa01286573e846ac449e8683f8833c5b26a`, copied unchanged from its `test_parsing/` (MIT; see `THIRD_PARTY_NOTICES.md`). A `y_` case must be read, an `n_` case must not, and an `i_` case may go either way. The files are kept byte for byte: Git treats them as binary, and no fixer or checker reads them.
