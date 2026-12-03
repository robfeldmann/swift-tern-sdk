// Writes what the TypeScript SDK's `Session` does with its terminal when the scripts of
// `Oracles/session-scripts.json` are played against it, one script per line, in the form
// of the Rust oracle's `Tests/Vectors/session-transcripts-rust.jsonl`:
//
//   bun Oracles/typescript/session-transcripts.ts <the Tern SDK's typescript folder> <lines> \
//     > Tests/Vectors/session-transcripts-typescript.jsonl
//
// `mise run oracles` runs it against the commit `scripts/config/tern-sdk.json` pins, with
// the Bun `mise.toml` pins, and compares the output with the committed file.
//
// The session runs over a terminal of the oracle's own (an input that emits only the
// script's bytes, an output that keeps every write and refuses the ones a `fail` step
// names by throwing). After each step the oracle lets the session run until it has nothing
// left to do (one macrotask turn, which drains every promise the step started), so what it
// writes and hands the program belongs to that step. Three things wait on the SDK's own
// timers, each far longer than the timer: a `hello` wait (`timeout` 20 ms when the script
// lets it run out), a `keys` wait (100 ms against the session's 30 ms flush), and `close`
// (its 50 ms drain). Nothing answers on a timer. The 30 ms flush timer can still decide an
// outcome when a step leaves a sequence unfinished: when 15 ms pass before the oracle sends
// the next step, it stops with `RACED` and writes nothing, and the harness runs it again;
// so every file it writes is the same.

import { readFileSync } from 'node:fs';
import { EventEmitter } from 'node:events';

const sdk = process.argv[2];
const expected = Number(process.argv[3]);
if (!sdk || !Number.isInteger(expected) || expected < 1) {
  console.error('usage: bun Oracles/typescript/session-transcripts.ts <tern-sdk>/typescript <lines>');
  process.exit(2);
}
type Json = null | boolean | number | string | Json[] | { [key: string]: Json };
type JsonObject = { [key: string]: Json };

/** The parts of the SDK's `Surface` the scripts call. */
interface Surface {
  readonly id: string;
  render(view: unknown): void;
  send(ops: unknown): void;
  focus(id: unknown): void;
  reveal(id: string, at: string): void;
  scroll(id: string, to: string): void;
  settle(id: string): void;
  suspend(): void;
  resume(): void;
  stylesheet(name: string, css: unknown): void;
  close(options: { keep?: unknown }): Promise<void>;
}

/** The parts of the SDK's `Session` the scripts call. */
interface Session {
  readonly caps: Record<string, Json | undefined>;
  open(options: unknown): Surface;
  blob(bytes: Uint8Array, mime?: unknown): string;
  blobs(ids: unknown): Promise<Json>;
  next(): Promise<{ type: 'key'; key: Json } | { type: 'event'; event: Event } | null>;
  close(): Promise<void>;
}

/** An event as the SDK hands it over: decoded fields beside the wire's object. */
interface Event {
  readonly raw: JsonObject;
}

/** What the oracle imports from the SDK. */
interface Sdk {
  connect(options: Record<string, unknown>): Promise<Session | null>;
  node(kind: string, props: Record<string, unknown>, children: unknown[]): unknown;
}

// The SDK's folder is the argument, so its modules are imported at run time, untyped:
// the cast names the calls the oracle makes.
const { connect, node } = (await import(`${sdk}/src/index.ts`)) as Sdk;

/** Stops the oracle with a message; the harness reports the exit. */
function fail(message: string): never {
  console.error(message);
  process.exit(2);
}

/** How long a script that lets the `hello` wait run out gives the session. */
const HELLO_TIMEOUT = 20;
/** How long the session waits for `hello` when the script answers it. */
const ANSWERED_TIMEOUT = 10_000;
/** How long a `keys` wait gives the session to decide that an escape is a key on its own. */
const KEY_WAIT = 100;
/** How long a sequence a step left unfinished may wait for the next step: half the session's 30 ms flush timer. */
const RACE = 15;
/** The exit status when a step outlived `RACE`; the harness runs the oracle again. */
const RACED = 3;

