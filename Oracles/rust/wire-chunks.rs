//! Writes `Tests/Vectors/wire-chunks.jsonl`: what the Tern Rust SDK's wire gives for a
//! message encoded and chunked at a terminal's `apc` limit.
//!
//! `cargo run --bin wire-chunks -- <the Tern SDK's rust folder> <lines>`, which
//! `mise run oracles` runs on the pinned SDK. Each line is one body at one limit:
//! the input as `wire::encode` (or `wire::Encoder::encode`) takes it, the pieces
//! `wire::chunks` cuts it into, and the bytes `encode` writes. The inputs are fixed here.

#[path = "common.rs"]
mod common;

use serde_json::{Map, Value, json};
use tern_sdk::wire::{
    self, APC_LIMIT, Blob, Close, Encoder, Font, Frame, Message, Mode, Op, Open, Query, RevealAt,
    ScrollBy, Sheet, TextMode, WireNode,
};

use common::{bytes, fail, lines_argument, write_lines};

/// The chunk id given to `wire::encode`, the spec's own example.
const CHUNK: &str = "k7";

/// One line: the input, the pieces `wire::chunks` cuts the body into and the encoded
/// bytes. `chunk` is the id given to `wire::encode`, or none when an `Encoder` that had
/// chunked `earlier` messages before chose it.
fn line(
    case: &str,
    verb: &str,
    params: &[(&str, &str)],
    body: &[u8],
    limit: usize,
    origin: Origin,
    encoded: &[u8],
) -> Value {
    let (via, chunk, earlier) = match origin {
        Origin::Encode => ("encode", json!(CHUNK), Value::Null),
        Origin::Encoder(earlier) => ("encoder", Value::Null, json!(earlier)),
    };
    let params: Vec<Value> = params.iter().map(|(k, v)| json!([k, v])).collect();
    let pieces: Vec<Value> = wire::chunks(body, limit).map(bytes).collect();
    json!({
        "case": case,
        "via": via,
        "verb": verb,
        "params": params,
        "body": bytes(body),
        "limit": limit,
        "chunk": chunk,
        "earlier": earlier,
        "pieces": pieces,
        "encoded": bytes(encoded),
    })
}

/// Which of the wire's two encoders wrote a line.
#[derive(Clone, Copy)]
enum Origin {
    /// `wire::encode` with the chunk id `CHUNK`.
    Encode,
    /// `Encoder::encode`, after the encoder chunked this many messages.
    Encoder(usize),
}

/// A line written by `wire::encode`.
fn encoded(case: &str, verb: &str, params: &[(&str, &str)], body: &[u8], limit: usize) -> Value {
    let bytes = wire::encode(verb, params, body, limit, CHUNK);
    line(case, verb, params, body, limit, Origin::Encode, &bytes)
}

/// A line written by `encoder`, which has chunked `earlier` messages before.
fn through(case: &str, encoder: &mut Encoder, message: &Message, earlier: usize) -> Value {
    let body = message
        .body()
        .unwrap_or_else(|error| fail(&format!("{case}: no body: {error}")));
    let bytes = encoder
        .encode(message)
        .unwrap_or_else(|error| fail(&format!("{case}: not encoded: {error}")));
    let limit = encoder.limit();
    let params = message.params();
    line(
        case,
        message.verb(),
        &params,
        body.as_bytes(),
        limit,
        Origin::Encoder(earlier),
        &bytes,
    )
}

/// A JSON object's members as a map.
fn object(value: Value) -> Map<String, Value> {
    match value {
        Value::Object(map) => map,
        _ => fail("not an object"),
    }
}

