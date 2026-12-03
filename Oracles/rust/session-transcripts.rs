//! Writes `Tests/Vectors/session-transcripts-rust.jsonl`: what the Tern Rust SDK's
//! `Session` does with its terminal when the scripts of `Oracles/session-scripts.json`
//! are played against it.
//!
//! `cargo run --bin session-transcripts -- <the Tern SDK's rust folder> <lines>`, which
//! `mise run oracles` runs on the pinned SDK. Each line is one script: its name, the port a
//! Swift test follows there, and its steps (a call the program makes, bytes the terminal
//! sends, a wait running out, or a write the terminal will refuse) with, after each, what
//! the session did to the terminal (writes, refused writes, input modes, restore), the TSP
//! messages and other bytes its writes hold, what a waiting call returned, and what `next`
//! handed the program.
//!
//! The session runs over `Scripted`, a terminal of the oracle's own that holds the
//! script's input until a step sends it: a call that waits for an answer (`start`,
//! `blobs`) gets the input steps that follow it once it has written its query, and a
//! read that finds nothing while a `wait` step follows lets the session's own deadline
//! pass. Nothing answers on a timer. One timer of the session's can still decide an
//! outcome: it releases a sequence left unfinished for 30 ms. When a step leaves one
//! unfinished and 15 ms pass before the session reads the next, the oracle stops with
//! `RACED` and writes nothing, and the harness runs it again; so every file it writes is
//! the same.

#[path = "common.rs"]
mod common;

use std::cell::RefCell;
use std::collections::VecDeque;
use std::io;
use std::rc::Rc;
use std::time::{Duration, Instant};

use base64::Engine as _;
use base64::engine::general_purpose::STANDARD;
use serde_json::{Map, Value, json};
use tern_sdk::term::Terminal;
use tern_sdk::ui::{Col, Node, View};
use tern_sdk::wire::{RevealAt, ScrollBy, TextMode};
use tern_sdk::{Error, Font, Input, Mode, Op, Options, Session, Surface, SurfaceOptions};

use common::{bytes, fail, lines_argument, variant, write_lines};

/// The scripts, shared with the TypeScript oracle.
const SCRIPTS: &str = include_str!("../session-scripts.json");

/// How long the session waits for `hello` when the script lets that wait run out (a
/// `{"wait": "hello"}` step after the input steps that follow `start`).
const HELLO_TIMEOUT: Duration = Duration::from_millis(20);

/// How long the session waits for `hello` when the script answers it.
const ANSWERED_TIMEOUT: Duration = Duration::from_secs(10);

/// How long a `keys` wait gives the session to decide that an escape is a key on its own:
/// longer than its own wait for the rest of a sequence.
const KEY_WAIT: Duration = Duration::from_millis(100);

/// How long a sequence a step left unfinished may wait for the session to read on: half
/// the session's 30 ms flush timer.
const RACE: Duration = Duration::from_millis(15);

/// The exit status when a step outlived `RACE`; the harness runs the oracle again.
const RACED: i32 = 3;

/// What the session did to its terminal.
enum Effect {
    Write(Vec<u8>),
    Failed(Vec<u8>),
    Modes(bool, bool),
    Restore,
}

/// The terminal's side, shared between the oracle and the session.
#[derive(Default)]
struct Pipes {
    /// The script, for the message of a lost race.
    script: String,
    /// The step that what happens now belongs to.
    current: usize,
    /// Input the session can read, each chunk with its step.
    readable: VecDeque<(usize, Vec<u8>)>,
    /// Input that waits for the session's next query (`ESC _ tsp;q;`).
    held: VecDeque<(usize, Vec<u8>)>,
    /// The `wait` step a read with nothing to give passes into.
    wait: Option<usize>,
    /// Whether each step's input leaves a sequence unfinished.
    unfinished: Vec<bool>,
    /// The step whose unfinished input the session read last, and when.
    racing: Option<(usize, Instant)>,
    /// Prefixes of the writes the terminal refuses, the first in line first.
    fail: VecDeque<Vec<u8>>,
    /// Everything the session did, each with its step.
    effects: Vec<(usize, Effect)>,
}

