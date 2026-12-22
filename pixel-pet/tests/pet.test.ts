import { expect, test } from 'claude-code/testing'

import {
  drag, isChasing, isFree, newPet, poseOf, press, release, sceneOf, see, step, CHASE_FOR,
  NAP_AFTER, BUBBLE_H,
} from '../hooks/brain'
import type { World } from '../hooks/brain'
import { PET_H, PET_W } from '../hooks/sprite'

const seeded = (seed: number) => () => {
  seed = (seed * 16807) % 2147483647

  return seed / 2147483647
}
const world = (extra: Partial<World> = {}): World => ({
  columns: 90,
  rows: 30,
  isWorking: false,
  isStill: false,
  solids: [
    { x: 0, y: 0, columns: 4, rows: 30 },
    { x: 10, y: 2, columns: 60, rows: 1 },
    { x: 10, y: 3, columns: 30, rows: 1 },
    { x: 10, y: 10, columns: 50, rows: 4 },
    { x: 30, y: 20, columns: 40, rows: 3 },
  ],
  ...extra,
})

test('left alone he roams, hops, sits, talks, and touches no text', () => {
  for (let seed = 1; seed <= 5; seed += 1) {
    const w = world()
    const pet = newPet(w, seeded(seed * 7919))
    const modes = new Set<string>()
    const heights = new Set<number>()
    let lines = 0
    let covered = 0
    let last = 0
    for (let i = 0; i < 20 * 1200; i += 1) {
      pet.quietFor = 0
      step(pet, w, 0.05)
      modes.add(pet.mode)
      if (pet.mode === 'sit') heights.add(Math.round(pet.y))
      if (pet.lineEnds !== last) {
        lines += 1
        last = pet.lineEnds
      }
      const scene = sceneOf(pet, w)
      if (!scene.pet || !isFree(w, scene.pet.x, scene.pet.y, PET_W, PET_H)) covered += 1
      const b = scene.bubble
      if (b && !isFree(w, b.x, b.y, b.width, BUBBLE_H)) covered += 1
    }
    expect(covered).toBe(0)
    for (const mode of ['idle', 'walk', 'hop', 'sit']) expect([...modes]).toContain(mode)
    expect(heights.size).toBeGreaterThan(1)
    expect(lines).toBeGreaterThan(3)
    expect(lines).toBeLessThan(12)
  }
})

test('a click squishes him in silence, a drag lifts him, letting go drops him on a ledge', () => {
  const w = world()
  const pet = newPet(w, seeded(5))
  press(pet, pet.x + 2, pet.y + 1)
  release(pet, w)
  let flat = 0
  for (let i = 0; i < 40; i += 1) {
    step(pet, w, 0.05)
    flat = Math.max(flat, sceneOf(pet, w).pet!.squish)
    expect(sceneOf(pet, w).bubble).toBe(null)
  }
  expect(flat).toBeGreaterThan(0.05)
  expect(flat).toBeLessThan(0.25)
  expect(sceneOf(pet, w).pet!.squish).toBe(0)

  press(pet, pet.x + 2, pet.y + 1)
  drag(pet, w, 47, 16)
  expect(pet.mode).toBe('held')
  release(pet, w)
  expect(pet.mode).toBe('fall')
  for (let i = 0; i < 60 && pet.mode === 'fall'; i += 1) step(pet, w, 0.05)
  expect(Math.abs(pet.y + PET_H - 20) < 0.01).toBe(true)
})

test('let go over text he slides clear of it', () => {
  const w = world()
  const pet = newPet(w, seeded(5))
  press(pet, pet.x + 2, pet.y + 1)
  drag(pet, w, 30, 12)
  release(pet, w)
  expect(isFree(w, pet.x, pet.y, PET_W, PET_H)).toBe(true)
})

test('he naps when it is quiet, and work or a click wakes him', () => {
  const w = world()
  const pet = newPet(w, seeded(9))
  for (let i = 0; i < (NAP_AFTER + 40) * 20; i += 1) step(pet, w, 0.05)
  expect(pet.mode).toBe('nap')
  step(pet, world({ isWorking: true }), 0.05)
  expect(pet.mode === 'nap').toBe(false)
})

test('with no clear air he hides, and comes back when there is some', () => {
  const pet = newPet(world(), seeded(3))
  const full = world({ solids: [{ x: 0, y: 0, columns: 90, rows: 30 }] })
  step(pet, full, 0.05)
  expect(sceneOf(pet, full).pet).toBe(null)
  for (let i = 0; i < 20; i += 1) step(pet, world(), 0.05)
  expect(sceneOf(pet, world()).pet !== null).toBe(true)
})

test('his eyes stay on the mouse, whatever he is doing', () => {
  const w = world()
  const pet = newPet(w, seeded(7))
  const ways: [number, number, number, number][] = [
    [-20, 0, -1, 0], [20, 0, 1, 0], [0, -10, 0, -1], [0, 10, 0, 1], [20, -10, 1, -1], [-20, 10, -1, 1],
  ]
  for (let i = 0; i < 20 * 60; i += 1) {
    step(pet, w, 0.05)
    const [dx, dy, look, tilt] = ways[i % ways.length]!
    see(pet, pet.x + PET_W / 2 + dx, pet.y + 0.5 + dy)
    const pose = poseOf(pet)
    expect([pose.look, pose.tilt]).toEqual([look, tilt])
  }
})

