// Writes the documents the nine elements recordings replay into, one JSON object per line,
// for the builders' tests and as the inputs of the `plain` oracles:
//
//   bun Oracles/typescript/elements-documents.ts <the Tern SDK's typescript folder> <pages> \
//     > Tests/Vectors/elements-documents.jsonl
//
// `mise run oracles` runs it against the commit `scripts/config/tern-sdk.json` pins, with
// the Bun `mise.toml` pins, and compares the output with the committed file. It names the
// number of pages, which `scripts/oracles.py` holds.
//
// The SDK has no document of the surface to read: its `test/terminal.ts` stand-in keeps the
// messages a program wrote, not the document they build. So the program reads each
// recording's `.raw` (the program's bytes, which `scripts/oracles.py` copies into
// `Oracles/recordings/` from the committed fixtures) with the SDK's own `splitMessage`,
// and applies each frame's operations to a tree of its own, the smallest one the
// reference's table of frame operations (`protocol/documents.md`) describes. The
// recordings use `add`, `set`, `del` and `text` and no other operation that changes a
// document; `focus`, `reveal`, `scroll`, `settle`, `suspend` and `resume` change none; the
// program stops on any other.
//
// Each line is {"page", "recording", "surface", "mode", "frames", "document"}: the page's
// name, the recording's, the id and the mode of the surface its `o` message opened, the
// number of frames replayed, and the document after the last frame, `{"main", "dock",
// "layer"} of wire nodes (`id`, `k`, then `p` and `c` when not empty) or null: the document
// a terminal holds, so a prop a node was sent as null is absent. The close message that
// ends every recording is not applied.

const sdk = process.argv[2];
const count = Number(process.argv[3]);
if (!sdk || !Number.isInteger(count) || count < 1) {
  console.error('usage: bun Oracles/typescript/elements-documents.ts <tern-sdk>/typescript <pages>');
  process.exit(2);
}
// The SDK's folder is the argument, so its module is imported at run time.
const { splitMessage } = await import(`${sdk}/src/wire.ts`);

const pages = ['chrome', 'data', 'el', 'input', 'layout', 'lists', 'motion', 'text', 'work'];
if (pages.length !== count) {
  console.error(`${pages.length} pages, not the ${count} scripts/oracles.py expects`);
  process.exit(2);
}

type Json = null | boolean | number | string | Json[] | { [key: string]: Json };
type Props = { [key: string]: Json };
type Node = { id: string; k: string; p: Props; c: Node[] };

const decoder = new TextDecoder();
const regionNames = ['main', 'dock', 'layer'];
// Operations that leave the document as it is.
const unchanging = new Set(['focus', 'reveal', 'scroll', 'settle', 'suspend', 'resume']);

function fail(page: string, message: string): never {
  console.error(`${page}: ${message}`);
  process.exit(1);
}

/** The TSP messages of the program's bytes, each as the SDK's `splitMessage` reads it. */
function messages(bytes: Uint8Array): { verb: string; params: readonly (readonly [string, string])[]; body: string }[] {
  const out = [];
  let at = 0;
  for (;;) {
    const start = bytes.indexOf(0x1b, at);
    if (start < 0) break;
    if (bytes[start + 1] !== 0x5f) {
      at = start + 1;
      continue;
    }
    let end = start + 2;
    while (end < bytes.length && !(bytes[end] === 0x1b && bytes[end + 1] === 0x5c)) end++;
    at = end + 2;
    const inner = bytes.subarray(start + 2, end);
    if (decoder.decode(inner.subarray(0, 4)) !== 'tsp;') continue;
    const split = splitMessage(inner.subarray(4));
    if (!split) continue;
    out.push({ verb: split.verb, params: split.params, body: decoder.decode(split.body) });
  }
  return out;
}

function toNode(page: string, wire: Json): Node {
  if (typeof wire !== 'object' || wire === null || Array.isArray(wire)) fail(page, 'a node is not an object');
  const { id, k, p, c } = wire as { [key: string]: Json };
  if (typeof id !== 'string' || typeof k !== 'string') fail(page, 'a node has no id or kind');
  // A null prop is dropped, as if absent (`protocol/documents.md`), as `set` does.
  const props: Props = {};
  for (const [key, value] of Object.entries((p ?? {}) as Props)) if (value !== null) props[key] = value;
  const children = ((c ?? []) as Json[]).map(child => toNode(page, child));
  return { id, k, p: props, c: children };
}

