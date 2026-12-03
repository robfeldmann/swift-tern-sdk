// Writes the key decodings of the Tern TypeScript SDK's `KeyDecoder` for the byte chunks of
// Oracles/key-inputs.json, one JSON object per line:
//
//   bun Oracles/typescript/key-decodings.ts <the Tern SDK's typescript folder> <lines> \
//     > Tests/Vectors/key-decodings-typescript.jsonl
//
// `mise run oracles` runs it against the commit `scripts/config/tern-sdk.json` pins, with
// the Bun `mise.toml` pins, and compares the output with the committed file. It names the
// number of lines, which `scripts/oracles.py` holds. `rust/key-decodings.rs` feeds the same
// chunks to the Rust SDK.
//
// Each line is one case fed to a new decoder, {"case", "group", "follow", "chunks", "keys",
// "flush", "pending"}: the case's name, group and `follow`; its chunks as the inputs file
// has them (bytes, or {"flush": true} for a call to `flush`); the keys each chunk's call
// returned, in order; the keys the flush after the last chunk returned; and the decoder's
// `pending` after each chunk's call and after that last flush. A key is {"name", "text",
// "ctrl", "alt", "shift", "meta"}: the fields of the SDK's `Key`, `text` null when the key has
// none. The SDK has no chord test, typed text or display, so a key has no "is", "typed" or
// "display".
//
// Every case that is one chunk of 2 to 32 bytes that are not all printable ASCII is also fed
// cut at each byte boundary: one line per cut, named `<case>@<bytes in the first chunk>`,
// right after its case, with the case's group and `follow` and the two pieces as its chunks.

import { readFileSync } from 'node:fs';

const sdk = process.argv[2];
const count = Number(process.argv[3]);
if (!sdk || !Number.isInteger(count) || count < 1) {
  console.error('usage: bun Oracles/typescript/key-decodings.ts <tern-sdk>/typescript <lines>');
  process.exit(2);
}

interface Key {
  readonly name: string;
  readonly text?: string;
  readonly ctrl: boolean;
  readonly alt: boolean;
  readonly shift: boolean;
  readonly meta: boolean;
}

interface Decoder {
  feed(data: Uint8Array): Key[];
  flush(): Key[];
  readonly pending: boolean;
}

// The SDK's folder is the argument, so its module is imported at run time, untyped: the cast
// names the calls the oracle makes.
const { KeyDecoder } = (await import(`${sdk}/src/keys.ts`)) as { KeyDecoder: new () => Decoder };

/** The longest single chunk that is also fed cut at every byte boundary. */
const LONGEST_SPLIT = 32;

type Json = null | boolean | number | string | Json[] | { [key: string]: Json };

type Step = { feed: Uint8Array } | { flush: true };

interface Inputs {
  chords: string[];
  cases: { case: string; group: string; follow: string; chunks: (string | { base64: string } | { flush: true })[] }[];
}

const inputs: Inputs = JSON.parse(readFileSync(new URL('../key-inputs.json', import.meta.url), 'utf8'));

const encoder = new TextEncoder();
// `ignoreBOM`, so a chunk that is U+FEFF is written as it is.
const strict = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true });

/** A step as the inputs file writes it: a string (UTF-8 bytes), {"base64": …} or {"flush": true}. */
function step(chunk: Inputs['cases'][number]['chunks'][number]): Step {
  if (typeof chunk === 'string') return { feed: encoder.encode(chunk) };
  if ('flush' in chunk) return { flush: true };
  return { feed: new Uint8Array(Buffer.from(chunk.base64, 'base64')) };
}

/** Bytes written whole: a JSON string when they are UTF-8, else {"base64": …}. */
function bytes(data: Uint8Array): Json {
  try {
    return strict.decode(data);
  } catch {
    return { base64: Buffer.from(data).toString('base64') };
  }
}

/** A key as the vector writes it. */
function key(found: Key): Json {
  return {
    name: found.name,
    text: found.text ?? null,
    ctrl: found.ctrl,
    alt: found.alt,
    shift: found.shift,
    meta: found.meta,
  };
}

/** One line: the steps fed to a new decoder, then a flush. */
function line(name: string, group: string, follow: string, steps: Step[]): string {
  const decoder = new KeyDecoder();
  const chunks: Json[] = [];
  const returned: Json[] = [];
  const pending: boolean[] = [];
  for (const one of steps) {
    if ('feed' in one) {
      chunks.push(bytes(one.feed));
      returned.push(decoder.feed(one.feed).map(key));
    } else {
      chunks.push({ flush: true });
      returned.push(decoder.flush().map(key));
    }
    pending.push(decoder.pending);
  }
  const flush = decoder.flush().map(key);
  pending.push(decoder.pending);
  return JSON.stringify({
    case: name,
    group,
    follow,
    chunks,
    keys: returned,
    flush,
    pending,
  });
}

const lines: string[] = [];
for (const entry of inputs.cases) {
  const steps = entry.chunks.map(step);
  lines.push(line(entry.case, entry.group, entry.follow, steps));
  const [only] = steps;
  if (steps.length === 1 && only && 'feed' in only) {
    const data = only.feed;
    if (data.length >= 2 && data.length <= LONGEST_SPLIT && !data.every(b => b >= 0x20 && b <= 0x7e)) {
      for (let cut = 1; cut < data.length; cut++) {
        const pieces: Step[] = [{ feed: data.slice(0, cut) }, { feed: data.slice(cut) }];
        lines.push(line(`${entry.case}@${cut}`, entry.group, entry.follow, pieces));
      }
    }
  }
}
if (lines.length !== count) {
  console.error(`${lines.length} lines, not the ${count} scripts/oracles.py expects`);
  process.exit(2);
}
process.stdout.write(lines.join('\n') + '\n');
