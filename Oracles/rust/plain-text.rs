//! Writes `Tests/Vectors/plain-text-rust.jsonl`: what the Tern Rust SDK's `plain` returns for
//! the documents the elements recordings replay into and for the hand-built views of
//! `Oracles/plain-cases.json`.
//!
//! `cargo run --bin plain-text -- <the Tern SDK's rust folder> <lines> <the documents>`,
//! which `mise run oracles` runs on the pinned SDK, with `elements-documents.jsonl` as this
//! run's `typescript/elements-documents.ts` wrote it. Each line is the one of
//! `typescript/plain-text.ts`: {"name", "group", "follow", "cols", "text"}, the same
//! inputs at the same widths, so a test sees where the two SDKs' text differs.
//!
//! `View::from_json` makes nodes that no builder made, and the SDK keeps which props a
//! builder filled with a node (`head`, `end`, `foot`, `avatar`) outside the wire form, so a
//! view read from JSON draws such a prop as the id it holds and its node as body. A program
//! that sends a view never has that: its builders made the slots. So each node is built the
//! way a program builds it (the builder of its kind fills each slot, `ui::Col` over the node
//! sets the other props and the children), and a prop is a slot when it holds the id of the
//! child keyed by its name, which is how the wire form says it.
//!
//! The Rust SDK keeps the order in which an object's keys were built and writes a `json`
//! node in it; a Swift object has no order, so the program sorts each `json` value's keys
//! (`sort_all_objects`) before `plain`, and `plain` in Swift writes them sorted.

#[path = "common.rs"]
mod common;

use serde_json::{Map, Value, json};
use tern_sdk::ui::{Card, Col, Overlay, Rule, Section, Slot};
use tern_sdk::ui::{Message, Node, View};

use common::{fail, lines_and_vector_arguments, write_lines};

const CASES: &str = include_str!("../plain-cases.json");

const WIDTHS: [u64; 3] = [40, 80, 120];
const REGIONS: [&str; 3] = ["main", "dock", "layer"];
/// The props a builder can fill with a node.
const SLOTS: [&str; 4] = ["head", "end", "foot", "avatar"];

/// The key a node's id is derived from: its `key` prop, else its index.
fn key(node: &Value, index: usize) -> String {
    match node.get("p").and_then(|p| p.get("key")) {
        Some(Value::String(key)) => key.clone(),
        Some(Value::Number(key)) => key.to_string(),
        _ => index.to_string(),
    }
}

/// The node of a wire node `value` whose id is `id`.
fn node(value: &Value, id: &str) -> Node {
    let Some(object) = value.as_object() else {
        fail(&format!("{id}: a node is not an object"));
    };
    if let Some(given) = object.get("id") {
        if given.as_str() != Some(id) {
            fail(&format!("{id}: the document gives the id {given}"));
        }
    }
    let Some(kind) = object.get("k").and_then(Value::as_str) else {
        fail(&format!("{id}: a node has no kind"));
    };
    let empty = Map::new();
    let props = object
        .get("p")
        .and_then(Value::as_object)
        .unwrap_or(&empty);
    let children: &[Value] = object
        .get("c")
        .and_then(Value::as_array)
        .map_or(&[], Vec::as_slice);

    let mut slotted: Vec<(&str, Node)> = Vec::new();
    let mut body: Vec<Node> = Vec::new();
    for (index, child) in children.iter().enumerate() {
        let child_id = format!("{id}.{}", key(child, index));
        let built = node(child, &child_id);
        let child_key = child
            .get("p")
            .and_then(|p| p.get("key"))
            .and_then(Value::as_str);
        let slot = SLOTS.iter().copied().find(|name| {
            child_key == Some(name) && props.get(*name).and_then(Value::as_str) == Some(&child_id)
        });
        match slot {
            Some(name) => slotted.push((name, built)),
            None => body.push(built),
        }
    }

    let filled: Vec<&str> = slotted.iter().map(|(name, _)| *name).collect();
    let mut made: Node = Node::new(kind);
    for (name, child) in slotted {
        let slot: Slot = child.into();
        made = match (kind, name) {
            ("card", "head") => Node::from(Card::from(made).head(slot)),
            ("card", "end") => Node::from(Card::from(made).end(slot)),
            ("section", "head") => Node::from(Section::from(made).head(slot)),
            ("overlay", "end") => Node::from(Overlay::from(made).end(slot)),
            ("overlay", "foot") => Node::from(Overlay::from(made).foot(slot)),
            ("rule", "end") => Node::from(Rule::from(made).end(slot)),
            ("message", "avatar") => Node::from(Message::from(made).avatar(slot)),
            _ => fail(&format!("{id}: no builder fills {name} of a {kind}")),
        };
    }
    let mut builder = Col::from(made);
    for (name, value) in props {
        if filled.contains(&name.as_str()) {
            continue;
        }
        if kind == "json" && name == "value" {
            // The Rust SDK writes an object's keys in the order it was built, which a
            // Swift object does not keep: `plain` there writes them sorted, so the
            // vector is of the same view with its keys sorted.
            let mut sorted = value.clone();
            sorted.sort_all_objects();
            builder = builder.prop(name, &sorted);
        } else {
            builder = builder.prop(name, value);
        }
    }
    for child in body {
        builder = builder.child(child);
    }
    Node::from(builder)
}

