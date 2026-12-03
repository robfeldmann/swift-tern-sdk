// Writes pairs of views and the frame operations the TypeScript SDK's reconciler turns the
// first into the second, one JSON object per line, for the reconciler's tests:
//
//   bun Oracles/typescript/reconciler-pairs.ts <the Tern SDK's typescript folder> <pairs> \
//     > Tests/Vectors/reconciler-pairs.jsonl
//
// `mise run oracles` runs it against the commit `scripts/config/tern-sdk.json` pins, with
// the Bun `mise.toml` pins, and compares the output with the committed file. It names the
// number of pairs, which `scripts/oracles.py` holds.
//
// Each line is {"first": regions, "ops": [op…], "second": regions}, where regions maps
// `main`, `dock` and `layer` to a wire node or null. The SDK is only imported, never
// changed; the pairs come from a seeded generator, so a run gives the same file.

const sdk = process.argv[2];
const pairs = Number(process.argv[3]);
if (!sdk || !Number.isInteger(pairs) || pairs < 1) {
  console.error('usage: bun Oracles/typescript/reconciler-pairs.ts <tern-sdk>/typescript <pairs>');
  process.exit(2);
}
// The SDK's folder is the argument, so its modules are imported at run time.
const { Node } = await import(`${sdk}/src/nodes.ts`);
const { View } = await import(`${sdk}/src/reconcile.ts`);

