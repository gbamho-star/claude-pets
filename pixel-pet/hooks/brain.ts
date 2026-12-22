// What the pet decides and how he moves. No drawing here, and nothing but
// plain numbers: x in columns, y in rows, seconds.
import { PET_H, PET_W } from './sprite'
import type { Pose } from './sprite'

export type Solid = { x: number; y: number; columns: number; rows: number }
export type World = {
  columns: number
  rows: number
  solids: readonly Solid[]
  isWorking: boolean
  isStill: boolean
}
type Mode = 'idle' | 'walk' | 'sit' | 'hop' | 'fall' | 'held' | 'nap'
export type Pet = {
  x: number
  y: number
  mode: Mode
  dir: -1 | 1
  clock: number
  modeFor: number
  modeEnds: number
  quietFor: number
  nextLine: number
  line: string
  lineEnds: number
  vy: number
  wasThrown: boolean
  isHidden: boolean
  retryAt: number
  hop: { x0: number; y0: number; x1: number; y1: number; high: number; time: number } | null
  grab: { dx: number; dy: number; x: number; y: number; isDrag: boolean } | null
  // How flat a click has him: above 0 squashed, below 0 stretched.
  squish: { by: number; speed: number; until: number }
  // Where the mouse was last seen, and when.
  mouse: { x: number; y: number; at: number } | null
  chase: { next: number; ends: number; nextLeap: number }
  random: () => number
}

export const NAP_AFTER = 180
const LINE_FOR = 5
export const CHASE_FOR = 15
// Seconds between one chase and the next, and how fast he runs in one.
const CHASE_EVERY = [45, 120] as const
const CHASE_SPEED = 10
const EPS = 0.06

export const LINES = {
  idle: [
    'did you save?',
    'looks fine to me',
    'have you tried snacks?',
    'I could do that. I won\'t.',
    'tabs. obviously.',
    'I saw that typo.',
    'supervising.',
    'this is my chat now',
    'ship it. what\'s the worst?',
    'blink. you forgot.',
  ],
  landed: ['rude.', 'ten out of ten', 'I meant to do that', 'again!'],
} as const

const pick = <T>(pet: Pet, list: readonly T[]): T =>
  list[Math.min(list.length - 1, Math.floor(pet.random() * list.length))]!
const between = (pet: Pet, low: number, high: number) => low + pet.random() * (high - low)

export const isFree = (world: World, x: number, y: number, w: number, h: number) =>
  x >= -EPS &&
  y >= -EPS &&
  x + w <= world.columns + EPS &&
  y + h <= world.rows + EPS &&
  !world.solids.some(
    s =>
      x + w > s.x + EPS &&
      x < s.x + s.columns - EPS &&
      y + h > s.y + EPS &&
      y < s.y + s.rows - EPS,
  )

const fits = (world: World, x: number, y: number) => isFree(world, x, y, PET_W, PET_H)

// How many of his columns have something under them.
const footing = (world: World, x: number, y: number) => {
  const feet = y + PET_H
  if (Math.abs(feet - world.rows) < 0.1) return PET_W
  let most = 0
  for (const s of world.solids) {
    if (Math.abs(s.y - feet) < 0.1) {
      most = Math.max(most, Math.min(x + PET_W, s.x + s.columns) - Math.max(x, s.x))
    }
  }

  return most
}
const isStanding = (world: World, x: number, y: number) => footing(world, x, y) >= 1.5

type Spot = { x: number; y: number }
export const spots = (world: World): Spot[] => {
  const found: Spot[] = []
  const add = (x: number, top: number) => {
    const y = top - PET_H
    if (fits(world, x, y) && isStanding(world, x, y)) found.push({ x, y })
  }
  for (let x = 0; x + PET_W <= world.columns; x += 3) add(x, world.rows)
  for (const s of world.solids) {
    const last = s.x + s.columns - PET_W
    for (const x of [s.x, s.x + s.columns / 2 - PET_W / 2, last]) add(x, s.y)
  }

  return found
}

const nearest = (world: World, x: number, y: number) => {
  let best: Spot | null = null
  let least = Infinity
  for (const spot of spots(world)) {
    const far = Math.hypot(spot.x - x, (spot.y - y) * 2)
    if (far < least) {
      best = spot
      least = far
    }
  }

  return best
}

