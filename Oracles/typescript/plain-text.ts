// Writes what the TypeScript SDK's `plain` returns for the documents the elements
// recordings replay into and for the hand-built views of Oracles/plain-cases.json, one JSON
// object per line, for the tests of `plain`:
//
//   bun Oracles/typescript/plain-text.ts <the Tern SDK's typescript folder> <lines> \
//     <elements-documents.jsonl> > Tests/Vectors/plain-text-typescript.jsonl
//
// `mise run oracles` runs it against the commit `scripts/config/tern-sdk.json` pins, with
// the Bun `mise.toml` pins, and compares the output with the committed file. It names the
// number of lines, which `scripts/oracles.py` holds, and reads the documents vector this
// run's `typescript/elements-documents.ts` wrote. `rust/plain-text.rs` runs the same inputs
// through the Rust SDK.
//
// Each line is {"name", "group", "follow", "cols", "text"}: the document's (`page-<page>`,
// group `pages`) or the case's name and group, which of the two ports a Swift test follows
// (the case's `follow`; `rust` for the documents), the width `plain` was given, and the
// text it returned, whole. Every document is written at 40, 80 and 120 columns; a case at
// its own `cols` or, without them, at the same three.
//
// The SDK has no entry point for a view in JSON, so each region is made with `fromJson` and
// the three go to `plain` as `{main, dock, layer}`, as `reconciler-cases.ts` does. `fromJson`
// drops the ids a document carries; `plain` reads the ids the reconciler derives from the
// keys, which are the same.

import { readFileSync } from 'node:fs';

const sdk = process.argv[2];
const count = Number(process.argv[3]);
const documents = process.argv[4];
if (!sdk || !Number.isInteger(count) || count < 1 || !documents) {
  console.error('usage: bun Oracles/typescript/plain-text.ts <tern-sdk>/typescript <lines> <documents>');
  process.exit(2);
}
// The SDK's folder is the argument, so its modules are imported at run time.
const { fromJson } = await import(`${sdk}/src/nodes.ts`);
const { plain } = await import(`${sdk}/src/plain.ts`);

const regionNames = ['main', 'dock', 'layer'] as const;
const widths = [40, 80, 120];

type Json = null | boolean | number | string | Json[] | { [key: string]: Json };
type Input = { name: string; group: string; follow: string; cols: number[]; view: Json };

const inputs: Input[] = [];
for (const line of readFileSync(documents, 'utf8').split('\n')) {
  if (line === '') continue;
  const page = JSON.parse(line) as { page: string; document: Json };
  inputs.push({ name: `page-${page.page}`, group: 'pages', follow: 'rust', cols: widths, view: page.document });
}
const cases = JSON.parse(readFileSync(new URL('../plain-cases.json', import.meta.url), 'utf8')) as {
  case: string;
  group: string;
  follow: string;
  cols?: number[];
  view: Json;
}[];
for (const entry of cases) {
  inputs.push({ name: entry.case, group: entry.group, follow: entry.follow, cols: entry.cols ?? widths, view: entry.view });
}

/** What `plain` takes for a JSON view: a node made of each region that is an object. */
function load(view: Json): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  const regions = view as { [key: string]: Json };
  for (const name of regionNames) {
    const region = regions[name];
    if (region !== undefined && region !== null) out[name] = fromJson(region);
  }
  return out;
}

const lines: string[] = [];
for (const input of inputs) {
  const view = load(input.view);
  for (const cols of input.cols) {
    const text: string = plain(view, cols);
    lines.push(JSON.stringify({ name: input.name, group: input.group, follow: input.follow, cols, text }));
  }
}
if (lines.length !== count) {
  console.error(`${lines.length} lines, not the ${count} scripts/oracles.py expects`);
  process.exit(1);
}
process.stdout.write(lines.join('\n') + '\n');
