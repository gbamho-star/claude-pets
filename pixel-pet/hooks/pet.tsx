import type { ClientModule, ClientSurface } from 'claude-code'

import {
  BUBBLE_H, drag, makeRoom, newPet, press, release, sceneOf, see, step,
} from './brain'
import type { Pet, World } from './brain'
import { PET_H, PET_W, petRects } from './sprite'
import type { Rect } from './sprite'

type Props = { isWorking: boolean; gutter: number }
// One mutable record per instance, which its timer and its drawings share; a
// new wrapper around it asks for a redraw.
type Live = { pet: Pet | null; props: Props; shown: string }
type State = { live: Live }

// Flatter and a little wider, his feet staying where they are. He never grows
// past his own height, so a stretch only makes him thinner.
const squished = (rects: readonly Rect[], by: number, isRoomy: boolean): readonly Rect[] => {
  if (by === 0) return rects
  const tall = 1 - Math.max(0, by)
  const wide = 1 + (isRoomy ? by : Math.min(0, by)) * 0.4
  const middle = PET_W / 2

  return rects.map(r => ({
    ...r,
    x: middle + (r.x - middle) * wide,
    y: PET_H - (PET_H - r.y) * tall,
    w: r.w * wide,
    h: r.h * tall,
  }))
}

const TICK = 50
const PAPER = '#fffdf4'
const INK = '#1d2b33'

const worldOf = (surface: ClientSurface<State>, props: Props): World => {
  const { columns, rows, beneath } = surface
  // Told nothing about the screen, keep to the empty gutter beside the chat.
  const solids =
    beneath.length > 0
      ? beneath
      : [{ x: 0, y: 0, columns: Math.max(0, columns - props.gutter), rows }]

  return {
    columns, rows, solids,
    isWorking: props.isWorking,
    isStill: surface.isMotionReduced,
  }
}

const Pet: ClientModule<Props, State> = (props, surface) => {
  const { Box, Text } = surface.elements
  const mine: Live = surface.state?.live ?? { pet: null, props, shown: '' }

  if (!surface.state) {
    const world = () => worldOf(surface, mine.props)
    const show = () => {
      if (!mine.pet) return
      const shown = JSON.stringify(sceneOf(mine.pet, world()))
      if (shown === mine.shown) return
      mine.shown = shown
      surface.setState({ live: mine })
    }
    surface.setState({ live: mine })
    surface.every(TICK, () => {
      if (surface.columns < PET_W || surface.rows < PET_H) return
      mine.pet ??= newPet(world())
      if (!surface.isWindowFocused && !mine.pet.grab) return
      step(mine.pet, world(), TICK / 1000)
      show()
    })
    surface.onPointer(e => {
      if (!mine.pet) return
      const x = e.fine?.x ?? e.x + 0.5
      const y = e.fine?.y ?? e.y + 0.5
      if (e.type === 'move' || e.type === 'down') see(mine.pet, x, y)
      if (e.type === 'down' && e.button === 'left') press(mine.pet, x, y)
      if (e.type === 'move') {
        // The button came up somewhere we never heard about.
        if (e.button === undefined) release(mine.pet, world())
        else drag(mine.pet, world(), x, y)
      }
      if (e.type === 'up') release(mine.pet, world())
      show()
    })
  }
  mine.props = props
  const pet = mine.pet
  if (!pet || surface.columns < PET_W || surface.rows < PET_H) return <Box />

  const world = worldOf(surface, props)
  makeRoom(pet, world)
  const scene = sceneOf(pet, world)

  // Each pixel box runs a hair wide, so no seams show between them.
  const pixels = (rects: readonly Rect[]) =>
    rects.map(r => (
      <Box
        position="absolute"
        left={r.x}
        top={r.y}
        width={r.w + 0.02}
        height={r.h + 0.01}
        backgroundColor={r.color}
      />
    ))
  const { bubble, zzz } = scene

  return (
    <Box width={surface.columns} height={surface.rows}>
      {scene.pet && (
        <Box key="body" position="absolute" left={scene.pet.x} top={scene.pet.y} width={PET_W} height={PET_H}>
          {pixels(squished(petRects(scene.pet.pose), scene.pet.squish, scene.pet.isRoomy))}
        </Box>
      )}
      {zzz && (
        <Box key="zzz" position="absolute" left={zzz.x} top={zzz.y} width={3} height={1}>
          <Text dimColor wrap="clip">{zzz.text}</Text>
        </Box>
      )}
      {bubble && (
        <Box key="bubble" position="absolute" left={bubble.x} top={bubble.y} width={bubble.width} height={BUBBLE_H + 0.5}>
          {pixels([
            { x: 0.5, y: 0, w: bubble.width - 1, h: BUBBLE_H, color: INK },
            { x: 0, y: 0.25, w: bubble.width, h: BUBBLE_H - 0.5, color: INK },
            { x: bubble.tail - 0.5, y: BUBBLE_H - 0.1, w: 1.5, h: 0.35, color: INK },
            { x: bubble.tail, y: BUBBLE_H + 0.2, w: 0.5, h: 0.25, color: INK },
            { x: 0.25, y: 0.125, w: bubble.width - 0.5, h: BUBBLE_H - 0.25, color: PAPER },
            { x: bubble.tail, y: BUBBLE_H - 0.2, w: 0.5, h: 0.35, color: PAPER },
          ])}
          <Box position="absolute" left={1} top={0.3} width={bubble.width - 1} height={1}>
            <Text color={INK} wrap="clip">{bubble.text}</Text>
          </Box>
        </Box>
      )}
    </Box>
  )
}

export default Pet