impl Pipes {
    /// Stops the oracle when the session may have released the sequence a step left
    /// unfinished before reading the rest.
    fn guard(&self) {
        if let Some((step, since)) = self.racing
            && since.elapsed() >= RACE
        {
            eprintln!(
                "session-transcripts: {} step {step}: the session read nothing for {} ms after \
                 this step left a sequence unfinished, against its 30 ms flush timer",
                self.script,
                since.elapsed().as_millis()
            );
            std::process::exit(RACED);
        }
    }
}

/// A terminal that answers only with the script's input.
struct Scripted(Rc<RefCell<Pipes>>);

impl Terminal for Scripted {
    fn write(&mut self, data: &[u8]) -> io::Result<()> {
        let mut pipes = self.0.borrow_mut();
        let step = pipes.current;
        if pipes.fail.pop_front_if(|prefix| data.starts_with(prefix)).is_some() {
            pipes.effects.push((step, Effect::Failed(data.to_vec())));
            return Err(io::Error::other("scripted write failure"));
        }
        pipes.effects.push((step, Effect::Write(data.to_vec())));
        if data.windows(8).any(|window| window == b"\x1b_tsp;q;") {
            let held = std::mem::take(&mut pipes.held);
            pipes.readable.extend(held);
        }
        Ok(())
    }

    fn read(&mut self, buf: &mut [u8], timeout: Option<Duration>) -> io::Result<Option<usize>> {
        let mut pipes = self.0.borrow_mut();
        if let Some((step, chunk)) = pipes.readable.pop_front() {
            pipes.guard();
            pipes.racing = pipes.unfinished[step].then(|| (step, Instant::now()));
            pipes.current = step;
            if chunk.len() > buf.len() {
                fail("an input step is longer than the session reads at once");
            }
            buf[..chunk.len()].copy_from_slice(&chunk);
            return Ok(Some(chunk.len()));
        }
        if let Some(step) = pipes.wait {
            // The script lets the session's own deadline pass, flush timer included.
            pipes.current = step;
            pipes.racing = None;
        }
        pipes.guard();
        drop(pipes);
        std::thread::sleep(timeout.unwrap_or(Duration::ZERO).min(Duration::from_millis(1)));
        Ok(None)
    }

    fn restore(&mut self) -> io::Result<()> {
        let mut pipes = self.0.borrow_mut();
        let step = pipes.current;
        pipes.effects.push((step, Effect::Restore));
        Ok(())
    }

    fn modes(&mut self, paste: bool, kitty: bool) {
        let mut pipes = self.0.borrow_mut();
        let step = pipes.current;
        pipes.effects.push((step, Effect::Modes(paste, kitty)));
    }
}

/// A TSP message from the terminal: APC, or OSC 877 ended by BEL or ST.
fn frame(verb: &str, body: &Value, framing: Option<&str>) -> Vec<u8> {
    let body = body.to_string();
    match framing.unwrap_or("apc") {
        "apc" => format!("\x1b_tsp;{verb};{body}\x1b\\"),
        "osc-bel" => format!("\x1b]877;tsp;{verb};{body}\x07"),
        "osc-st" => format!("\x1b]877;tsp;{verb};{body}\x1b\\"),
        other => fail(&format!("unknown framing {other}")),
    }
    .into_bytes()
}

/// The bytes of an input step's parts: text as it is, `{"base64": …}` decoded, `hello`
/// (the scripts' `hello` with the part's fields replaced or added), `reply` and `event`
/// framed.
fn input_bytes(parts: &Value, hello: &Map<String, Value>) -> Vec<u8> {
    let mut out = Vec::new();
    for part in parts.as_array().unwrap_or_else(|| fail("an input is a list of parts")) {
        if let Some(text) = part.as_str() {
            out.extend_from_slice(text.as_bytes());
            continue;
        }
        if let Some(encoded) = part.get("base64").and_then(Value::as_str) {
            out.extend(STANDARD.decode(encoded).unwrap_or_else(|_| fail("a part is not base64")));
            continue;
        }
        let framing = part.get("frame").and_then(Value::as_str);
        if let Some(fields) = part.get("hello").and_then(Value::as_object) {
            let mut body = hello.clone();
            for (key, value) in fields {
                body.insert(key.clone(), value.clone());
            }
            out.extend(frame("r", &Value::Object(body), framing));
        } else if let Some(body) = part.get("reply") {
            out.extend(frame("r", body, framing));
        } else if let Some(body) = part.get("event") {
            out.extend(frame("e", body, framing));
        } else {
            fail(&format!("unknown input part {part}"));
        }
    }
    out
}