function written(node: Node): Record<string, unknown> {
  const out: Record<string, unknown> = { id: node.id, k: node.k };
  if (Object.keys(node.p).length > 0) out['p'] = node.p;
  if (node.c.length > 0) out['c'] = node.c.map(written);
  return out;
}

const lines: string[] = [];
for (const page of pages) {
  const recording = `tern-sdk-0.2.0-elements-${page}`;
  const raw = new Uint8Array(await Bun.file(`${import.meta.dir}/../recordings/${recording}.raw`).arrayBuffer());
  let surface = '';
  let mode = '';
  let frames = 0;
  let root: Node | undefined;
  const index = new Map<string, Node>();
  const parents = new Map<string, Node>();

  const register = (node: Node, parent: Node): void => {
    if (index.has(node.id)) fail(page, `${node.id} is added twice`);
    index.set(node.id, node);
    parents.set(node.id, parent);
    node.c.forEach(child => register(child, node));
  };
  const find = (id: string): Node => index.get(id) ?? fail(page, `unknown id ${id}`);

  let closed = false;
  for (const message of messages(raw)) {
    if (closed) fail(page, 'a message after the close');
    if (message.verb === 'x') {
      closed = true;
      continue;
    }
    if (message.verb !== 'o' && message.verb !== 'f') continue;
    if (message.params.length > 0) fail(page, `a message with parameters (${message.verb})`);
    const body = JSON.parse(message.body) as { [key: string]: Json };
    if (message.verb === 'o') {
      if (root) fail(page, 'two surfaces');
      surface = String(body['id']);
      mode = String(body['mode']);
      root = { id: surface, k: 'col', p: {}, c: [] };
      index.set(surface, root);
      continue;
    }
    if (!root || body['sf'] !== surface) fail(page, 'a frame of another surface');
    frames++;
    for (const op of body['ops'] as Json[][]) {
      const verb = op[0] as string;
      if (verb === 'add') {
        const [, id, parentId, before, wire] = op as [string, string, string, string | null, Json];
        const node = toNode(page, wire);
        if (node.id !== id) fail(page, `add ${id} holds node ${node.id}`);
        const parent = find(parentId);
        const at = before === null ? parent.c.length : parent.c.indexOf(find(before));
        if (at < 0) fail(page, `${before} is not a child of ${parentId}`);
        parent.c.splice(at, 0, node);
        register(node, parent);
      } else if (verb === 'set') {
        const node = find(op[1] as string);
        for (const [key, value] of Object.entries(op[2] as Props)) {
          if (value === null) delete node.p[key];
          else node.p[key] = value;
        }
      } else if (verb === 'text') {
        const node = find(op[1] as string);
        const text = op[3] as string;
        node.p['text'] = op[2] === 'append' ? String(node.p['text'] ?? '') + text : text;
      } else if (verb === 'del') {
        const node = find(op[1] as string);
        const parent = parents.get(node.id) ?? fail(page, `${node.id} is the surface`);
        parent.c.splice(parent.c.indexOf(node), 1);
        const drop = (n: Node): void => {
          index.delete(n.id);
          parents.delete(n.id);
          n.c.forEach(drop);
        };
        drop(node);
      } else if (!unchanging.has(verb)) {
        fail(page, `an operation this replay does not apply: ${verb}`);
      }
    }
  }
  if (!root || !closed) fail(page, 'no surface, or no close');
  const document: Record<string, unknown> = {};
  for (const child of root.c) if (!regionNames.includes(child.id)) fail(page, `a region named ${child.id}`);
  for (const name of regionNames) {
    const region = root.c.find(child => child.id === name);
    document[name] = region ? written(region) : null;
  }
  lines.push(JSON.stringify({ page, recording, surface, mode, frames, document }));
}
process.stdout.write(lines.join('\n') + '\n');