const enter = (pet: Pet, mode: Mode, lasts = Infinity) => {
  pet.mode = mode
  pet.modeFor = 0
  pet.modeEnds = lasts
  pet.vy = 0
  pet.hop = null
}
const rest = (pet: Pet) => enter(pet, 'idle', between(pet, 1.5, 5))
const say = (pet: Pet, lines: readonly string[]) => {
  pet.line = pick(pet, lines)
  pet.lineEnds = pet.clock + LINE_FOR
  pet.nextLine = pet.clock + between(pet, 120, 300)
}

export const newPet = (world: World, random: () => number = Math.random): Pet => {
  const pet: Pet = {
    x: 0, y: 0, mode: 'idle', dir: -1, clock: 0, modeFor: 0, modeEnds: 2,
    quietFor: 0, nextLine: 0, line: '', lineEnds: 0, vy: 0, wasThrown: false,
    isHidden: false, retryAt: 0, hop: null, grab: null,
    squish: { by: 0, speed: 0, until: 0 }, mouse: null,
    chase: { next: 0, ends: 0, nextLeap: 0 }, random,
  }
  pet.nextLine = between(pet, 40, 120)
  const home = nearest(world, world.columns - PET_W, world.rows - PET_H)
  if (home) Object.assign(pet, home)
  else pet.isHidden = true

  return pet
}

// Text arrived where he is: move out of the way at once, or hide.
export const makeRoom = (pet: Pet, world: World) => {
  if (pet.grab?.isDrag) return
  if (!pet.isHidden && fits(world, pet.x, pet.y)) return
  if (pet.isHidden && pet.clock < pet.retryAt) return
  const spot = nearest(world, pet.x, pet.y)
  pet.isHidden = spot === null
  pet.retryAt = pet.clock + 0.5
  if (!spot) return
  pet.x = spot.x
  pet.y = spot.y
  if (pet.mode !== 'nap') rest(pet)
}

// The jump to a spot, if nothing is in its way.
const arc = (pet: Pet, world: World, to: Spot) => {
  const high = 1 + Math.max(0, pet.y - to.y) * 0.35 + Math.abs(to.x - pet.x) * 0.04
  const hop = {
    x0: pet.x, y0: pet.y, x1: to.x, y1: to.y, high,
    time: 0.4 + Math.hypot(to.x - pet.x, (to.y - pet.y) * 2) * 0.018,
  }
  for (let i = 1; i <= 24; i += 1) {
    const at = along(hop, i / 24)
    if (!fits(world, at.x, at.y)) return null
  }

  return hop
}
const leap = (pet: Pet, hop: NonNullable<Pet['hop']>) => {
  enter(pet, 'hop', hop.time)
  pet.hop = hop
  if (hop.x1 !== hop.x0) pet.dir = hop.x1 > hop.x0 ? 1 : -1
}

const planHop = (pet: Pet, world: World) => {
  const reach = spots(world).filter(s => {
    const dx = Math.abs(s.x - pet.x)

    return dx > 1 && dx < 34 && Math.abs(s.y - pet.y) < 11
  })
  // Other ledges are more fun than another bit of the same one.
  const others = reach.filter(s => Math.abs(s.y - pet.y) > 0.3)
  for (let tries = 0; tries < 8 && reach.length > 0; tries += 1) {
    const to = pick(pet, others.length > 0 && tries < 6 ? others : reach)
    const hop = arc(pet, world, to)
    if (hop) return hop
  }

  return null
}
const along = (hop: NonNullable<Pet['hop']>, t: number) => ({
  x: hop.x0 + (hop.x1 - hop.x0) * t,
  y: hop.y0 + (hop.y1 - hop.y0) * t - 4 * hop.high * t * (1 - t),
})