/// A node of a script's view: a wire node (`k`, `p`, `c`) whose `on` names the
/// handlers to attach and the message each sends.
fn node(value: &Value) -> Node<String> {
    let object = value.as_object().unwrap_or_else(|| fail("a node is an object"));
    let mut bare = Map::new();
    for key in ["k", "p"] {
        if let Some(field) = object.get(key) {
            bare.insert(key.to_owned(), field.clone());
        }
    }
    let base = Node::from_json(&Value::Object(bare))
        .unwrap_or_else(|error| fail(&format!("not a node: {error}")));
    let mut built = Col::from(base);
    for child in object.get("c").and_then(Value::as_array).into_iter().flatten() {
        built = built.child(node(child));
    }
    for (trigger, message) in object.get("on").and_then(Value::as_object).into_iter().flatten() {
        let message = message.as_str().unwrap_or_else(|| fail("a message is a string")).to_owned();
        built = match trigger.split_once(':') {
            Some(("menu", act)) => built.on_menu(act, message),
            Some(("hold", act)) => built.on_hold(act, message),
            Some(("action", act)) => built.on_action(act, message),
            Some(("item", act)) => built.on_action_with(act, move |action| {
                format!("{message}:{}", action.item.as_deref().unwrap_or_default())
            }),
            _ => match trigger.as_str() {
                "click" => built.on_click(message),
                "dblclick" => built.on_dblclick(message),
                "select" => built.on_select(move |item| format!("{message}:{item}")),
                "activate" => built.on_activate(move |item| format!("{message}:{item}")),
                "toggle" => built.on_toggle(move |collapsed| format!("{message}:{collapsed}")),
                "change" => built.on_change(move |change| format!("{message}:{}", change.value)),
                other => fail(&format!("unknown trigger {other}")),
            },
        };
    }
    built.into()
}

/// A region: one node, or a list of nodes.
fn region(value: &Value) -> Node<String> {
    match value {
        Value::Array(list) => Node::from(list.iter().map(node).collect::<Vec<_>>()),
        other => node(other),
    }
}

/// A script's view: `main`, `dock` and `layer`, each a region when present.
fn view(value: &Value) -> View<String> {
    let mut out = View::new();
    for (name, value) in value.as_object().unwrap_or_else(|| fail("a view is an object")) {
        let built = region(value);
        out = match name.as_str() {
            "main" => out.main(built),
            "dock" => out.dock(built),
            "layer" => out.layer(built),
            other => fail(&format!("unknown region {other}")),
        };
    }
    out
}

fn text(value: &Value) -> String {
    value.as_str().unwrap_or_else(|| fail(&format!("{value} is not a string"))).to_owned()
}

fn number(value: &Value) -> usize {
    value
        .as_u64()
        .and_then(|n| usize::try_from(n).ok())
        .unwrap_or_else(|| fail(&format!("{value} is not a count")))
}

/// A frame operation in its wire form, for `send`.
fn op(value: &Value) -> Op {
    let items = value.as_array().unwrap_or_else(|| fail("an operation is a list"));
    match (items[0].as_str(), items.len()) {
        (Some("text"), 4) => Op::Text {
            id: text(&items[1]),
            mode: match items[2].as_str() {
                Some("append") => TextMode::Append,
                Some("replace") => TextMode::Replace,
                _ => fail("a text mode is append or replace"),
            },
            text: text(&items[3]),
        },
        (Some("set"), 3) => Op::Set {
            id: text(&items[1]),
            props: items[2].as_object().cloned().unwrap_or_else(|| fail("props are an object")),
        },
        (Some("splice"), 5) => Op::Splice {
            id: text(&items[1]),
            at: number(&items[2]),
            del: number(&items[3]),
            text: text(&items[4]),
        },
        (Some("del"), 2) => Op::Del { id: text(&items[1]) },
        _ => fail(&format!("unknown operation {value}")),
    }
}

