//! Writes `Tests/Vectors/input-items.jsonl`: what the Tern Rust SDK's input parser
//! (`input::Parser`) gives for fixed byte streams fed in fixed splits.
//!
//! `cargo run --bin input-items -- <the Tern SDK's rust folder> <lines>`, which
//! `mise run oracles` runs on the pinned SDK. Each line is one stream fed one way: the
//! bytes, where the feeds are cut, after which bytes `flush` is called, and every item
//! the parser returned, in order. The streams are fixed here.

#[path = "common.rs"]
mod common;

use serde_json::{Value, json};
use tern_sdk::input::{Item, MAX_MESSAGE, Parser};

use common::{base64, lines_argument, variant, write_lines};

/// One way to feed a stream: the offsets where one feed ends and the next begins, and
/// the offsets after whose feed `flush` is called.
#[derive(Clone, PartialEq, Eq)]
struct Run {
    splits: Vec<usize>,
    flushes: Vec<usize>,
}

/// A stream: parts, each repeated a number of times, and how it is fed.
struct Stream {
    case: &'static str,
    parts: Vec<(Vec<u8>, usize)>,
    runs: Vec<Run>,
}

fn run(splits: &[usize], flushes: &[usize]) -> Run {
    Run {
        splits: splits.to_vec(),
        flushes: flushes.to_vec(),
    }
}

/// An APC string as Tern writes it.
fn apc(verb: &str, body: &str) -> Vec<u8> {
    format!("\x1b_tsp;{verb};{body}\x1b\\").into_bytes()
}

/// The same message as an OSC 877 string through a Windows ConPTY, ended by `end`.
fn osc(verb: &str, body: &str, end: &str) -> Vec<u8> {
    format!("\x1b]877;tsp;{verb};{body}{end}").into_bytes()
}

/// The SDK's session tests' `hello` reply (`tests/session.rs`).
fn hello(credits: u32) -> Vec<u8> {
    let body = json!({"r": "hello", "v": 1, "term": "tern", "ver": "0.4.3",
        "kinds": ["col", "text", "el"], "features": ["flow", "styles"],
        "apc": 65536, "credits": credits, "cols": 100, "dark": false, "reduceMotion": false});
    format!("\x1b_tsp;r;{body}\x1b\\").into_bytes()
}

/// The SDK's session tests' event (`tests/session.rs`).
fn event(body: &Value) -> Vec<u8> {
    format!("\x1b_tsp;e;{body}\x1b\\").into_bytes()
}

/// The SDK's session tests' DA1 answer.
const DA1: &[u8] = b"\x1b[?62;52;c";

const ACK: &str = r#"{"ev":"ack","sf":"s1","s":3}"#;

fn join(pieces: &[&[u8]]) -> Vec<u8> {
    pieces.concat()
}

/// A stream fed whole, split at every byte, cut in half, and in the given extra runs,
/// each with and without a final flush.
fn small(case: &'static str, bytes: Vec<u8>, extra: Vec<Run>) -> Stream {
    let length = bytes.len();
    let every: Vec<usize> = (1..length).collect();
    let half: Vec<usize> = if length >= 2 {
        vec![length / 2]
    } else {
        Vec::new()
    };
    let mut runs: Vec<Run> = Vec::new();
    let plain = [Vec::new(), every, half].into_iter();
    let candidates = plain.flat_map(|splits| [run(&splits, &[]), run(&splits, &[length])]);
    for candidate in candidates.chain(extra) {
        if !runs.contains(&candidate) {
            runs.push(candidate);
        }
    }
    Stream {
        case,
        parts: vec![(bytes, 1)],
        runs,
    }
}

/// A message whose bytes before its terminator number `held`, a JSON object padded with
/// spaces, followed by a key.
fn large(case: &'static str, held: usize) -> Stream {
    let head = b"\x1b_tsp;e;{\"ev\":\"big\"".to_vec();
    let spaces = held - head.len() - 1;
    let tail = b"}\x1b\\z".to_vec();
    let length = held + 3;
    let mebibytes: Vec<usize> = (1..=held / (1 << 20)).map(|n| n << 20).collect();
    Stream {
        case,
        parts: vec![(head, 1), (b" ".to_vec(), spaces), (tail, 1)],
        runs: vec![
            run(&[], &[]),
            run(&[held], &[]),
            run(&[held + 1], &[]),
            run(&[held], &[held]),
            run(&mebibytes, &[length]),
        ],
    }
}