const encoder = new TextEncoder();
const strict = new TextDecoder('utf-8', { fatal: true });

// Bytes as every vector writes them (`docs/guides/oracles.md`): whole, or as repeated parts
// when they hold a long run.
const LONG = 1024;
const PERIOD = 64;

function whole(data: Uint8Array): Json {
  try {
    return strict.decode(data);
  } catch {
    return { base64: Buffer.from(data).toString('base64') };
  }
}

function run(data: Uint8Array): [number, number] | undefined {
  for (let period = 1; period <= Math.min(PERIOD, Math.floor(data.length / 2)); period++) {
    let count = 0;
    while ((count + 1) * period <= data.length) {
      let same = true;
      for (let i = 0; i < period && same; i++) same = data[count * period + i] === data[i];
      if (!same) break;
      count++;
    }
    if (period * count >= LONG) return [period, count];
  }
  return undefined;
}

function bytes(data: Uint8Array): Json {
  const parts: Json[] = [];
  let literal = 0;
  let at = 0;
  while (data.length >= LONG && at < data.length) {
    const found = run(data.subarray(at));
    if (!found) {
      at++;
      continue;
    }
    const [period, count] = found;
    if (literal < at) parts.push([whole(data.subarray(literal, at)), 1]);
    parts.push([whole(data.subarray(at, at + period)), count]);
    at += period * count;
    literal = at;
  }
  if (parts.length === 0) return whole(data);
  if (literal < data.length) parts.push([whole(data.subarray(literal)), 1]);
  return parts;
}

/** A TSP message from the terminal: APC, or OSC 877 ended by BEL or ST. */
function frame(verb: string, body: Json, framing: string | undefined): string {
  const text = JSON.stringify(body);
  switch (framing ?? 'apc') {
    case 'apc':
      return `\x1b_tsp;${verb};${text}\x1b\\`;
    case 'osc-bel':
      return `\x1b]877;tsp;${verb};${text}\x07`;
    case 'osc-st':
      return `\x1b]877;tsp;${verb};${text}\x1b\\`;
    default:
      return fail(`unknown framing ${framing}`);
  }
}

/** The bytes of an input step's parts, as the Rust oracle makes them. */
function inputBytes(parts: Json, hello: JsonObject): Uint8Array {
  if (!Array.isArray(parts)) fail('an input is a list of parts');
  const out: number[] = [];
  for (const part of parts) {
    if (typeof part === 'string') {
      out.push(...encoder.encode(part));
      continue;
    }
    const fields = part as JsonObject;
    if (typeof fields['base64'] === 'string') {
      out.push(...Buffer.from(fields['base64'], 'base64'));
      continue;
    }
    const framing = typeof fields['frame'] === 'string' ? fields['frame'] : undefined;
    if (fields['hello'] !== undefined) {
      out.push(...encoder.encode(frame('r', { ...hello, ...(fields['hello'] as JsonObject) }, framing)));
    } else if (fields['reply'] !== undefined) {
      out.push(...encoder.encode(frame('r', fields['reply'], framing)));
    } else if (fields['event'] !== undefined) {
      out.push(...encoder.encode(frame('e', fields['event'], framing)));
    } else {
      fail(`unknown input part ${JSON.stringify(part)}`);
    }
  }
  return Uint8Array.from(out);
}

/**
 * Whether each input step leaves an escape sequence, a string, a paste or a UTF-8
 * character unfinished, reading the steps' input in order; a `wait` step ends whatever is
 * unfinished, as the session's flush timer does.
 */