fn reveal_at(value: &Value) -> RevealAt {
    match value.as_str() {
        Some("start") => RevealAt::Start,
        Some("end") => RevealAt::End,
        Some("nearest") => RevealAt::Nearest,
        _ => fail(&format!("unknown reveal {value}")),
    }
}

fn scroll_by(value: &Value) -> ScrollBy {
    match value.as_str() {
        Some("line-up") => ScrollBy::LineUp,
        Some("line-down") => ScrollBy::LineDown,
        Some("page-up") => ScrollBy::PageUp,
        Some("page-down") => ScrollBy::PageDown,
        Some("start") => ScrollBy::Start,
        Some("end") => ScrollBy::End,
        _ => fail(&format!("unknown scroll {value}")),
    }
}

/// The surface options of an `open` step.
fn surface_options(value: &Value) -> SurfaceOptions {
    let mut options = SurfaceOptions::default();
    for (key, field) in value.as_object().unwrap_or_else(|| fail("surface options are an object")) {
        let flag = || field.as_bool().unwrap_or_else(|| fail(&format!("{key} is a boolean")));
        options = match key.as_str() {
            "id" => options.id(text(field)),
            "mode" => SurfaceOptions {
                mode: match field.as_str() {
                    Some("inline") => Mode::Inline,
                    Some("screen") => Mode::Screen,
                    Some("flow") => Mode::Flow,
                    _ => fail(&format!("unknown mode {field}")),
                },
                ..options
            },
            "title" => options.title(text(field)),
            "role" => options.role(text(field)),
            "listen" => options.listen(flag()),
            "adopt" => options.adopt(flag()),
            "keep" => options.keep(flag()),
            "closable" => options.closable(flag()),
            "chat" => options.chat(flag()),
            "font" => options.font(match field.as_str() {
                Some("mono") => Font::Mono,
                Some("sans") => Font::Sans,
                _ => fail(&format!("unknown font {field}")),
            }),
            other => fail(&format!("unknown surface option {other}")),
        };
    }
    options
}

/// The session's options for a `start` step, waiting `timeout` for `hello`.
fn session_options(step: &Value, timeout: Duration) -> Options {
    let mut options = Options::new().record(None).timeout(timeout);
    if let Some(app) = step.get("app") {
        options = options.app(text(app));
    }
    if let Some(version) = step.get("version") {
        options = options.version(text(version));
    }
    for feature in step.get("features").and_then(Value::as_array).into_iter().flatten() {
        options = options.feature(text(feature));
    }
    if let Some(on) = step.get("bracketedPaste").and_then(Value::as_bool) {
        options = options.bracketed_paste(on);
    }
    if let Some(on) = step.get("kittyKeyboard").and_then(Value::as_bool) {
        options = options.kitty_keyboard(on);
    }
    options
}

/// A call's error: the variant of the SDK's `Error`.
fn error(error: &Error) -> Value {
    json!({ "error": variant(error) })
}

/// A call's result: `null` when it returns nothing, or its error.
fn done(result: Result<(), Error>) -> Value {
    result.map_or_else(|e| error(&e), |()| Value::Null)
}

/// What `next` handed the program.
fn received(input: Input<String>) -> Value {
    match input {
        Input::Key(key) => json!({ "key": key }),
        Input::Event(event) => json!({ "event": event.raw() }),
        Input::Msg(message, event) => json!({ "msg": message, "event": event.raw() }),
        Input::Clipboard(data) => json!({ "clipboard": bytes(&data) }),
    }
}