const decide = (pet: Pet, world: World) => {
  if (pet.quietFor > NAP_AFTER) return enter(pet, 'nap')
  if (world.isStill) return rest(pet)
  const roll = pet.random()
  if (roll < 0.35) {
    const hop = planHop(pet, world)
    if (hop) return leap(pet, hop)
  }
  if (roll < 0.8) {
    if (pet.random() < 0.4) pet.dir = pet.dir === 1 ? -1 : 1

    return enter(pet, 'walk', between(pet, 1, 4))
  }

  return enter(pet, 'sit', between(pet, 5, 14))
}

const walk = (pet: Pet, world: World, dt: number) => {
  const x = pet.x + pet.dir * 4.5 * dt
  const isEdge = footing(world, x, pet.y) < PET_W * 0.55
  if (!isEdge && fits(world, x, pet.y)) {
    pet.x = x

    return
  }
  // At an edge he likes to sit and look out; at a wall he turns round.
  if (isEdge && pet.random() < 0.6) return enter(pet, 'sit', between(pet, 6, 15))
  pet.dir = pet.dir === 1 ? -1 : 1
  rest(pet)
}

// The mouse moved. He notices, even asleep.
export const see = (pet: Pet, x: number, y: number) => {
  if (!pet.mouse) pet.chase.next = pet.clock + between(pet, 20, 60)
  pet.mouse = { x, y, at: pet.clock }
  pet.quietFor = 0
  if (pet.mode === 'nap') rest(pet)
}
export const isChasing = (pet: Pet) => pet.mouse !== null && pet.clock < pet.chase.ends

const maybeChase = (pet: Pet, world: World) => {
  if (!pet.mouse || world.isStill || pet.clock < pet.chase.next) return
  // A mouse nobody is moving is no fun: wait until it stirs.
  if (pet.clock - pet.mouse.at > 5) return
  pet.chase.ends = pet.clock + CHASE_FOR
  pet.chase.next = pet.chase.ends + between(pet, ...CHASE_EVERY)
  pet.chase.nextLeap = 0
}

// After the mouse as near as the free ledges let him, never onto text.
const follow = (pet: Pet, world: World, dt: number) => {
  const { x: mx, y: my } = pet.mouse!
  const far = (s: Spot) => Math.hypot(s.x + PET_W / 2 - mx, (s.y + PET_H / 2 - my) * 2)
  const gap = mx - (pet.x + PET_W / 2)
  const by = Math.sign(gap) * Math.min(Math.abs(gap), CHASE_SPEED * dt)
  const canRun =
    Math.abs(gap) > 0.8 &&
    footing(world, pet.x + by, pet.y) >= PET_W * 0.55 &&
    fits(world, pet.x + by, pet.y)

  if (pet.clock >= pet.chase.nextLeap) {
    pet.chase.nextLeap = pet.clock + 0.5
    const here = far(pet)
    const closer = spots(world)
      .filter(s =>
        far(s) < here - 3 && Math.abs(s.x - pet.x) < 34 && Math.abs(s.y - pet.y) < 11 &&
        // Along the same ledge he runs, unless something is in the way.
        (!canRun || Math.abs(s.y - pet.y) > 0.3))
      .sort((a, b) => far(a) - far(b))
    for (const to of closer.slice(0, 8)) {
      const hop = arc(pet, world, to)
      if (hop) return leap(pet, hop)
    }
  }
  if (canRun) {
    if (pet.mode !== 'walk') enter(pet, 'walk')
    pet.dir = gap > 0 ? 1 : -1
    pet.x += by
  } else if (pet.mode !== 'idle') enter(pet, 'idle')
}

const fall = (pet: Pet, world: World, dt: number) => {
  pet.vy = Math.min(38, pet.vy + 55 * dt)
  const feet = pet.y + PET_H
  let ground = world.rows
  for (const s of world.solids) {
    const over = Math.min(pet.x + PET_W, s.x + s.columns) - Math.max(pet.x, s.x)
    if (over > EPS && s.y >= feet - EPS) ground = Math.min(ground, s.y)
  }
  const next = world.isStill ? ground : feet + pet.vy * dt
  pet.y = Math.min(next, ground) - PET_H
  if (next < ground) return
  // A sliver of a ledge under one toe is no place to stand.
  if (!isStanding(world, pet.x, pet.y)) {
    const spot = nearest(world, pet.x, pet.y)
    if (spot) Object.assign(pet, spot)
  }
  const wasThrown = pet.wasThrown
  pet.wasThrown = false
  rest(pet)
  if (wasThrown && pet.random() < 0.4) say(pet, LINES.landed)
}