function unfinished(steps: readonly JsonObject[], inputs: readonly (Uint8Array | undefined)[]): boolean[] {
  const PASTE_END = [...encoder.encode('\x1b[201~')];
  type State = 'ground' | 'escape' | 'csi' | 'ss3' | 'text' | 'textEscape' | 'paste' | 'utf8';
  let state: State = 'ground';
  let csi: number[] = [];
  let matched = 0;
  let left = 0;
  return steps.map((step, index) => {
    if (step['wait'] !== undefined) state = 'ground';
    const data = inputs[index];
    for (const byte of data ?? []) {
      if (state === 'utf8' && left === 0) state = 'ground';
      switch (state) {
        case 'ground':
          if (byte === 0x1b) state = 'escape';
          else if (byte >= 0xc2 && byte <= 0xdf) [state, left] = ['utf8', 1];
          else if (byte >= 0xe0 && byte <= 0xef) [state, left] = ['utf8', 2];
          else if (byte >= 0xf0 && byte <= 0xf4) [state, left] = ['utf8', 3];
          break;
        case 'utf8':
          if ((byte & 0xc0) === 0x80) left--;
          else state = 'ground';
          break;
        case 'escape':
          if (byte === 0x5b) [state, csi] = ['csi', []];
          else if (byte === 0x4f) state = 'ss3';
          else if ([0x5f, 0x5d, 0x50, 0x58, 0x5e].includes(byte)) state = 'text';
          else state = 'ground';
          break;
        case 'csi':
          if (byte >= 0x40 && byte <= 0x7e) {
            const paste = byte === 0x7e && String.fromCharCode(...csi) === '200';
            [state, matched] = [paste ? 'paste' : 'ground', 0];
          } else csi.push(byte);
          break;
        case 'ss3':
          state = 'ground';
          break;
        case 'text':
          if (byte === 0x07) state = 'ground';
          else if (byte === 0x1b) state = 'textEscape';
          break;
        case 'textEscape':
          if (byte === 0x5c) state = 'ground';
          else if (byte !== 0x1b) state = 'text';
          break;
        case 'paste':
          if (byte === PASTE_END[matched]) {
            matched++;
            if (matched === PASTE_END.length) state = 'ground';
          } else matched = byte === 0x1b ? 1 : 0;
          break;
      }
    }
    return data !== undefined && state !== 'ground' && !(state === 'utf8' && left === 0);
  });
}

/** Whether `rest` starts with a `key=value;` parameter of the wire. */
function parameter(rest: Uint8Array): [string, string, number] | undefined {
  const word = (b: number): boolean =>
    (b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5a) || (b >= 0x61 && b <= 0x7a) || b === 0x5f || b === 0x2d;
  let key = 0;
  while (key < rest.length && word(rest[key]!)) key++;
  if (key === 0 || rest[key] !== 0x3d) return undefined;
  let value = 0;
  while (key + 1 + value < rest.length) {
    const b = rest[key + 1 + value]!;
    if (b < 0x21 || b > 0x7e || b === 0x3b) break;
    value++;
  }
  if (rest[key + 1 + value] !== 0x3b) return undefined;
  const text = (from: number, to: number): string => Buffer.from(rest.subarray(from, to)).toString('latin1');
  return [text(0, key), text(key + 1, key + 1 + value), key + value + 2];
}

/** A message's body: base64 text for a blob, else its JSON. */
function body(verb: string, data: Uint8Array): Json {
  let text: string;
  try {
    text = strict.decode(data);
  } catch {
    return fail('a body is UTF-8');
  }
  if (verb === 'b') return text;
  try {
    return JSON.parse(text) as Json;
  } catch (error) {
    return fail(`a ${verb} body is not JSON: ${String(error)}`);
  }
}

function startsWith(data: Uint8Array, at: number, prefix: readonly number[]): boolean {
  return prefix.every((b, i) => data[at + i] === b);
}

const APC_TSP = [...encoder.encode('\x1b_tsp;')];
const ST = [0x1b, 0x5c];

/**
 * The TSP messages and other bytes in what the session wrote, in order; the pieces of a
 * chunked message (`c=`, `m=1`) are joined into one message with the first piece's
 * parameters but `c` and `m`. It stops on a sequence it cannot read one way: a later piece
 * whose chunk id differs or whose other parameters differ from the first's, or bytes or
 * another message inside a chunk sequence.
 */
