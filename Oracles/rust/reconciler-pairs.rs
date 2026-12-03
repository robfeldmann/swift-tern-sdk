//! Writes `Tests/Vectors/reconciler-rust-pairs.jsonl`: the Tern Rust SDK's reconciler over
//! the pairs the TypeScript SDK's oracle wrote in the same run.
//!
//! `cargo run --bin reconciler-pairs -- <the Tern SDK's rust folder> <lines> <the pairs>`,
//! which `mise run oracles` runs on the pinned SDK, with `reconciler-pairs.jsonl` as that
//! run wrote it. Each line holds a pair's `first` and `second`, the node ids the TypeScript
//! SDK derived removed, built with `Doc::from_json`, and, in the form of the pairs, the
//! views with the ids Rust derived and the operations `Doc::ops` gives at surface `s1`, so
//! a test sees whether the two SDKs agree on each pair.

#[path = "common.rs"]
mod common;

use serde_json::{Value, json};
use tern_sdk::reconcile::Doc;

use common::{fail, lines_and_vector_arguments, regions, write_lines};

/// The nodes of a view with their `id` removed, at every level.
fn without_ids(node: &mut Value) {
    let Some(node) = node.as_object_mut() else {
        return;
    };
    node.remove("id");
    if let Some(Value::Array(children)) = node.get_mut("c") {
        children.iter_mut().for_each(without_ids);
    }
}

/// The view of a pair's `first` or `second`, which holds the SDK's ids.
fn view(pair: &Value, name: &str) -> Doc {
    let mut regions = pair[name].clone();
    if let Some(regions) = regions.as_object_mut() {
        regions.values_mut().for_each(without_ids);
    }
    Doc::from_json(&regions).unwrap_or_else(|error| fail(&format!("a pair's {name}: {error}")))
}

fn main() {
    let (count, vector) = lines_and_vector_arguments();
    let text = std::fs::read_to_string(&vector)
        .unwrap_or_else(|error| fail(&format!("cannot read {vector}: {error}")));
    let lines: Vec<Value> = text
        .lines()
        .map(|line| {
            let pair: Value = serde_json::from_str(line)
                .unwrap_or_else(|error| fail(&format!("{vector}: {error}")));
            let (first, second) = (view(&pair, "first"), view(&pair, "second"));
            let ops = serde_json::to_value(first.ops(&second, "s1"))
                .unwrap_or_else(|error| fail(&format!("cannot write the ops: {error}")));
            json!({ "first": regions(&first), "ops": ops, "second": regions(&second) })
        })
        .collect();
    write_lines(&lines, count);
}