fn streams() -> Vec<Stream> {
    let routed = [
        json!({"ev": "action", "sf": "s1", "id": "main.f.go", "act": "click", "values": {"notify": false}}),
        json!({"ev": "action", "sf": "s1", "id": "main.f.go", "act": "rerun"}),
        json!({"ev": "action", "sf": "s1", "id": "main.f.go", "act": "copy"}),
        json!({"ev": "change", "sf": "s1", "id": "main.f.n", "value": "on", "checked": true}),
        json!({"ev": "action", "sf": "s1", "id": "main.f.go", "act": "other"}),
        json!({"ev": "action", "sf": "s2", "id": "main.f.go", "act": "click"}),
    ];
    let mut routed: Vec<u8> = routed.iter().flat_map(event).collect();
    routed.extend_from_slice(b"q");
    let hour12 = json!({"r": "hello", "v": 1, "term": "tern", "kinds": ["col"], "hour12": true});
    let resize = r#"{"ev":"resize","sf":"s1","cols":120,"visible":true}"#;
    let cut_message = join(&[
        b"\x1b_tsp;e;{\"ev\":",
        br#""ack","sf":"s1","s":4}"#,
        b"\x1b\\",
    ]);
    let cut_at = b"\x1b_tsp;e;{\"ev\":".len();
    // After the ESC of the message's ST.
    let st_at = apc("e", ACK).len() - 1;
    // After the cut clipboard prefix that follows the cut OSC 877 message.
    let packet_at = osc("e", ACK, "\x07").len() + b"\x1b]552".len();
    vec![
        // The SDK's own input tests (src/input.rs) and the streams its session tests
        // feed (tests/session.rs).
        small(
            "sdk-input-doc-example",
            b"x\x1b_tsp;e;{\"ev\":\"ack\",\"sf\":\"s1\",\"s\":3}\x1b\\y".to_vec(),
            Vec::new(),
        ),
        small(
            "sdk-input-clipboard-split",
            b"a\x1b]5522;type=read;Zm9v\x1b\\b".to_vec(),
            vec![run(&[5], &[])],
        ),
        small(
            "sdk-input-clipboard-in-paste",
            b"\x1b[200~\x1b]5522;x\x07\x1b[201~".to_vec(),
            Vec::new(),
        ),
        small(
            "sdk-session-handshake-batch",
            join(&[
                &hello(2),
                DA1,
                b"x\x1b[200~paste\x1b[201~",
                &event(&json!({"ev":"theme","dark":true})),
            ]),
            Vec::new(),
        ),
        small(
            "sdk-session-da1-before-hello",
            join(&[DA1, &hello(2)]),
            Vec::new(),
        ),
        small(
            "sdk-session-hour12-hello",
            apc("r", &hour12.to_string()),
            Vec::new(),
        ),
        small("sdk-session-routed-events", routed, Vec::new()),
        small("sdk-session-lone-escape", b"\x1b".to_vec(), Vec::new()),
        small(
            "sdk-session-escape-then-arrow",
            b"\x1b[A".to_vec(),
            vec![run(&[1], &[1])],
        ),
        small(
            "sdk-session-ack",
            event(&json!({"ev":"ack","sf":"s1","s":1})),
            Vec::new(),
        ),
        // Replies and events, as APC and as OSC 877, ended by ST and by BEL.
        small("apc-event-st", apc("e", resize), Vec::new()),
        small(
            "apc-event-bel",
            format!("\x1b_tsp;e;{resize}\x07").into_bytes(),
            Vec::new(),
        ),
        small("osc877-event-st", osc("e", resize, "\x1b\\"), Vec::new()),
        small("osc877-event-bel", osc("e", ACK, "\x07"), Vec::new()),
        small(
            "osc877-reply-hello-bel",
            osc(
                "r",
                r#"{"r":"hello","v":1,"term":"tern","apc":4096,"credits":1}"#,
                "\x07",
            ),
            Vec::new(),
        ),
        small(
            "apc-reply-blobs",
            apc("r", r#"{"r":"blobs","have":["ab12"]}"#),
            Vec::new(),
        ),
        small(
            "apc-reply-unknown",
            apc("r", r#"{"r":"later","x":[1,2]}"#),
            Vec::new(),
        ),
        small(
            "apc-reply-hello-ill-typed",
            apc("r", r#"{"r":"hello","v":1,"apc":"big"}"#),
            Vec::new(),
        ),
        small(
            "apc-event-select-integer-item",
            apc("e", r#"{"ev":"select","sf":"s1","id":"main.st","item":3}"#),
            Vec::new(),
        ),
        small(
            "apc-event-unknown",
            apc("e", r#"{"ev":"novel","sf":"s1","n":1.5,"t":"Grüße 😀"}"#),
            Vec::new(),
        ),
        small(
            "apc-event-without-ev",
            apc("e", r#"{"sf":"s1"}"#),
            Vec::new(),
        ),
        small(
            "apc-parameters-skipped",
            format!("\x1b_tsp;e;c=k7;m=1;{ACK}\x1b\\").into_bytes(),
            Vec::new(),
        ),
        small(
            "apc-segment-not-a-parameter",
            format!("\x1b_tsp;e;x;{ACK}\x1b\\").into_bytes(),
            Vec::new(),
        ),
        small(
            "apc-messages-dropped",
            join(&[
                b"1",
                &apc("q", ACK),
                b"2",
                &apc("e", "[1]"),
                b"3",
                &apc("e", "{\"ev\":"),
                b"4",
                b"\x1b_tsp;\x1b\\",
                b"5",
                b"\x1b_tsp;e\x1b\\",
                b"6",
            ]),
            Vec::new(),
        ),
        // Keys, DA1 answers and clipboard packets around messages.
        small(
            "keys-between-messages",
            join(&[
                b"ab\x1b[A",
                &apc("e", ACK),
                b"c\x1bOP\x1b[1;5C",
                &osc("e", resize, "\x07"),
                b"d\r\x7f",
            ]),
            Vec::new(),
        ),
        small(
            "da1-answers",
            join(&[
                b"\x1b[?62;52;c",
                b"a",
                b"\x1b[?1;2c",
                b"\x1b[?c",
                b"\x1b[>0;95;0c",
                b"\x1b[?6n",
                b"\x1b[?62;52c",
                b"b",
            ]),
            Vec::new(),
        ),
        small(
            "clipboard-packets",
            join(&[
                b"\x1b]5522;type=read;Zm9v\x1b\\",
                b"x",
                b"\x1b]5522;type=write\x07",
                b"\x1b]5522;\x1b\\",
            ]),
            Vec::new(),
        ),
        small(
            "paste-that-looks-like-messages",
            join(&[
                b"\x1b[200~",
                &apc("e", ACK),
                &osc("e", ACK, "\x07"),
                DA1,
                b"\x1b]5522;type=read;Zm9v\x1b\\",
                b"\x1b[201~",
                &apc("e", ACK),
            ]),
            Vec::new(),
        ),
        small(
            "paste-end-marker-split",
            b"\x1b[200~text\x1b[201~z".to_vec(),
            vec![run(&[11], &[11]), run(&[13], &[13]), run(&[14], &[14])],
        ),
        // Undecided prefixes, followed by more bytes, with and without a flush between.
        small(
            "undecided-lone-escape-then-bytes",
            b"a\x1b[B".to_vec(),
            vec![run(&[2], &[]), run(&[2], &[2]), run(&[2], &[2, 4])],
        ),
        small(
            "undecided-cut-apc",
            join(&[b"\x1b_ts", &apc("e", ACK)[4..]]),
            vec![run(&[4], &[]), run(&[4], &[4]), run(&[2], &[2])],
        ),
        small(
            "undecided-cut-osc",
            join(&[
                b"\x1b]87",
                &osc("e", ACK, "\x07")[4..],
                b"\x1b]552",
                b"2;x\x07",
            ]),
            vec![
                run(&[4], &[]),
                run(&[4], &[4]),
                run(&[4, packet_at], &[4, packet_at]),
            ],
        ),
        small(
            "undecided-partial-csi",
            b"\x1b[1;5C".to_vec(),
            vec![run(&[5], &[]), run(&[5], &[5]), run(&[2], &[2])],
        ),
        small(
            "held-message-survives-flush",
            cut_message,
            vec![run(&[cut_at], &[cut_at])],
        ),
        small(
            "st-split-across-feeds",
            apc("e", ACK),
            vec![run(&[st_at], &[st_at]), run(&[st_at], &[])],
        ),
        small(
            "escape-and-bel-inside-messages",
            join(&[
                b"\x1b_tsp;e;{\"ev\":\"x\",\"t\":\"a\x1bb\"}\x1b\\",
                b"\x1b_tsp;e;{\"ev\":\"x\x07\"}\x1b\\",
            ]),
            Vec::new(),
        ),
        // What a Windows ConPTY sends: win32-input-mode keys and focus reports around a
        // message it turned into OSC 877.
        small(
            "conpty-input",
            join(&[
                b"\x1b[65;30;97;1;0;1_",
                &osc("e", ACK, "\x07"),
                b"\x1b[13;28;13;1;0;1_",
                b"\x1b[I",
                &osc("r", r#"{"r":"hello","v":1}"#, "\x1b\\"),
                b"\x1b[O",
            ]),
            Vec::new(),
        ),
        small(
            "other-terminal-reports",
            join(&[
                b"\x1b]11;rgb:1e1e/1e1e/1e1e\x1b\\",
                b"\x1b]10;?\x07",
                b"\x1bP1$r0m\x1b\\",
                b"\x1b[97u\x1b[97;5u",
            ]),
            Vec::new(),
        ),
        small(
            "garbage",
            join(&[
                b"\xff\xfe\x00\x7f\x80\xc3",
                b"\x1b\x1b",
                b"\x1b_tsq;e;{}\x1b\\",
                b"\x1b_\x07",
                b"\x1b\x1b_tsp;e;{\"ev\":\"ack\",\"sf\":\"s1\",\"s\":5}\x1b\\",
                b"\x1b]877;tsp\x1b\\",
                b"\x1b[\x80",
            ]),
            Vec::new(),
        ),
        // A message just within and just over the parser's size cap.
        large("message-at-size-cap", MAX_MESSAGE),
        large("message-over-size-cap", MAX_MESSAGE + 1),
    ]
}

/// One item as JSON, with how many bytes were fed when it came out and which call
/// returned it.
fn item(item: &Item, at: usize, by: &str) -> Value {
    let mut value = match item {
        Item::Keys(bytes) => json!({"type": "keys", "bytes": base64(bytes)}),
        Item::Reply(reply) => {
            json!({"type": "reply", "variant": variant(reply), "raw": reply.raw()})
        }
        Item::Event(event) => {
            json!({"type": "event", "variant": variant(event), "raw": event.raw()})
        }
        Item::Da1 => json!({"type": "da1"}),
        Item::Osc5522(bytes) => json!({"type": "osc5522", "bytes": base64(bytes)}),
    };
    if let Value::Object(map) = &mut value {
        map.insert("at".into(), json!(at));
        map.insert("by".into(), json!(by));
    }
    value
}

fn feed(bytes: &[u8], run: &Run) -> Vec<Value> {
    let mut parser = Parser::new();
    let mut items = Vec::new();
    let mut start = 0;
    for end in run.splits.iter().copied().chain([bytes.len()]) {
        for found in parser.feed(&bytes[start..end]) {
            items.push(item(&found, end, "feed"));
        }
        if run.flushes.contains(&end) {
            for found in parser.flush() {
                items.push(item(&found, end, "flush"));
            }
        }
        start = end;
    }
    items
}

fn main() {
    let expected = lines_argument();
    let mut lines = Vec::new();
    for stream in streams() {
        let bytes: Vec<u8> = stream
            .parts
            .iter()
            .flat_map(|(part, times)| part.repeat(*times))
            .collect();
        let input: Vec<Value> = stream
            .parts
            .iter()
            .map(|(part, times)| json!([base64(part), times]))
            .collect();
        for run in &stream.runs {
            let ordered = run.splits.windows(2).all(|pair| pair[0] < pair[1])
                && run.splits.iter().all(|&at| at > 0 && at < bytes.len())
                && run
                    .flushes
                    .iter()
                    .all(|at| *at == bytes.len() || run.splits.contains(at));
            if !ordered {
                common::fail(&format!(
                    "{}: a run's splits or flushes are not offsets",
                    stream.case
                ));
            }
            lines.push(json!({
                "case": stream.case,
                "input": input,
                "splits": run.splits,
                "flushes": run.flushes,
                "items": feed(&bytes, run),
            }));
        }
    }
    write_lines(&lines, expected);
}