/// Bodies given to `wire::encode` as bytes, each with its verb and parameters.
fn bodies() -> Vec<(
    &'static str,
    &'static str,
    Vec<(&'static str, &'static str)>,
    Vec<u8>,
)> {
    let f = |case, body: &[u8]| (case, "f", Vec::new(), body.to_vec());
    vec![
        // The SDK's one test of `encode`, its documentation example.
        ("sdk-encode-doc-example", "o", Vec::new(), br#"{"id":"s1"}"#.to_vec()),
        f("empty", b""),
        f(
            "ascii-json",
            br#"{"sf":"s1","s":1,"ops":[["text","main.t","append","hello, world"]]}"#,
        ),
        f("parameter-shaped-start", b"k=v;rest"),
        f("parameter-segments", br#"a=1;b=2;c=3;{"x":"y"}"#),
        f("json-holding-parameter-shapes", br#"{"t":"x;k=v;y;m=1;c=2;","u":";a=b;"}"#),
        f("parameter-key-and-value-bytes", b"A_z-9=v!~;Z=;=x;k=v w;end"),
        f("parameter-without-semicolon", b"xk=vk=vk=vk=v"),
        f(
            "parameter-longer-than-limits",
            b"key=0123456789abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz;tail",
        ),
        f("utf8-two-byte", "éñüßøçå".as_bytes()),
        f("utf8-three-byte", "€中文한글".as_bytes()),
        f("utf8-four-byte", "😀𝄞🜁".as_bytes()),
        f("combining-sequence", "e\u{301}a\u{308}o\u{302}\u{323}".as_bytes()),
        f("emoji-with-joiner", "👩\u{200d}💻👨\u{200d}👩\u{200d}👧\u{200d}👦".as_bytes()),
        f(
            "json-holding-multibyte-text",
            "{\"sf\":\"s1\",\"s\":2,\"ops\":[[\"text\",\"main.t\",\"append\",\"Grüße, 世界 👋🏽 e\u{301} ;k=v;\"]]}"
                .as_bytes(),
        ),
        f("not-utf8", b"\xff\xfe\x80\x80a\xc3"),
        f("continuation-bytes-only", b"\x80\x80\x80\x80\x80\x80\x80\x80\x80\x80"),
        (
            "blob-body-with-mime",
            "b",
            vec![("mime", "image/png")],
            b"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk".to_vec(),
        ),
    ]
}

/// Each kind of program message the wire encodes.
fn messages() -> Vec<(&'static str, Message)> {
    let node = WireNode {
        id: "main.c".into(),
        k: "card".into(),
        p: object(json!({"head": "Déploy ✓", "tone": "accent"})),
        c: vec![WireNode {
            id: "main.c.t".into(),
            k: "text".into(),
            p: object(json!({"text": "k=v;é"})),
            c: Vec::new(),
        }],
    };
    let blob = |data: &[u8], mime: Option<&str>| {
        Blob::new(data.to_vec(), mime.map(str::to_owned))
            .unwrap_or_else(|error| fail(&format!("no blob: {error}")))
    };
    vec![
        (
            "query-hello",
            Message::Query(Query::Hello {
                app: Some("demo".into()),
                ver: Some("1.0.0".into()),
                features: vec!["edit".into(), "undo".into(), "send".into()],
            }),
        ),
        (
            "query-hello-bare",
            Message::Query(Query::Hello {
                app: None,
                ver: None,
                features: Vec::new(),
            }),
        ),
        (
            "query-blobs",
            Message::Query(Query::Blobs {
                ids: vec![wire::blob_id(b"a"), wire::blob_id(b"b")],
            }),
        ),
        (
            "open",
            Message::Open(Open {
                id: "s1".into(),
                mode: Some(Mode::Screen),
                title: Some("Tïtle ;k=v;".into()),
                role: Some("app".into()),
                listen: Some(true),
                adopt: Some(false),
                closable: Some(true),
                chat: Some(false),
                font: Some(Font::Sans),
            }),
        ),
        (
            "open-minimal",
            Message::Open(Open {
                id: "s1".into(),
                ..Open::default()
            }),
        ),
        (
            "frame",
            Message::Frame(Frame {
                sf: "s1".into(),
                s: 7,
                ops: vec![
                    Op::Add {
                        parent: "main".into(),
                        before: None,
                        node,
                    },
                    Op::Set {
                        id: "main.c".into(),
                        props: object(json!({"tone": null, "max": 2})),
                    },
                    Op::Text {
                        id: "main.c.t".into(),
                        mode: TextMode::Append,
                        text: "😀 m=1;".into(),
                    },
                    Op::Text {
                        id: "main.c.t".into(),
                        mode: TextMode::Replace,
                        text: String::new(),
                    },
                    Op::Splice {
                        id: "main.c.t".into(),
                        at: 2,
                        del: 1,
                        text: "€".into(),
                    },
                    Op::Move {
                        id: "main.c".into(),
                        parent: "main".into(),
                        before: Some("main.d".into()),
                    },
                    Op::Del {
                        id: "main.d".into(),
                    },
                    Op::Settle {
                        id: "main.c".into(),
                    },
                    Op::Focus {
                        id: Some("main.c.f".into()),
                    },
                    Op::Focus { id: None },
                    Op::Reveal {
                        id: "main.c".into(),
                        at: RevealAt::Nearest,
                    },
                    Op::Scroll {
                        id: "main.c".into(),
                        by: ScrollBy::PageDown,
                    },
                    Op::Suspend,
                    Op::Resume,
                ],
            }),
        ),
        (
            "frame-without-ops",
            Message::Frame(Frame {
                sf: "s1".into(),
                s: 1,
                ops: Vec::new(),
            }),
        ),
        (
            "blob-with-mime",
            Message::Blob(blob(b"\x89PNG\r\n\x1a\n\x00\xff;k=v;", Some("image/png"))),
        ),
        (
            "blob-without-mime",
            Message::Blob(blob("plain text ☃".as_bytes(), None)),
        ),
        ("blob-empty", Message::Blob(blob(b"", None))),
        (
            "sheet",
            Message::Sheet(Sheet {
                sf: Some("s1".into()),
                name: "theme_1".into(),
                css: Some("[data-surface=app] .card { color: red; content: \"✓;k=v;\" }".into()),
            }),
        ),
        (
            "sheet-removal",
            Message::Sheet(Sheet {
                sf: None,
                name: "theme_1".into(),
                css: None,
            }),
        ),
        (
            "close",
            Message::Close(Close {
                id: "s1".into(),
                keep: true,
            }),
        ),
    ]
}

/// A body of `length` bytes cycling through lowercase letters and digits.
fn filler(length: usize) -> Vec<u8> {
    b"abcdefghijklmnopqrstuvwxyz0123456789"
        .iter()
        .copied()
        .cycle()
        .take(length)
        .collect()
}

fn main() {
    let expected = lines_argument();
    // Every limit from 0 (which the wire takes and cuts as 1) to 64, and the default.
    let limits: Vec<usize> = (0..=64).chain([APC_LIMIT]).collect();
    let mut lines = Vec::new();
    for (case, verb, params, body) in bodies() {
        for &limit in &limits {
            lines.push(encoded(case, verb, &params, &body, limit));
        }
    }
    for (case, message) in messages() {
        for &limit in &limits {
            lines.push(through(case, &mut Encoder::new(limit), &message, 0));
        }
    }
    for &limit in limits.iter().filter(|&&limit| limit > 0) {
        for length in [limit - 1, limit, limit + 1] {
            lines.push(encoded("limit-boundary", "f", &[], &filler(length), limit));
        }
    }
    // One encoder numbering its chunk sequences: every tenth message fits and takes none.
    let mut encoder = Encoder::new(16);
    let long = Message::Close(Close {
        id: "s1".into(),
        keep: true,
    });
    let short = Message::Sheet(Sheet {
        sf: None,
        name: "a".into(),
        css: None,
    });
    let mut earlier = 0;
    for index in 1..=41 {
        let fits = index % 10 == 0;
        let message = if fits { &short } else { &long };
        lines.push(through("encoder-sequence", &mut encoder, message, earlier));
        if !fits {
            earlier += 1;
        }
    }
    // One encoder whose limit changes between messages (a later `hello`'s `apc`): each
    // message is cut at the limit in use, and the ids go on counting.
    let length = long
        .body()
        .unwrap_or_else(|error| fail(&format!("no body: {error}")))
        .len();
    let mut encoder = Encoder::new(16);
    let mut earlier = 0;
    for limit in [16, 64, 8, length, length - 1, 0, APC_LIMIT, 1] {
        encoder.set_limit(limit);
        lines.push(through("encoder-set-limit", &mut encoder, &long, earlier));
        if length > limit {
            earlier += 1;
        }
    }
    write_lines(&lines, expected);
}