/// The view of a document or a case: the regions that are not null, each built as `node`.
fn view(regions: &Value, what: &str) -> View {
    let Some(regions) = regions.as_object() else {
        fail(&format!("{what}: a view is not an object"));
    };
    let mut view = View::new();
    for name in REGIONS {
        let Some(region) = regions.get(name).filter(|region| !region.is_null()) else {
            continue;
        };
        let root = node(region, name);
        view = match name {
            "main" => view.main(root),
            "dock" => view.dock(root),
            _ => view.layer(root),
        };
    }
    view
}

fn main() {
    let (count, vector) = lines_and_vector_arguments();
    let documents = std::fs::read_to_string(&vector)
        .unwrap_or_else(|error| fail(&format!("cannot read {vector}: {error}")));
    let cases: Vec<Value> = serde_json::from_str(CASES)
        .unwrap_or_else(|error| fail(&format!("plain-cases.json: {error}")));

    // (name, group, follow, widths, view)
    let mut inputs: Vec<(String, String, String, Vec<u64>, Value)> = Vec::new();
    for line in documents.lines() {
        let page: Value = serde_json::from_str(line)
            .unwrap_or_else(|error| fail(&format!("{vector}: {error}")));
        let name = page["page"]
            .as_str()
            .unwrap_or_else(|| fail("a document without a page"));
        inputs.push((
            format!("page-{name}"),
            "pages".to_owned(),
            "rust".to_owned(),
            WIDTHS.to_vec(),
            page["document"].clone(),
        ));
    }
    for case in &cases {
        let text = |field: &str| {
            case[field]
                .as_str()
                .unwrap_or_else(|| fail(&format!("a case without {field}")))
                .to_owned()
        };
        let widths = match case.get("cols") {
            Some(Value::Array(cols)) => cols
                .iter()
                .map(|c| c.as_u64().unwrap_or_else(|| fail("a case's cols are not numbers")))
                .collect(),
            _ => WIDTHS.to_vec(),
        };
        inputs.push((text("case"), text("group"), text("follow"), widths, case["view"].clone()));
    }

    let mut lines = Vec::new();
    for (name, group, follow, widths, regions) in &inputs {
        for cols in widths {
            let cols = usize::try_from(*cols).unwrap_or_else(|_| fail("a width is too large"));
            lines.push(json!({
                "name": name,
                "group": group,
                "follow": follow,
                "cols": cols,
                "text": tern_sdk::plain(view(regions, name), cols),
            }));
        }
    }
    write_lines(&lines, count);
}
