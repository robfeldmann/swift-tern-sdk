//! What the Rust oracles share: their arguments, how they write bytes, and their output.

#![allow(dead_code, reason = "each oracle uses part of it")]

use std::io::{BufWriter, Write as _};
use std::path::Path;
use std::process::exit;

use base64::Engine as _;
use base64::engine::general_purpose::STANDARD;
use serde_json::{Value, json};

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
pub fn base64(bytes: &[u8]) -> String {
    STANDARD.encode(bytes)
}

/// Bytes as a JSON string when they are UTF-8, else as `{"base64": …}`.
pub fn text_or_base64(bytes: &[u8]) -> Value {
    match std::str::from_utf8(bytes) {
        Ok(text) => Value::String(text.to_owned()),
        Err(_) => json!({ "base64": base64(bytes) }),
    }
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