function decode(written: Uint8Array): Json[] {
  const out: Json[] = [];
  let other: number[] = [];
  let joining: { id: string; verb: string; params: [string, string][]; data: number[] } | undefined;
  let at = 0;
  while (at < written.length) {
    if (!startsWith(written, at, APC_TSP)) {
      if (joining) fail('bytes fall inside a chunk sequence');
      other.push(written[at]!);
      at++;
      continue;
    }
    if (other.length > 0) {
      out.push({ raw: bytes(Uint8Array.from(other)) });
      other = [];
    }
    const start = at + APC_TSP.length;
    let end = start;
    while (end < written.length && !startsWith(written, end, ST)) end++;
    if (end >= written.length) fail('an APC string is not ended');
    const content = written.subarray(start, end);
    at = end + 2;
    const verbEnd = content.indexOf(0x3b);
    if (verbEnd < 0) fail('no verb');
    let verb = Buffer.from(content.subarray(0, verbEnd)).toString('latin1');
    let rest = content.subarray(verbEnd + 1);
    let params: [string, string][] = [];
    for (let found = parameter(rest); found; found = parameter(rest)) {
      params.push([found[0], found[1]]);
      rest = rest.subarray(found[2]);
    }
    const chunk = params.find(([key]) => key === 'c')?.[1];
    const more = params.some(([key, value]) => key === 'm' && value === '1');
    params = params.filter(([key]) => key !== 'c' && key !== 'm');
    let data: Uint8Array;
    if (chunk === undefined) {
      if (joining) fail('another message falls inside a chunk sequence');
      data = rest;
    } else {
      joining ??= { id: chunk, verb, params, data: [] };
      if (chunk !== joining.id || verb !== joining.verb) fail("a chunk sequence's pieces differ in chunk id or verb");
      if (params.length > 0 && JSON.stringify(params) !== JSON.stringify(joining.params)) {
        fail("a later piece's parameters differ from the first piece's");
      }
      joining.data.push(...rest);
      if (more) continue;
      ({ verb, params } = joining);
      data = Uint8Array.from(joining.data);
      joining = undefined;
    }
    out.push({ verb, params, body: body(verb, data) });
  }
  if (joining) fail('a chunked message is not ended');
  if (other.length > 0) out.push({ raw: bytes(Uint8Array.from(other)) });
  return out;
}

/** What the session did to its terminal. */
type Effect = { write: Uint8Array } | { failed: Uint8Array } | { raw: boolean };

/** The terminal's side: an input that emits only the script's bytes, an output that keeps writes. */
class Terminal extends EventEmitter {
  readonly isTTY = true;
  isRaw = false;
  /** The step that what happens now belongs to. */
  current = 0;
  readonly effects: [number, Effect][] = [];
  /** Prefixes of the writes the terminal refuses, the first in line first. */
  readonly fail: Uint8Array[] = [];
  /** The step whose unfinished input was sent last, and when. */
  racing: [number, number] | undefined;

  constructor(
    /** The script, for the message of a lost race. */
    readonly script: string,
    /** Whether each step's input leaves a sequence unfinished. */
    readonly unfinished: readonly boolean[]
  ) {
    super();
  }

  setRawMode(mode: boolean): void {
    this.isRaw = mode;
    this.effects.push([this.current, { raw: mode }]);
  }

  write(data: Uint8Array | string): boolean {
    const written = typeof data === 'string' ? encoder.encode(data) : Uint8Array.from(data);
    const prefix = this.fail[0];
    if (prefix && startsWith(written, 0, [...prefix])) {
      this.fail.shift();
      this.effects.push([this.current, { failed: written }]);
      throw new Error('scripted write failure');
    }
    this.effects.push([this.current, { write: written }]);
    return true;
  }

  /** Sends a step's input, once the step before it can no longer have lost its race. */
  send(data: Uint8Array, step: number): void {
    this.guard();
    this.racing = this.unfinished[step] ? [step, performance.now()] : undefined;
    this.emit('data', data);
  }

  /** Stops the oracle when the session may have flushed the sequence a step left unfinished. */
  guard(): void {
    if (!this.racing) return;
    const [step, since] = this.racing;
    const waited = performance.now() - since;
    if (waited < RACE) return;
    console.error(
      `session-transcripts: ${this.script} step ${step}: the next step came ${Math.round(waited)} ms after ` +
        "this step left a sequence unfinished, against the session's 30 ms flush timer"
    );
    process.exit(RACED);
  }
}

