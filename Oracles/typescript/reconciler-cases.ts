// Writes the hand-built cases of Oracles/reconciler-cases.json through the TypeScript SDK's
// reconciler, one JSON object per line, for the reconciler's tests:
//
//   bun Oracles/typescript/reconciler-cases.ts <the Tern SDK's typescript folder> <cases> \
//     > Tests/Vectors/reconciler-cases-typescript.jsonl
//
// `mise run oracles` runs it against the commit `scripts/config/tern-sdk.json` pins, with
// the Bun `mise.toml` pins, and compares the output with the committed file. It names the
// number of cases, which `scripts/oracles.py` holds. `rust/reconciler-cases.rs` runs the
// same cases through the Rust SDK.
//
// Each line is {"case", "group", "input": {"first", "second"}, "first", "ops", "second"}:
// the case's name and group, and its two views as this program parsed them; each view as
// `{"main", "dock", "layer"}` of wire nodes (or null) with the ids the SDK derived, or
// `{"refused": message, "refusedBy": the class name of the error}` when the SDK would not
// take it; and the operations turning the first into the second at surface `s1`, null
// when either view was refused. The SDK is only imported, never changed.
//
// The SDK has no entry point for a whole view in JSON, so each view is built from what it
// does take: `fromJson` makes a node of each JSON object (a region that is an object, an
// element of a list, however deep), and the object of regions, or the list, goes to
// `View.from`. What is not an object (null, a boolean, a string, a number) is left in the
// list for `View.from` to take or refuse, so `refusedBy` tells `fromJson`'s `TypeError`
// from the reconciler's `ViewError`.

const sdk = process.argv[2];
const count = Number(process.argv[3]);
if (!sdk || !Number.isInteger(count) || count < 1) {
  console.error('usage: bun Oracles/typescript/reconciler-cases.ts <tern-sdk>/typescript <cases>');
  process.exit(2);
}
// The SDK's folder is the argument, so its modules are imported at run time.
const { fromJson } = await import(`${sdk}/src/nodes.ts`);
const { View } = await import(`${sdk}/src/reconcile.ts`);

const regionNames = ['main', 'dock', 'layer'] as const;

type Plain = Record<string, unknown>;

const isObject = (value: unknown): value is Plain =>
  typeof value === 'object' && value !== null && !Array.isArray(value);

/** A list with a node made of each object in it, however deep; the rest as it is. */
function nodes(list: unknown[]): unknown[] {
  return list.map(item =>
    isObject(item) ? fromJson(item) : Array.isArray(item) ? nodes(item) : item
  );
}

/** What `View.from` takes for a JSON view: nodes made of its node objects, the rest as it is. */
function load(input: unknown): unknown {
  if (Array.isArray(input)) return nodes(input);
  if (!isObject(input)) return input;
  const made = new Map<string, unknown>();
  for (const name of regionNames) {
    if (!Object.hasOwn(input, name)) continue;
    const value = input[name];
    made.set(
      name,
      Array.isArray(value) ? nodes(value) : isObject(value) ? fromJson(value) : value
    );
  }
  return Object.fromEntries(
    Object.entries(input).map(([name, value]) => [name, made.has(name) ? made.get(name) : value])
  );
}

type Built = { view: InstanceType<typeof View> } | { refused: string; refusedBy: string };

function build(input: unknown): Built {
  try {
    return { view: View.from(load(input)) };
  } catch (error) {
    if (!(error instanceof Error)) throw error;
    return { refused: error.message, refusedBy: error.constructor.name };
  }
}

function written(built: Built): Plain {
  if ('refused' in built) return { refused: built.refused, refusedBy: built.refusedBy };
  const out: Plain = {};
  regionNames.forEach((name, i) => {
    out[name] = built.view.regions[i]?.wire() ?? null;
  });
  return out;
}

const cases: { case: string; group: string; first: unknown; second: unknown }[] = JSON.parse(
  await Bun.file(`${import.meta.dir}/../reconciler-cases.json`).text()
);
if (cases.length !== count) {
  console.error(`${cases.length} cases, not the ${count} scripts/oracles.py expects`);
  process.exit(2);
}

const lines: string[] = [];
for (const entry of cases) {
  const first = build(entry.first);
  const second = build(entry.second);
  const ops = 'view' in first && 'view' in second ? first.view.ops(second.view, 's1') : null;
  lines.push(
    JSON.stringify({
      case: entry.case,
      group: entry.group,
      input: { first: entry.first, second: entry.second },
      first: written(first),
      ops,
      second: written(second),
    })
  );
}
process.stdout.write(lines.join('\n') + '\n');