const spring = (pet: Pet, dt: number) => {
  const s = pet.squish
  const isPressed = (pet.grab !== null && !pet.grab.isDrag) || pet.clock < s.until
  const to = isPressed ? 0.18 : 0
  for (let i = 0; i < 10; i += 1) {
    s.speed += (((to - s.by) * 800 - s.speed * 30) * dt) / 10
    s.by = Math.max(-0.08, Math.min(0.25, s.by + (s.speed * dt) / 10))
  }
  if (to === 0 && Math.abs(s.by) < 0.01 && Math.abs(s.speed) < 0.3) s.by = s.speed = 0
}

export const step = (pet: Pet, world: World, dt: number) => {
  pet.clock += dt
  spring(pet, dt)
  pet.modeFor += dt
  pet.quietFor = world.isWorking || pet.grab ? 0 : pet.quietFor + dt
  if (pet.mode === 'held') return
  makeRoom(pet, world)
  if (pet.isHidden) return
  // Pinned under a finger, he stays put.
  if (pet.grab && isStanding(world, pet.x, pet.y)) return

  if (pet.mode === 'nap') {
    if (world.isWorking) rest(pet)
  } else if (pet.mode === 'hop' && pet.hop) {
    const t = Math.min(1, pet.modeFor / pet.hop.time)
    const at = along(pet.hop, t)
    if (!fits(world, at.x, at.y)) return enter(pet, 'fall')
    pet.x = at.x
    pet.y = at.y
    if (t === 1) rest(pet)

    return
  } else if (pet.mode === 'fall') {
    return fall(pet, world, dt)
  }

  // Whatever he stood on scrolled away.
  if (!isStanding(world, pet.x, pet.y)) return enter(pet, 'fall')
  if (pet.mode !== 'nap') maybeChase(pet, world)
  if (isChasing(pet) && !world.isStill) {
    follow(pet, world, dt)
  } else if (pet.modeEnds === Infinity && (pet.mode === 'walk' || pet.mode === 'idle')) {
    // The chase is over.
    rest(pet)
  } else if (pet.mode === 'walk') walk(pet, world, dt)
  if (pet.modeFor >= pet.modeEnds) {
    if (pet.mode === 'idle') decide(pet, world)
    else rest(pet)
  }
  if (pet.mode !== 'nap' && pet.clock >= pet.nextLine) say(pet, LINES.idle)
}

export const press = (pet: Pet, x: number, y: number) => {
  const dx = x - pet.x
  const dy = y - pet.y
  if (pet.isHidden || dx < 0 || dy < 0 || dx > PET_W || dy > PET_H) return
  pet.grab = { dx, dy, x, y, isDrag: false }
  pet.squish.until = pet.clock + 0.1
  pet.line = ''
}
export const drag = (pet: Pet, world: World, x: number, y: number) => {
  const grab = pet.grab
  if (!grab) return
  if (!grab.isDrag) {
    if (Math.hypot(x - grab.x, (y - grab.y) * 2) < 0.8) return
    grab.isDrag = true
    pet.line = ''
    enter(pet, 'held')
  }
  pet.x = Math.max(0, Math.min(world.columns - PET_W, x - grab.dx))
  pet.y = Math.max(0, Math.min(world.rows - PET_H, y - grab.dy))
}
export const release = (pet: Pet, world: World) => {
  const grab = pet.grab
  if (!grab) return
  pet.grab = null
  pet.quietFor = 0
  if (!grab.isDrag) {
    if (pet.mode !== 'hop' && pet.mode !== 'fall') rest(pet)

    return
  }
  enter(pet, 'fall')
  pet.wasThrown = true
  // Let go on top of text: slip to the nearest clear air, then drop.
  if (!fits(world, pet.x, pet.y)) {
    for (let far = 0.5; far < 16; far += 0.5) {
      for (let i = 0; i < 16; i += 1) {
        const turn = (i / 16) * Math.PI * 2
        const nx = pet.x + Math.cos(turn) * far
        const ny = pet.y + (Math.sin(turn) * far) / 2
        if (fits(world, nx, ny)) {
          pet.x = nx
          pet.y = ny

          return
        }
      }
    }
    makeRoom(pet, world)
  }
}