/** One turn of the event loop: every promise a step started settles before it ends. */
const settle = (): Promise<void> => {
  const { promise, resolve } = Promise.withResolvers<void>();
  setImmediate(resolve);
  return promise;
};
const sleep = (ms: number): Promise<void> => {
  const { promise, resolve } = Promise.withResolvers<void>();
  setTimeout(resolve, ms);
  return promise;
};

function text(value: Json | undefined): string {
  if (typeof value !== 'string') fail(`${JSON.stringify(value)} is not a string`);
  return value;
}

/** The program's handler for a node's `on` entry: it hands the program the message. */
type Hand = (message: string, event: Event) => void;

/** An event a node's handler gets: the decoded fields the oracle reads, and the wire's object. */
type NodeEvent = Event & { readonly [field: string]: Json };

/** A node of a script's view, with handlers for the triggers its `on` names. */
function viewNode(value: Json, hand: Hand): unknown {
  const object = value as JsonObject;
  if (typeof object !== 'object' || object === null || Array.isArray(object)) fail('a node is an object');
  const props: Record<string, unknown> = { ...((object['p'] as JsonObject | undefined) ?? {}) };
  const menu: Record<string, (event: NodeEvent) => void> = {};
  const hold: Record<string, (event: NodeEvent) => void> = {};
  const action: Record<string, (event: NodeEvent) => void> = {};
  for (const [trigger, sent] of Object.entries((object['on'] as JsonObject | undefined) ?? {})) {
    const message = text(sent);
    const [kind, act] = trigger.split(':', 2) as [string, string | undefined];
    const event = (event: NodeEvent): void => hand(message, event);
    if (act !== undefined) {
      if (kind === 'menu') menu[act] = event;
      else if (kind === 'hold') hold[act] = event;
      else if (kind === 'action') action[act] = event;
      else if (kind === 'item') action[act] = (e: NodeEvent) => hand(`${message}:${text(e['item'] ?? '')}`, e);
      else fail(`unknown trigger ${trigger}`);
      continue;
    }
    switch (kind) {
      case 'click':
        props['onClick'] = event;
        break;
      case 'dblclick':
        props['onDblClick'] = event;
        break;
      case 'select':
        props['onSelect'] = (e: NodeEvent) => hand(`${message}:${text(e['item'])}`, e);
        break;
      case 'activate':
        props['onActivate'] = (e: NodeEvent) => hand(`${message}:${text(e['item'])}`, e);
        break;
      case 'toggle':
        props['onToggle'] = (e: NodeEvent) => hand(`${message}:${String(e['collapsed'])}`, e);
        break;
      case 'change':
        props['onChange'] = (e: NodeEvent) => hand(`${message}:${JSON.stringify(e['value'])}`, e);
        break;
      default:
        fail(`unknown trigger ${trigger}`);
    }
  }
  if (Object.keys(menu).length > 0) props['onMenu'] = menu;
  if (Object.keys(hold).length > 0) props['onHold'] = hold;
  if (Object.keys(action).length > 0) props['onAction'] = action;
  const children = ((object['c'] as Json[] | undefined) ?? []).map(child => viewNode(child, hand));
  return node(text(object['k']), props, children);
}

/** A script's view: `main`, `dock` and `layer`, each one node or a list of nodes. */
function view(value: Json, hand: Hand): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const [name, region] of Object.entries(value as JsonObject)) {
    if (!['main', 'dock', 'layer'].includes(name)) fail(`unknown region ${name}`);
    out[name] = Array.isArray(region) ? region.map(item => viewNode(item, hand)) : viewNode(region, hand);
  }
  return out;
}

/** A call's error: the thrown error's name and message. */
function error(thrown: unknown): Json {
  const e = thrown instanceof Error ? thrown : new Error(String(thrown));
  return { error: `${e.name}: ${e.message}` };
}

/** One script played against one session. */
class Play {
  readonly terminal: Terminal;
  session: Session | null = null;
  readonly surfaces: Surface[] = [];
  readonly results: Json[];
  readonly received: Json[][];
  /** Whether the session has ended (`close`, or a `start` that failed). */
  ended = false;
  /** Whether a `next` is waiting. */
  listening = false;

