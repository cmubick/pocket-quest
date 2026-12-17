import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { DIRS, DELTA, type Dir } from '../src/core/rules.ts';
import { isOpen, type Level, type Pos } from '../src/core/generator.ts';

export function vectors<T>(name: string): T {
  return JSON.parse(readFileSync(fileURLToPath(new URL(`../../spec/test-vectors/${name}`, import.meta.url)), 'utf8'));
}

/** Shortest path between two open cells, as directions. */
export function path(level: Level, from: Pos, to: Pos, avoid: Pos[] = []): Dir[] | null {
  const key = (p: Pos) => p.y * 100 + p.x;
  const prev = new Map<number, [Pos, Dir]>();
  const seen = new Set([key(from)]);
  const blocked = new Set(avoid.map(key));
  const queue = [from];
  while (queue.length) {
    const p = queue.shift()!;
    if (p.x === to.x && p.y === to.y) break;
    for (const d of DIRS) {
      const n = { x: p.x + DELTA[d].x, y: p.y + DELTA[d].y };
      if (isOpen(level.map, n) && !seen.has(key(n)) && !blocked.has(key(n))) {
        seen.add(key(n));
        prev.set(key(n), [p, d]);
        queue.push(n);
      }
    }
  }
  if (!seen.has(key(to))) return null;
  const out: Dir[] = [];
  for (let p = to; key(p) !== key(from); ) {
    const [q, d] = prev.get(key(p))!;
    out.push(d);
    p = q;
  }
  return out.reverse();
}
