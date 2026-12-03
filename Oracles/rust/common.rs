//! What the Rust oracles share: their arguments, how they write bytes, and their output.

#![allow(dead_code, reason = "each oracle uses part of it")]

use std::io::{BufWriter, Write as _};
use std::path::Path;
use std::process::exit;

use base64::Engine as _;
use base64::engine::general_purpose::STANDARD;
use serde_json::{Map, Value, json};
use tern_sdk::reconcile::Doc;

/// Stops the oracle with a message; the harness reports the exit.
pub fn fail(message: &str) -> ! {
    eprintln!("{message}");
    exit(2)
}

/// The oracle's arguments: the folder of the SDK's `rust` crate and the number of lines
/// it writes. The folder must be the one this program was built against (`../../sdk/rust`
/// beside the copy of `Oracles/` it was built from), so a binary built from another
/// SDK cannot answer for this run's export.
pub fn lines_argument() -> usize {
    let arguments: Vec<String> = std::env::args().collect();
    let [_, sdk, lines] = arguments.as_slice() else {
        fail("usage: <oracle> <the Tern SDK's rust folder> <lines>")
    };
    checked(sdk, lines)
}

/// The arguments of an oracle that reads another oracle's vector: those of
/// `lines_argument`, then the path of that vector, as this run wrote it.
pub fn lines_and_vector_arguments() -> (usize, String) {
    let arguments: Vec<String> = std::env::args().collect();
    let [_, sdk, lines, vector] = arguments.as_slice() else {
        fail("usage: <oracle> <the Tern SDK's rust folder> <lines> <the vector it reads>")
    };
    (checked(sdk, lines), vector.clone())
}

/// The number of lines, once the SDK's folder is the one the program was built against.
fn checked(sdk: &str, lines: &str) -> usize {
    let built = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../sdk/rust");
    match (Path::new(sdk).canonicalize(), built.canonicalize()) {
        (Ok(given), Ok(built)) if given == built => {}
        _ => fail(&format!(
            "{sdk} is not the SDK this oracle was built against"
        )),
    }
    lines
        .parse()
        .unwrap_or_else(|_| fail(&format!("{lines} is not a number of lines")))
}

/// Bytes as standard base64, padded.
fn base64(bytes: &[u8]) -> String {
    STANDARD.encode(bytes)
}

/// Bytes written whole: a JSON string when they are UTF-8, else `{"base64": …}`.
fn whole(bytes: &[u8]) -> Value {
    match std::str::from_utf8(bytes) {
        Ok(text) => Value::String(text.to_owned()),
        Err(_) => json!({ "base64": base64(bytes) }),
    }
}

/// Bytes shorter than this are written whole, and a run covering fewer is not a run.
const LONG: usize = 1024;
/// The longest unit a run repeats.
const PERIOD: usize = 64;

/// Bytes as every vector writes them: whole (see `whole`), or, when they hold a run of at
/// least `LONG` bytes repeating a unit of at most `PERIOD` bytes, an array of
/// `[bytes, repeat]` parts, each part's bytes written whole, that make them in order once
/// each part's bytes are repeated that many times.
pub fn bytes(data: &[u8]) -> Value {
    let mut parts = Vec::new();
    let (mut literal, mut at) = (0, 0);
    while data.len() >= LONG && at < data.len() {
        let Some((period, count)) = run(&data[at..]) else {
            at += 1;
            continue;
        };
        if literal < at {
            parts.push(json!([whole(&data[literal..at]), 1]));
        }
        parts.push(json!([whole(&data[at..at + period]), count]));
        at += period * count;
        literal = at;
    }
    if parts.is_empty() {
        return whole(data);
    }
    if literal < data.len() {
        parts.push(json!([whole(&data[literal..]), 1]));
    }
    Value::Array(parts)
}

/// The run at the start of `data` with the shortest unit that repeats over at least `LONG`
/// bytes: the unit's length and how many times it repeats.
fn run(data: &[u8]) -> Option<(usize, usize)> {
    (1..=PERIOD.min(data.len() / 2)).find_map(|period| {
        let unit = &data[..period];
        let count = data
            .chunks_exact(period)
            .take_while(|block| *block == unit)
            .count();
        (period * count >= LONG).then_some((period, count))
    })
}

/// The name of an enum value's variant, as its derived `Debug` writes it.
pub fn variant(value: &impl std::fmt::Debug) -> String {
    let debug = format!("{value:?}");
    let end = debug.find(['(', ' ', '{']).unwrap_or(debug.len());
    debug[..end].to_owned()
}

/// Writes one compact JSON value per line to standard output, after checking that there
/// are as many as the harness expects.
pub fn write_lines(lines: &[Value], expected: usize) {
    if lines.len() != expected {
        fail(&format!(
            "wrote {} lines, not the {expected} scripts/oracles.py expects",
            lines.len()
        ));
    }
    let mut out = BufWriter::new(std::io::stdout().lock());
    for line in lines {
        let written = serde_json::to_writer(&mut out, line)
            .and_then(|()| out.write_all(b"\n").map_err(serde_json::Error::io));
        if let Err(error) = written {
            fail(&format!("cannot write the vector: {error}"));
        }
    }
    if let Err(error) = out.flush() {
        fail(&format!("cannot write the vector: {error}"));
    }
}

/// A view's regions as the vectors of the reconciler write them: `main`, `dock` and
/// `layer`, each the wire node with the ids the SDK derived, or null.
pub fn regions(doc: &Doc) -> Value {
    let mut out = Map::new();
    for (name, tree) in ["main", "dock", "layer"].into_iter().zip(doc.regions()) {
        let node = match tree {
            Some(tree) => serde_json::to_value(tree.wire())
                .unwrap_or_else(|error| fail(&format!("cannot write a node: {error}"))),
            None => Value::Null,
        };
        out.insert(name.to_owned(), node);
    }
    Value::Object(out)
}
