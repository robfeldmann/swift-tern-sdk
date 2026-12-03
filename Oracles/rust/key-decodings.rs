//! Writes `Tests/Vectors/key-decodings-rust.jsonl`: the keys the Tern Rust SDK's key decoder
//! (`keys::Decoder`) gives for the byte chunks of `Oracles/key-inputs.json`.
//!
//! `cargo run --bin key-decodings -- <the Tern SDK's rust folder> <lines>`, which
//! `mise run oracles` runs on the pinned SDK. `typescript/key-decodings.ts` feeds the same
//! chunks to the TypeScript SDK's `KeyDecoder`. Each line is one case fed to a new decoder,
//! `{"case", "group", "follow", "chunks", "keys", "flush", "pending"}`: the case's name, group
//! and `follow`; its chunks as the inputs file has them (bytes, or `{"flush": true}` for a
//! call to `Decoder::flush`); the keys each chunk's call returned, in order; the keys the
//! flush after the last chunk returned; and `Decoder::pending` after each chunk's call and
//! after that last flush. A key is `{"name", "text", "ctrl", "alt", "shift",
//! "meta", "is", "typed", "display"}`: the public fields of `Key` (`text` null when `None`),
//! the chords of the inputs file's list that `Key::is` answers true to, what `Key::typed`
//! returns (null for `None`), and the key as its `Display` writes it.
//!
//! Every case that is one chunk of 2 to 32 bytes that are not all printable ASCII is also fed
//! cut at each byte boundary: one line per cut, named `<case>@<bytes in the first chunk>`,
//! right after its case, with the case's group and `follow` and the two pieces as its chunks.

#[path = "common.rs"]
mod common;

use base64::Engine as _;
use base64::engine::general_purpose::STANDARD;
use serde_json::{Value, json};
use tern_sdk::keys::{Decoder, Key};

use common::{bytes, fail, lines_argument, write_lines};

/// The cases and the chords, as one file for both languages.
const INPUTS: &str = include_str!("../key-inputs.json");

/// The longest single chunk that is also fed cut at every byte boundary.
const LONGEST_SPLIT: usize = 32;

/// One step of a case: a call to `feed`, or to `flush`.
enum Step {
    Feed(Vec<u8>),
    Flush,
}

/// A step as the inputs file writes it: a string (UTF-8 bytes), `{"base64": …}`, or
/// `{"flush": true}`.
fn step(value: &Value) -> Step {
    match value {
        Value::String(text) => Step::Feed(text.as_bytes().to_vec()),
        Value::Object(map) if map.len() == 1 && map.get("flush") == Some(&Value::Bool(true)) => {
            Step::Flush
        }
        Value::Object(map) if map.len() == 1 => map
            .get("base64")
            .and_then(Value::as_str)
            .and_then(|text| STANDARD.decode(text).ok())
            .map_or_else(|| fail(&format!("{value} is not a chunk")), Step::Feed),
        _ => fail(&format!("{value} is not a chunk")),
    }
}

/// A key as the vector writes it.
fn key(key: &Key, chords: &[&str]) -> Value {
    let is: Vec<&str> = chords
        .iter()
        .copied()
        .filter(|chord| key.is(chord))
        .collect();
    json!({
        "name": key.name,
        "text": key.text,
        "ctrl": key.ctrl,
        "alt": key.alt,
        "shift": key.shift,
        "meta": key.meta,
        "is": is,
        "typed": key.typed(),
        "display": key.to_string(),
    })
}

/// The keys of one call, as an array.
fn keys(keys: &[Key], chords: &[&str]) -> Value {
    Value::Array(keys.iter().map(|k| key(k, chords)).collect())
}

/// One line: the steps fed to a new decoder, then a flush.
fn line(case: &str, group: &Value, follow: &Value, steps: &[Step], chords: &[&str]) -> Value {
    let mut decoder = Decoder::new();
    let mut chunks = Vec::new();
    let mut returned = Vec::new();
    let mut pending = Vec::new();
    for step in steps {
        match step {
            Step::Feed(data) => {
                chunks.push(bytes(data));
                returned.push(keys(&decoder.feed(data), chords));
            }
            Step::Flush => {
                chunks.push(json!({ "flush": true }));
                returned.push(keys(&decoder.flush(), chords));
            }
        }
        pending.push(decoder.pending());
    }
    let flush = keys(&decoder.flush(), chords);
    pending.push(decoder.pending());
    json!({
        "case": case,
        "group": group,
        "follow": follow,
        "chunks": chunks,
        "keys": returned,
        "flush": flush,
        "pending": pending,
    })
}

fn main() {
    let count = lines_argument();
    let inputs: Value = serde_json::from_str(INPUTS)
        .unwrap_or_else(|error| fail(&format!("key-inputs.json: {error}")));
    let chords: Vec<&str> = inputs["chords"]
        .as_array()
        .unwrap_or_else(|| fail("key-inputs.json has no chords"))
        .iter()
        .map(|chord| chord.as_str().unwrap_or_else(|| fail("a chord is not a string")))
        .collect();
    let cases = inputs["cases"]
        .as_array()
        .unwrap_or_else(|| fail("key-inputs.json has no cases"));
    let mut lines = Vec::new();
    for entry in cases {
        let case = entry["case"].as_str().unwrap_or_else(|| fail("a case has no name"));
        let (group, follow) = (&entry["group"], &entry["follow"]);
        let steps: Vec<Step> = entry["chunks"]
            .as_array()
            .unwrap_or_else(|| fail(&format!("{case} has no chunks")))
            .iter()
            .map(step)
            .collect();
        lines.push(line(case, group, follow, &steps, &chords));
        if let [Step::Feed(data)] = steps.as_slice()
            && (2..=LONGEST_SPLIT).contains(&data.len())
            && !data.iter().all(|b| (0x20..=0x7e).contains(b))
        {
            for cut in 1..data.len() {
                let pieces = [Step::Feed(data[..cut].to_vec()), Step::Feed(data[cut..].to_vec())];
                lines.push(line(&format!("{case}@{cut}"), group, follow, &pieces, &chords));
            }
        }
    }
    write_lines(&lines, count);
}
