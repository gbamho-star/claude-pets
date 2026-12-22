// Clawd, one character to a pixel. Fan art for personal use.
export type Eyes = 'open' | 'shut' | 'wide'
export type Feet = 'stand' | 'stepA' | 'stepB' | 'sit' | 'dangle'
export type Pose = { eyes: Eyes; feet: Feet; squash: 0 | 1 | 2; look: -1 | 0 | 1; tilt: -1 | 0 | 1 }
export type Rect = { x: number; y: number; w: number; h: number; color: string }

export const PIXEL_W = 0.5
export const PIXEL_H = 0.25
export const PX_COLS = 12
export const PX_ROWS = 9
export const PET_W = PX_COLS * PIXEL_W
export const PET_H = PX_ROWS * PIXEL_H

const COLORS: Record<string, string> = {
  b: '#d97757',
  k: '#1f1e1d',
  r: '#f0506e',
  o: '#ffb3c1',
}

const BODY = [
  '.bbbbbbbbbb.',
  '.bbbbbbbbbb.',
  '.bbbbbbbbbb.',
  '.bbbbbbbbbb.',
  'bbbbbbbbbbbb',
  'bbbbbbbbbbbb',
  '.bbbbbbbbbb.',
]

const EYES: Record<Eyes, readonly [string, string, string]> = {
  open: ['.k.', '.k.', '...'],
  shut: ['...', 'kkk', '...'],
  wide: ['kk.', 'kk.', '...'],
}

const FEET: Record<Feet, readonly string[]> = {
  stand: ['..b.b..b.b..', '..b.b..b.b..'],
  stepA: ['..b.b..b.b..', '....b....b..'],
  stepB: ['..b.b..b.b..', '..b....b....'],
  sit: ['.bb.b..b.bb.'],
  dangle: ['.b..b..b..b.'],
}

const stamp = (rows: string[], x: number, y: number, art: readonly string[]) => {
  art.forEach((line, dy) => {
    const row = [...rows[y + dy]!]
    ;[...line].forEach((ch, dx) => {
      if (ch !== '.') row[x + dx] = ch
    })
    rows[y + dy] = row.join('')
  })
}

export const draw = (pose: Pose): string[] => {
  const rows = [...BODY]
  stamp(rows, 2 + pose.look, 1 + pose.tilt, EYES[pose.eyes])
  stamp(rows, 7 + pose.look, 1 + pose.tilt, EYES[pose.eyes])
  // Squashing drops belly rows, so the feet stay on the ground.
  if (pose.squash > 0) rows.splice(-pose.squash)
  rows.push(...FEET[pose.feet])
  while (rows.length < PX_ROWS) rows.unshift('.'.repeat(PX_COLS))

  return rows
}

// Joins same-coloured pixels into as few boxes as it can.
export const toRects = (rows: readonly string[]): Rect[] => {
  const grid = rows.map(row => [...row])
  const rects: Rect[] = []
  grid.forEach((row, y) =>
    row.forEach((_, x) => {
      const ch = grid[y]![x]!
      if (ch === '.') return
      let w = 1
      while (grid[y]![x + w] === ch) w += 1
      let h = 1
      while (grid[y + h]?.slice(x, x + w).every(c => c === ch)) h += 1
      for (let j = 0; j < h; j += 1) {
        for (let i = 0; i < w; i += 1) grid[y + j]![x + i] = '.'
      }
      rects.push({
        x: x * PIXEL_W,
        y: y * PIXEL_H,
        w: w * PIXEL_W,
        h: h * PIXEL_H,
        color: COLORS[ch]!,
      })
    }),
  )

  return rects
}

const cache = new Map<string, Rect[]>()
export const petRects = (pose: Pose): Rect[] => {
  const key = `${pose.eyes}${pose.feet}${pose.squash}${pose.look}${pose.tilt}`
  const known = cache.get(key) ?? toRects(draw(pose))
  cache.set(key, known)

  return known
}