/// Whether `rest` starts with a `key=value;` parameter of the wire.
fn parameter(rest: &[u8]) -> Option<(String, String, usize)> {
    let key = rest
        .iter()
        .take_while(|&&b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
        .count();
    if key == 0 || rest.get(key) != Some(&b'=') {
        return None;
    }
    let value = rest[key + 1..]
        .iter()
        .take_while(|&&b| (0x21..=0x7e).contains(&b) && b != b';')
        .count();
    if rest.get(key + 1 + value) != Some(&b';') {
        return None;
    }
    let field = |range: std::ops::Range<usize>| String::from_utf8_lossy(&rest[range]).into_owned();
    Some((field(0..key), field(key + 1..key + 1 + value), key + value + 2))
}

/// A message's body: base64 text for a blob, else its JSON.
fn body(verb: &str, data: &[u8]) -> Value {
    let text = std::str::from_utf8(data).unwrap_or_else(|_| fail("a body is UTF-8"));
    if verb == "b" {
        return Value::String(text.to_owned());
    }
    serde_json::from_str(text).unwrap_or_else(|error| fail(&format!("a {verb} body is not JSON: {error}")))
}

/// The TSP messages and other bytes in what the session wrote, in order; the pieces of a
/// chunked message (`c=`, `m=1`) are joined into one message with the first piece's
/// parameters but `c` and `m`. It stops on a sequence it cannot read one way: a later
/// piece whose chunk id differs or whose other parameters differ from the first's, or
/// bytes or another message inside a chunk sequence.
fn decode(written: &[u8]) -> Vec<Value> {
    let mut out = Vec::new();
    let mut other = Vec::new();
    // The chunk id, verb, parameters and body so far of the message being joined.
    let mut joining: Option<(String, String, Vec<(String, String)>, Vec<u8>)> = None;
    let mut at = 0;
    while at < written.len() {
        if !written[at..].starts_with(b"\x1b_tsp;") {
            if joining.is_some() {
                fail("bytes fall inside a chunk sequence");
            }
            other.push(written[at]);
            at += 1;
            continue;
        }
        if !other.is_empty() {
            out.push(json!({ "raw": bytes(&std::mem::take(&mut other)) }));
        }
        let start = at + 6;
        let end = written[start..]
            .windows(2)
            .position(|window| window == b"\x1b\\")
            .map_or_else(|| fail("an APC string is not ended"), |i| start + i);
        let content = &written[start..end];
        at = end + 2;
        let verb_end = content.iter().position(|&b| b == b';').unwrap_or_else(|| fail("no verb"));
        let verb = String::from_utf8_lossy(&content[..verb_end]).into_owned();
        let mut rest = &content[verb_end + 1..];
        let mut params = Vec::new();
        while let Some((key, value, length)) = parameter(rest) {
            params.push((key, value));
            rest = &rest[length..];
        }
        let chunk = params.iter().find(|(key, _)| key == "c").map(|(_, value)| value.clone());
        let more = params.iter().any(|(key, value)| key == "m" && value == "1");
        params.retain(|(key, _)| key != "c" && key != "m");
        let (verb, params, data) = match (joining.take(), chunk) {
            (None, None) => (verb, params, rest.to_vec()),
            (Some(_), None) => fail("another message falls inside a chunk sequence"),
            (first, Some(chunk)) => {
                let (id, first_verb, first_params, mut data) =
                    first.unwrap_or_else(|| (chunk.clone(), verb.clone(), params.clone(), Vec::new()));
                if chunk != id || verb != first_verb {
                    fail("a chunk sequence's pieces differ in chunk id or verb");
                }
                if !params.is_empty() && params != first_params {
                    fail("a later piece's parameters differ from the first piece's");
                }
                data.extend_from_slice(rest);
                if more {
                    joining = Some((id, first_verb, first_params, data));
                    continue;
                }
                (first_verb, first_params, data)
            }
        };
        let params: Vec<Value> = params.into_iter().map(|(key, value)| json!([key, value])).collect();
        let body = body(&verb, &data);
        out.push(json!({ "verb": verb, "params": params, "body": body }));
    }
    if joining.is_some() {
        fail("a chunked message is not ended");
    }
    if !other.is_empty() {
        out.push(json!({ "raw": bytes(&other) }));
    }
    out
}

/// One script played against one session.
struct Play {
    pipes: Rc<RefCell<Pipes>>,
    session: Option<Session<String>>,
    surfaces: Vec<Surface>,
    results: Vec<Value>,
    received: Vec<Vec<Value>>,
}

impl Play {
    fn session(&mut self) -> &mut Session<String> {
        self.session.as_mut().unwrap_or_else(|| fail("a call after the session ended"))
    }

    fn surface(&self, step: &Value) -> Surface {
        let index = number(&step["surface"]);
        *self.surfaces.get(index).unwrap_or_else(|| fail(&format!("no surface {index}")))
    }

    fn current(&self) -> usize {
        self.pipes.borrow().current
    }

    /// Hands the program everything `next` has without waiting, each at the step whose
    /// input was read last.
    fn drain(&mut self) {
        while let Some(session) = self.session.as_mut() {
            match session.next(Some(Duration::ZERO)) {
                Ok(Some(input)) => {
                    let at = self.current();
                    self.received[at].push(received(input));
                }
                Ok(None) => break,
                Err(e) => {
                    let at = self.current();
                    self.results[at] = error(&e);
                    break;
                }
            }
        }
    }

    /// Makes the call of `step`; its result belongs to the step current when it returns.
    fn call(&mut self, step: &Value) -> Value {
        let name = step["call"].as_str().unwrap_or_else(|| fail("a call is named"));
        match name {
            "start" => {
                // The script lets the `hello` wait run out when a `hello` wait follows the
                // input steps after `start`; else its input answers the wait.
                let timeout = if self.pipes.borrow().wait.is_some() { HELLO_TIMEOUT } else { ANSWERED_TIMEOUT };
                let terminal = Scripted(Rc::clone(&self.pipes));
                match Session::with_terminal(terminal, session_options(step, timeout)) {
                    Ok(session) => {
                        let spoken = session.is_some();
                        self.session = session;
                        Value::Bool(spoken)
                    }
                    Err(e) => error(&e),
                }
            }
            "caps" => {
                let caps = self.session().caps();
                json!({
                    "term": caps.term, "version": caps.version, "kinds": caps.kinds,
                    "features": caps.features, "apc": caps.apc, "credits": caps.credits,
                    "cols": caps.cols, "cell": caps.cell, "dark": caps.dark,
                    "reduceMotion": caps.reduce_motion, "hour12": caps.hour12,
                })
            }
            "open" => {
                let options = surface_options(&step["surface"]);
                match self.session().open(options) {
                    Ok(surface) => {
                        self.surfaces.push(surface);
                        Value::String(self.session().surface_id(surface).to_owned())
                    }
                    Err(e) => error(&e),
                }
            }
            "render" => {
                let (sf, built) = (self.surface(step), view(&step["view"]));
                done(self.session().render(sf, built))
            }
            "send" => {
                let sf = self.surface(step);
                let ops = step["ops"].as_array().unwrap_or_else(|| fail("ops are a list"));
                done(self.session().send(sf, ops.iter().map(op).collect()))
            }
            "focus" => {
                let sf = self.surface(step);
                done(self.session().focus(sf, step["id"].as_str()))
            }
            "reveal" => {
                let sf = self.surface(step);
                done(self.session().reveal(sf, &text(&step["id"]), reveal_at(&step["at"])))
            }
            "scroll" => {
                let sf = self.surface(step);
                done(self.session().scroll(sf, &text(&step["id"]), scroll_by(&step["by"])))
            }
            "settle" => {
                let sf = self.surface(step);
                done(self.session().settle(sf, &text(&step["id"])))
            }
            "suspend" => {
                let sf = self.surface(step);
                done(self.session().suspend(sf))
            }
            "resume" => {
                let sf = self.surface(step);
                done(self.session().resume(sf))
            }
            "stylesheet" => {
                let sf = self.surface(step);
                done(self.session().stylesheet(sf, &text(&step["name"]), step["css"].as_str()))
            }
            "closeSurface" => {
                let sf = self.surface(step);
                let keep = step["keep"].as_bool().unwrap_or_else(|| fail("keep is a boolean"));
                done(self.session().close_surface(sf, keep))
            }
            "blob" => {
                let data = text(&step["data"]).into_bytes();
                match self.session().blob(data, step["mime"].as_str()) {
                    Ok(id) => Value::String(id),
                    Err(e) => error(&e),
                }
            }
            "blobs" => {
                let ids = step["ids"].as_array().unwrap_or_else(|| fail("ids are a list"));
                match self.session().blobs(ids.iter().map(text).collect()) {
                    Ok(have) => json!(have),
                    Err(e) => error(&e),
                }
            }
            "raw" => {
                let data = text(&step["bytes"]).into_bytes();
                done(self.session().write_raw(&data))
            }
            "close" => {
                let session = self.session.take().unwrap_or_else(|| fail("close without a session"));
                done(session.close())
            }
            other => fail(&format!("unknown call {other}")),
        }
    }
}

/// Whether each input step leaves an escape sequence, a string, a paste or a UTF-8
/// character unfinished, reading the steps' input in order; a `wait` step ends whatever
/// is unfinished, as the session's flush timer does.
fn unfinished(steps: &[Value], inputs: &[Option<Vec<u8>>]) -> Vec<bool> {
    enum State {
        Ground,
        Escape,
        Csi(Vec<u8>),
        Ss3,
        Text,
        TextEscape,
        Paste(usize),
        Utf8(u8),
    }
    const PASTE_END: &[u8] = b"\x1b[201~";
    let mut state = State::Ground;
    let mut out = Vec::with_capacity(steps.len());
    for (step, input) in steps.iter().zip(inputs) {
        if step.get("wait").is_some() {
            state = State::Ground;
        }
        for &byte in input.iter().flatten() {
            state = match state {
                State::Ground | State::Utf8(0) => match byte {
                    0x1b => State::Escape,
                    0xc2..=0xdf => State::Utf8(1),
                    0xe0..=0xef => State::Utf8(2),
                    0xf0..=0xf4 => State::Utf8(3),
                    _ => State::Ground,
                },
                State::Utf8(left) if byte & 0xc0 == 0x80 => State::Utf8(left - 1),
                State::Utf8(_) => State::Ground,
                State::Escape => match byte {
                    b'[' => State::Csi(Vec::new()),
                    b'O' => State::Ss3,
                    b'_' | b']' | b'P' | b'X' | b'^' => State::Text,
                    _ => State::Ground,
                },
                State::Csi(mut seen) => match byte {
                    0x40..=0x7e if seen == b"200" && byte == b'~' => State::Paste(0),
                    0x40..=0x7e => State::Ground,
                    _ => {
                        seen.push(byte);
                        State::Csi(seen)
                    }
                },
                State::Ss3 => State::Ground,
                State::Text => match byte {
                    0x07 => State::Ground,
                    0x1b => State::TextEscape,
                    _ => State::Text,
                },
                State::TextEscape => match byte {
                    b'\\' => State::Ground,
                    0x1b => State::TextEscape,
                    _ => State::Text,
                },
                State::Paste(matched) if byte == PASTE_END[matched] => {
                    if matched + 1 == PASTE_END.len() { State::Ground } else { State::Paste(matched + 1) }
                }
                State::Paste(_) => State::Paste(usize::from(byte == 0x1b)),
            };
        }
        out.push(input.is_some() && !matches!(state, State::Ground | State::Utf8(0)));
    }
    out
}

/// Plays one script and returns its line.
fn play(script: &Value, hello: &Map<String, Value>) -> Value {
    let name = text(&script["script"]);
    let follow = script["follow"].clone();
    let steps = script["steps"].as_array().unwrap_or_else(|| fail("steps are a list"));
    let inputs: Vec<Option<Vec<u8>>> = steps
        .iter()
        .map(|step| step.get("input").map(|parts| input_bytes(parts, hello)))
        .collect();
    if let Some(close) = steps.iter().position(|step| step["call"] == "close")
        && close + 1 != steps.len()
    {
        fail(&format!("{name}: `close` is a script's last step"));
    }
    let pipes = Pipes { script: name.clone(), unfinished: unfinished(steps, &inputs), ..Pipes::default() };
    let mut play = Play {
        pipes: Rc::new(RefCell::new(pipes)),
        session: None,
        surfaces: Vec::new(),
        results: vec![Value::Null; steps.len()],
        received: vec![Vec::new(); steps.len()],
    };
    let mut at = 0;
    while at < steps.len() {
        let step = &steps[at];
        play.pipes.borrow_mut().current = at;
        if let Some(data) = &inputs[at] {
            play.pipes.borrow_mut().readable.push_back((at, data.clone()));
            at += 1;
        } else if let Some(prefix) = step.get("fail") {
            play.pipes.borrow_mut().fail.push_back(text(prefix).into_bytes());
            at += 1;
        } else if let Some(wait) = step.get("wait") {
            if wait != "keys" {
                fail(&format!("{name}: a {wait} wait must follow the call that waits"));
            }
            play.pipes.borrow_mut().wait = Some(at);
            match play.session().next(Some(KEY_WAIT)) {
                Ok(Some(input)) => {
                    let current = play.current();
                    play.received[current].push(received(input));
                }
                Ok(None) => {}
                Err(e) => play.results[at] = error(&e),
            }
            play.pipes.borrow_mut().wait = None;
            at += 1;
        } else {
            // A call that waits for the terminal may read the input steps after it, one
            // per read, once it has written its query; a read that finds none of them
            // left passes into the `wait` after them. The script goes on at the first
            // input step the call did not read, else after the wait it used.
            let mut last = at;
            if matches!(step["call"].as_str(), Some("start" | "blobs")) {
                let mut pipes = play.pipes.borrow_mut();
                while let Some(Some(data)) = inputs.get(last + 1) {
                    last += 1;
                    pipes.held.push_back((last, data.clone()));
                }
                if steps.get(last + 1).is_some_and(|s| s.get("wait").is_some_and(|w| w == "hello")) {
                    pipes.wait = Some(last + 1);
                }
            }
            let result = play.call(step);
            let current = play.current();
            play.results[current] = result;
            let mut pipes = play.pipes.borrow_mut();
            let held = std::mem::take(&mut pipes.held);
            pipes.readable.extend(held);
            let unread = pipes.readable.iter().map(|(step, _)| *step).find(|&step| step > at);
            pipes.readable.retain(|(step, _)| *step <= at);
            at = match (unread, pipes.wait.take()) {
                (Some(step), _) => step,
                (None, Some(wait)) if current == wait => wait + 1,
                (None, _) => last + 1,
            };
            drop(pipes);
        }
        play.drain();
        play.pipes.borrow().guard();
    }
    if play.session.is_some() {
        fail(&format!("{name}: a script ends by closing its session"));
    }
    let pipes = play.pipes.borrow();
    if !pipes.fail.is_empty() {
        fail(&format!("{name}: a write the script fails was never made"));
    }
    let lines: Vec<Value> = steps
        .iter()
        .enumerate()
        .map(|(index, step)| {
            let mut shown = step.as_object().cloned().unwrap_or_default();
            if let Some(data) = &inputs[index] {
                shown.insert("input".into(), bytes(data));
            }
            let mut written = Vec::new();
            let terminal: Vec<Value> = pipes
                .effects
                .iter()
                .filter(|(step, _)| *step == index)
                .map(|(_, effect)| match effect {
                    Effect::Write(data) => {
                        written.extend_from_slice(data);
                        json!({ "write": bytes(data) })
                    }
                    Effect::Failed(data) => json!({ "failed": bytes(data) }),
                    Effect::Modes(paste, kitty) => json!({ "modes": [paste, kitty] }),
                    Effect::Restore => json!({ "restore": true }),
                })
                .collect();
            json!({
                "step": shown,
                "result": play.results[index],
                "terminal": terminal,
                "sent": decode(&written),
                "received": play.received[index],
            })
        })
        .collect();
    json!({ "script": name, "follow": follow, "steps": lines })
}

fn main() {
    let expected = lines_argument();
    let scripts: Value = serde_json::from_str(SCRIPTS)
        .unwrap_or_else(|error| fail(&format!("session-scripts.json: {error}")));
    let hello = scripts["hello"].as_object().unwrap_or_else(|| fail("no hello")).clone();
    let lines: Vec<Value> = scripts["scripts"]
        .as_array()
        .unwrap_or_else(|| fail("no scripts"))
        .iter()
        .map(|script| play(script, &hello))
        .collect();
    write_lines(&lines, expected);
}