  constructor(terminal: Terminal, steps: number) {
    this.terminal = terminal;
    this.results = Array.from({ length: steps }, () => null);
    this.received = Array.from({ length: steps }, () => []);
  }

  hand(input: Json): void {
    this.received[this.terminal.current]!.push(input);
  }

  /** The session a call goes to. */
  live(): Session {
    return this.session ?? fail('a call without a session');
  }

  /**
   * Keeps one `next` waiting, so the program takes every input as the session hands it
   * over; a `next` that fails is the current step's result, and the next step listens again.
   */
  listen(): void {
    if (this.listening || this.ended || !this.session) return;
    this.listening = true;
    this.session.next().then(
      input => {
        this.listening = false;
        if (input === null) return;
        this.hand(input.type === 'key' ? { key: input.key } : { event: input.event.raw });
        this.listen();
      },
      thrown => {
        this.listening = false;
        this.results[this.terminal.current] = error(thrown);
      }
    );
  }

  surface(step: JsonObject): Surface {
    const index = step['surface'];
    if (typeof index !== 'number') fail('no surface');
    return this.surfaces[index] ?? fail(`no surface ${index}`);
  }

  /** Makes a call that returns at once; its result belongs to the step. */
  call(step: JsonObject): Json {
    const name = step['call'];
    const handler: Hand = (message, event) => this.hand({ msg: message, event: event.raw });
    try {
      switch (name) {
        case 'caps': {
          const caps = this.live().caps;
          return {
            term: caps.term,
            version: caps.ver,
            kinds: caps.kinds,
            features: caps.features,
            apc: caps.apc,
            credits: caps.credits,
            cols: caps.cols ?? null,
            cell: caps.cell ?? null,
            dark: caps.dark,
            reduceMotion: caps.reduceMotion,
            hour12: caps.hour12,
          };
        }
        case 'open': {
          const surface = this.live().open(step['surface']);
          this.surfaces.push(surface);
          return surface.id;
        }
        case 'render':
          this.surface(step).render(view(step['view']!, handler));
          return null;
        case 'send':
          this.surface(step).send(step['ops']);
          return null;
        case 'focus':
          this.surface(step).focus(step['id'] ?? null);
          return null;
        case 'reveal':
          this.surface(step).reveal(text(step['id']), text(step['at']));
          return null;
        case 'scroll':
          this.surface(step).scroll(text(step['id']), text(step['by']));
          return null;
        case 'settle':
          this.surface(step).settle(text(step['id']));
          return null;
        case 'suspend':
          this.surface(step).suspend();
          return null;
        case 'resume':
          this.surface(step).resume();
          return null;
        case 'stylesheet':
          this.surface(step).stylesheet(text(step['name']), step['css'] ?? null);
          return null;
        case 'closeSurface':
          void this.surface(step).close({ keep: step['keep'] });
          return null;
        case 'blob': {
          const mime = step['mime'];
          return this.live().blob(encoder.encode(text(step['data'])), mime ?? undefined);
        }
        case 'raw':
          // The TypeScript session has no call that writes bytes of the program's own.
          return { missing: true };
        default:
          return fail(`unknown call ${String(name)}`);
      }
    } catch (thrown) {
      return error(thrown);
    }
  }
}