export type Scene = {
  pet: { x: number; y: number; pose: Pose; squish: number; isRoomy: boolean } | null
  zzz: (Spot & { text: string }) | null
  bubble: (Spot & { text: string; width: number; tail: number }) | null
}
export const BUBBLE_H = 1.6
const TAIL_H = 0.5

// Which way his eyes go to be on the mouse, in eight directions.
const gaze = (pet: Pet): Pick<Pose, 'look' | 'tilt'> | null => {
  if (!pet.mouse) return null
  const dx = pet.mouse.x - (pet.x + PET_W / 2)
  const dy = (pet.mouse.y - (pet.y + 0.5)) * 2
  const far = Math.hypot(dx, dy)
  const way = (d: number) => (far < 1.2 || Math.abs(d) < far * 0.38 ? 0 : d > 0 ? 1 : -1)

  return { look: way(dx), tilt: way(dy) }
}

export const poseOf = (pet: Pet): Pose => {
  const pose = bodyOf(pet)

  return pet.mode === 'nap' ? pose : { ...pose, ...gaze(pet) }
}
const bodyOf = (pet: Pet): Pose => {
  const isBlink = pet.clock % 4.3 < 0.15
  const pose: Pose = { eyes: isBlink ? 'shut' : 'open', feet: 'stand', squash: 0, look: 0, tilt: 0 }
  switch (pet.mode) {
    case 'walk':
      return { ...pose, look: pet.dir, feet: Math.floor(pet.modeFor * 6) % 2 ? 'stepA' : 'stepB' }
    case 'sit':
      return { ...pose, look: pet.dir, feet: 'sit', squash: 1 }
    case 'hop':
      return { ...pose, look: pet.dir, feet: 'dangle' }
    case 'fall':
    case 'held':
      return { ...pose, eyes: 'wide', feet: 'dangle' }
    case 'nap':
      return { eyes: 'shut', feet: 'sit', squash: 2, look: 0, tilt: 0 }
    default:
      return pose
  }
}

export const sceneOf = (pet: Pet, world: World): Scene => {
  const scene: Scene = { pet: null, zzz: null, bubble: null }
  if (pet.isHidden) return scene
  const squish = world.isStill ? Math.max(0, pet.squish.by) : pet.squish.by
  scene.pet = { x: pet.x, y: pet.y, pose: poseOf(pet), squish: Math.round(squish * 100) / 100,
    // Beside text he flattens without spreading over it.
    isRoomy: isFree(world, pet.x - 0.8, pet.y, PET_W + 1.6, PET_H) }
  const right = pet.x + PET_W
  const middle = pet.x + PET_W / 2
  const firstFree = (w: number, h: number, places: Spot[]) =>
    places.find(p => isFree(world, p.x, p.y, w, h)) ?? null

  if (pet.line !== '' && pet.clock < pet.lineEnds && pet.mode !== 'held') {
    const width = pet.line.length + 2
    const y = pet.y - BUBBLE_H - TAIL_H
    const left = Math.max(0, Math.min(world.columns - width, middle - width / 2))
    const at = firstFree(width, BUBBLE_H + TAIL_H, [
      { x: left, y },
      { x: middle - width + 2, y },
      { x: middle - 2, y },
    ])
    if (at) scene.bubble = { ...at, text: pet.line, width, tail: middle - at.x - PET_W / 24 }
  }
  if (pet.mode === 'nap' && !scene.bubble) {
    const at = firstFree(3, 1, [
      { x: right - 1.5, y: pet.y - 0.7 },
      { x: right + 0.2, y: pet.y + 0.5 },
      { x: pet.x - 3.2, y: pet.y + 0.5 },
    ])
    const count = world.isStill ? 2 : Math.floor(pet.clock / 0.9) % 4
    if (at && count > 0) scene.zzz = { ...at, text: 'z'.repeat(count) }
  }

  return scene
}