/** Mulberry32: a small seeded generator, so the fixture is reproducible. */
function generator(seed: number): () => number {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const random = generator(20261121);
const chance = (p: number): boolean => random() < p;
const pick = <T>(items: readonly T[]): T => items[Math.floor(random() * items.length)] as T;
const between = (low: number, high: number): number => low + Math.floor(random() * (high - low + 1));

// Text kinds of the reference (`documents.md`) and kinds that hold children. The SDK also
// counts `doc` a text kind, which the reference does not, so it is left out.
const textKinds = ['text', 'md', 'code', 'shimmer'] as const;
const containerKinds = ['col', 'row', 'card', 'list', 'item'] as const;
const words = ['alpha', 'beta', 'gamma', 'delta', 'tests', 'build', 'done', 'é', '😀', '中文'];
const keys = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'];

type Props = Record<string, unknown>;
interface Shape {
  kind: string;
  props: Props;
  children: Shape[];
}

const isText = (kind: string): boolean => (textKinds as readonly string[]).includes(kind);

function sentence(): string {
  return Array.from({ length: between(1, 4) }, () => pick(words)).join(' ');
}

function randomProps(kind: string): Props {
  const props: Props = {};
  if (isText(kind) && chance(0.85)) props['text'] = sentence();
  if (chance(0.4)) props['tone'] = pick(['muted', 'accent', 'danger']);
  if (chance(0.3)) props['collapsed'] = chance(0.5);
  if (chance(0.2)) props['max'] = { h: between(1, 9) };
  if (chance(0.15)) props['spans'] = [{ t: pick(words), s: 'strong' }];
  return props;
}

/** A random subtree; children carry `key` props from a small pool, so reorders become moves. */
function shape(depth: number): Shape {
  const leaf = depth <= 0 || chance(0.35);
  const kind = leaf ? (chance(0.8) ? pick(textKinds) : pick(containerKinds)) : pick(containerKinds);
  const props = randomProps(kind);
  const children: Shape[] = [];
  if (!isText(kind) && !leaf) {
    const used = new Set<string>();
    for (let i = between(0, 5); i > 0; i--) {
      const child = shape(depth - 1);
      if (chance(0.7)) {
        const key = pick(keys);
        if (used.has(key)) continue;
        used.add(key);
        child.props['key'] = key;
      }
      children.push(child);
    }
  }
  return { kind, props, children };
}

function changedText(text: unknown): unknown {
  switch (between(0, 3)) {
    case 0:
      return typeof text === 'string' && text !== '' ? text + ' ' + sentence() : sentence();
    case 1:
      return sentence();
    case 2:
      return undefined;
    default:
      return '';
  }
}

/** A changed copy of `node`: props, text, kind and children each change by chance. */
function mutate(node: Shape, depth: number): Shape {
  let kind = node.kind;
  const props: Props = { ...node.props };
  if (chance(0.08)) {
    kind = isText(kind) ? pick(textKinds) : pick(containerKinds);
    if (!isText(kind)) delete props['text'];
  }
  if (chance(0.3)) props['tone'] = pick(['muted', 'accent', 'danger']);
  if (chance(0.15)) delete props['tone'];
  if (chance(0.15)) props['collapsed'] = chance(0.5);
  if (chance(0.1)) delete props['max'];
  if (isText(kind) && chance(0.5)) {
    const text = changedText(props['text']);
    if (text === undefined) delete props['text'];
    else props['text'] = text;
  }
  let children = isText(kind) ? [] : node.children.map(child => mutate(child, depth - 1));
  if (!isText(kind)) {
    if (chance(0.25)) children = children.filter(() => chance(0.7));
    if (chance(0.5)) {
      for (let i = children.length - 1; i > 0; i--) {
        const j = Math.floor(random() * (i + 1));
        [children[i], children[j]] = [children[j] as Shape, children[i] as Shape];
      }
    }
    if (chance(0.3) && depth > 0) {
      const used = new Set(children.map(child => child.props['key']));
      for (let i = between(1, 3); i > 0; i--) {
        const child = shape(depth - 1);
        const key = pick(keys);
        if (used.has(key)) continue;
        used.add(key);
        child.props['key'] = key;
        children.splice(between(0, children.length), 0, child);
      }
    }
    // Unkeyed children are named by position, so keep their order unless they are dropped.
    const unkeyed = children.filter(child => child.props['key'] === undefined);
    const keyed = children.filter(child => child.props['key'] !== undefined);
    children = chance(0.5) ? [...keyed, ...unkeyed] : [...unkeyed, ...keyed];
  }
  return { kind, props, children };
}

function sdkNode(shape: Shape): unknown {
  return new Node(shape.kind, shape.props, shape.children.map(sdkNode));
}

type Regions = Partial<Record<'main' | 'dock' | 'layer', Shape>>;

function randomRegions(depth: number): Regions {
  const regions: Regions = { main: { kind: 'col', props: {}, children: shape(depth).children } };
  if (chance(0.5)) regions.dock = shape(depth - 1);
  if (chance(0.3)) regions.layer = shape(depth - 1);
  return regions;
}

function mutateRegions(regions: Regions, depth: number): Regions {
  const next: Regions = {};
  for (const name of ['main', 'dock', 'layer'] as const) {
    const region = regions[name];
    if (region && chance(0.85)) next[name] = mutate(region, depth);
    else if (!region && chance(0.3)) next[name] = shape(depth - 1);
  }
  return next;
}

function view(regions: Regions): InstanceType<typeof View> {
  return View.from({
    main: regions.main ? sdkNode(regions.main) : undefined,
    dock: regions.dock ? sdkNode(regions.dock) : undefined,
    layer: regions.layer ? sdkNode(regions.layer) : undefined,
  });
}

function wire(value: InstanceType<typeof View>): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  ['main', 'dock', 'layer'].forEach((name, i) => {
    out[name] = value.regions[i]?.wire() ?? null;
  });
  return out;
}

const lines: string[] = [];
for (let pair = 0; pair < pairs; pair++) {
  const depth = pair < 120 ? between(1, 4) : between(5, 6);
  const regions = randomRegions(depth);
  // Most pairs are a change of one view; every eighth is two unrelated views.
  const next = pair % 8 === 0 ? mutateRegions(randomRegions(depth), depth) : mutateRegions(regions, depth);
  const first = view(regions);
  const second = view(next);
  lines.push(JSON.stringify({ first: wire(first), ops: first.ops(second, 's1'), second: wire(second) }));
}
process.stdout.write(lines.join('\n') + '\n');