async function play(script: JsonObject, hello: JsonObject): Promise<Json> {
  const name = text(script['script']);
  const steps = script['steps'] as JsonObject[];
  const inputs = steps.map(step => (step['input'] === undefined ? undefined : inputBytes(step['input'], hello)));
  const close = steps.findIndex(step => step['call'] === 'close');
  if (close >= 0 && close !== steps.length - 1) fail(`${name}: \`close\` is a script's last step`);
  const terminal = new Terminal(name, unfinished(steps, inputs));
  const state = new Play(terminal, steps.length);
  /** Sends an input step; what the session's handling of it throws is the step's result. */
  const feed = (step: number): void => {
    terminal.current = step;
    try {
      terminal.send(inputs[step]!, step);
    } catch (thrown) {
      state.results[step] = error(thrown);
    }
  };
  let at = 0;
  while (at < steps.length) {
    const step = steps[at]!;
    terminal.current = at;
    state.listen();
    const data = inputs[at];
    if (data) {
      if (state.ended) fail(`${name}: input after the session ended`);
      feed(at);
      at++;
    } else if (step['fail'] !== undefined) {
      terminal.fail.push(encoder.encode(text(step['fail'])));
      at++;
    } else if (step['wait'] !== undefined) {
      if (step['wait'] !== 'keys') fail(`${name}: a ${String(step['wait'])} wait must follow the call that waits`);
      // The script lets the session's own deadline pass, flush timer included.
      terminal.racing = undefined;
      await sleep(KEY_WAIT);
      at++;
    } else if (step['call'] === 'start' || step['call'] === 'blobs') {
      // A call that waits for the terminal gets the input steps after it, one at a time,
      // until it returns; when they run out and a `wait` follows, its own timer runs out.
      let result: Json = null;
      let done = false;
      let pending: Promise<Json>;
      if (step['call'] === 'start') {
        let last = at + 1;
        while (inputs[last]) last++;
        const lets = steps[last]?.['wait'] !== undefined;
        pending = connect({
          input: terminal,
          output: terminal,
          env: {},
          record: '',
          exitHooks: false,
          timeout: lets ? HELLO_TIMEOUT : ANSWERED_TIMEOUT,
          app: step['app'] ?? undefined,
          version: step['version'] ?? undefined,
          features: step['features'] ?? undefined,
          bracketedPaste: step['bracketedPaste'] ?? undefined,
          kittyKeyboard: step['kittyKeyboard'] ?? undefined,
        }).then(
          session => {
            if (session) {
              state.session = session;
              state.listen();
            } else state.ended = true;
            return session !== null;
          },
          thrown => {
            state.ended = true;
            throw thrown;
          }
        );
      } else {
        pending = state.live().blobs(step['ids']);
      }
      pending = pending.then(
        value => value,
        thrown => error(thrown)
      );
      void pending.then(value => {
        result = value;
        done = true;
      });
      await settle();
      while (!done && inputs[at + 1]) {
        feed(++at);
        await settle();
      }
      if (!done && steps[at + 1]?.['wait'] !== undefined) {
        at++;
        terminal.current = at;
        terminal.racing = undefined;
      }
      if (!done) await pending;
      state.results[at] = result;
      at++;
    } else if (step['call'] === 'close') {
      // The script's last step: no input follows it.
      state.results[at] = await state.live().close().then(
        () => null,
        thrown => error(thrown)
      );
      state.ended = true;
      at++;
    } else {
      if (!state.session) fail(`${name}: a call without a session`);
      state.results[at] = state.call(step);
      at++;
    }
    await settle();
    terminal.guard();
  }
  if (!state.ended) fail(`${name}: a script ends by closing its session`);
  if (terminal.fail.length > 0) fail(`${name}: a write the script fails was never made`);
  const lines = steps.map((step, index) => {
    const shown: JsonObject = { ...step };
    const data = inputs[index];
    if (data) shown['input'] = bytes(data);
    const written: number[] = [];
    const effects: Json[] = terminal.effects
      .filter(([step]) => step === index)
      .map(([, effect]) => {
        if ('write' in effect) {
          written.push(...effect.write);
          return { write: bytes(effect.write) };
        }
        if ('failed' in effect) return { failed: bytes(effect.failed) };
        return { raw: effect.raw };
      });
    return {
      step: shown,
      result: state.results[index]!,
      terminal: effects,
      sent: decode(Uint8Array.from(written)),
      received: state.received[index]!,
    };
  });
  return { script: name, follow: script['follow']!, steps: lines };
}

const scripts = JSON.parse(readFileSync(new URL('../session-scripts.json', import.meta.url), 'utf8')) as JsonObject;
const hello = scripts['hello'] as JsonObject;
const lines: string[] = [];
for (const script of scripts['scripts'] as JsonObject[]) {
  lines.push(JSON.stringify(await play(script, hello)));
}
if (lines.length !== expected) fail(`wrote ${lines.length} lines, not the ${expected} scripts/oracles.py expects`);
process.stdout.write(`${lines.join('\n')}\n`);