for (const seed of [1, 2, 3, 4, 5, 6]) {
  test(`now and then he follows the mouse for 15 seconds, off the text (${seed})`, () => {
    const w = world()
    const pet = newPet(w, seeded(seed * 7919))
    const lengths: number[] = []
    let covered = 0
    let began = 0
    let ended = 0
    let since = 0
    for (let i = 0; i < 20 * 600; i += 1) {
      // The mouse goes to a new place every four seconds.
      const at = Math.floor(i / 80)
      see(pet, 8 + ((at * 37) % 78), 4 + ((at * 11) % 24))
      const was = isChasing(pet)
      step(pet, w, 0.05)
      if (!isFree(w, pet.x, pet.y, PET_W, PET_H)) covered += 1
      if (!was && isChasing(pet)) since = pet.clock
      if (was && !isChasing(pet)) lengths.push(pet.clock - since)
      const gap = Math.abs(pet.mouse!.x - pet.x - PET_W / 2)
      if (isChasing(pet) && i % 80 === 0) began += gap
      if (isChasing(pet) && i % 80 === 79) ended += gap
    }
    expect(covered).toBe(0)
    // Ten minutes, about one every minute and a half.
    expect(lengths.length).toBeGreaterThan(3)
    expect(lengths.length).toBeLessThan(11)
    expect(lengths.every(s => Math.abs(s - CHASE_FOR) < 0.11)).toBe(true)
    expect(ended).toBeLessThan(began / 2)
  })
}

test('less motion asked for: he looks and does not chase; the mouse wakes him', () => {
  const still = world({ isStill: true })
  const pet = newPet(still, seeded(4))
  for (let i = 0; i < 20 * 300; i += 1) {
    see(pet, 20, 5)
    step(pet, still, 0.05)
    expect(isChasing(pet)).toBe(false)
  }
  for (let i = 0; i < (NAP_AFTER + 40) * 20; i += 1) step(pet, still, 0.05)
  expect(pet.mode).toBe('nap')
  see(pet, 21, 5)
  expect(pet.mode === 'nap').toBe(false)
})

const CELL = {
  plugin: 'pixel-pet',
  component: 'BesidePrompt',
  requestId: 'beside',
  props: { maxColumns: 12, floatRows: 30, floatColumns: 86, isWorking: false, view: {} },
} as const

test('on the desktop he is drawn, squished and dragged', async $ => {
  const ui = await $.ui.mount({ ...CELL, surface: 'desktop' })
  await ui.resize({ columns: 90, rows: 30 })
  await ui.setBeneath([
    { x: 0, y: 0, columns: 4, rows: 30, kind: 'interface' },
    { x: 10, y: 5, columns: 50, rows: 4, kind: 'conversation' },
  ])
  await ui.advance(100)
  const body = async () => {
    const box = await ui.find({ key: 'body', in: 'pet' })

    return box?.props as { left: number; top: number }
  }
  const at = await body()
  await ui.pointer({ type: 'down', x: at.left + 3, y: at.top + 1, button: 'left' })
  await ui.pointer({ type: 'up', x: at.left + 3, y: at.top + 1, button: 'left' })
  await ui.advance(100)
  expect(await ui.find({ key: 'bubble', in: 'pet' })).toBeUndefined()

  await ui.pointer({ type: 'down', x: at.left + 3, y: at.top + 1, button: 'left' })
  await ui.pointer({ type: 'move', x: 40, y: 15, button: 'left' })
  const held = await body()
  expect(held.top < 20).toBe(true)
  await ui.pointer({ type: 'up', x: 40, y: 15, button: 'left' })
  await ui.advance(3000)
  expect((await body()).top > held.top).toBe(true)

  // Text landing on him moves him before it is drawn over.
  await ui.setBeneath([{ x: 0, y: 0, columns: 90, rows: 30, kind: 'conversation' }])
  expect(await ui.find({ key: 'body', in: 'pet' })).toBeUndefined()
  await ui.unmount()
})

test('on the desktop his drawn eyes follow a hovering mouse', async $ => {
  const ui = await $.ui.mount({ ...CELL, surface: 'desktop' })
  await ui.resize({ columns: 90, rows: 30 })
  await ui.setBeneath([{ x: 0, y: 0, columns: 4, rows: 30, kind: 'interface' }])
  await ui.advance(200)
  const drawn = async () => JSON.stringify(await ui.find({ key: 'body', in: 'pet' }))
  await ui.pointer({ type: 'move', x: 5, y: 28 })
  const left = await drawn()
  await ui.pointer({ type: 'move', x: 89, y: 1 })
  expect((await drawn()) === left).toBe(false)
  await ui.pointer({ type: 'move', x: 5, y: 28 })
  expect(await drawn()).toBe(left)
  await ui.unmount()
})
