//! Writes `Tests/Vectors/reconciler-cases-rust.jsonl`: the hand-built cases of
//! `Oracles/reconciler-cases.json` through the Tern Rust SDK's reconciler.
//!
//! `cargo run --bin reconciler-cases -- <the Tern SDK's rust folder> <cases>`, which
//! `mise run oracles` runs on the pinned SDK. `typescript/reconciler-cases.ts` runs the
//! same cases through the TypeScript SDK. Each line is
//! `{"case", "group", "input": {"first", "second"}, "first", "ops", "second"}`: the case's
//! name and group, and its two views as this program parsed them; each view as
//! `{"main", "dock", "layer"}` of wire nodes (or null) with the ids the SDK derived, or
//! `{"refused": message, "refusedBy": the name of the `Error` variant}` when
//! `Doc::from_json` returned an error; and the operations `Doc::ops` gives for turning the
//! first into the second at surface `s1`, null when either view was refused.

#[path = "common.rs"]
mod common;

use serde_json::{Value, json};
use tern_sdk::Error;
use tern_sdk::reconcile::Doc;

use common::{fail, lines_argument, regions, variant, write_lines};

/// The cases, written once for both oracles.
const CASES: &str = include_str!("../reconciler-cases.json");

/// The view as the SDK's wire form takes it, or why it refuses it.
fn build(input: &Value) -> Result<Doc, Error> {
    Doc::from_json(input)
}

fn written(built: &Result<Doc, Error>) -> Value {
    match built {
        Ok(doc) => regions(doc),
        Err(error) => json!({ "refused": error.to_string(), "refusedBy": variant(error) }),
    }
}

fn main() {
    let count = lines_argument();
    let cases: Vec<Value> = serde_json::from_str(CASES)
        .unwrap_or_else(|error| fail(&format!("reconciler-cases.json: {error}")));
    let lines: Vec<Value> = cases
        .iter()
        .map(|entry| {
            let (first, second) = (&entry["first"], &entry["second"]);
            let (built_first, built_second) = (build(first), build(second));
            let ops = match (&built_first, &built_second) {
                (Ok(first), Ok(second)) => serde_json::to_value(first.ops(second, "s1"))
                    .unwrap_or_else(|error| fail(&format!("cannot write the ops: {error}"))),
                _ => Value::Null,
            };
            json!({
                "case": entry["case"],
                "group": entry["group"],
                "input": { "first": first, "second": second },
                "first": written(&built_first),
                "ops": ops,
                "second": written(&built_second),
            })
        })
        .collect();
    write_lines(&lines, count);
}
