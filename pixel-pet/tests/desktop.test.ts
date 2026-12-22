import { expect, mock, test } from 'claude-code/testing'

const LINK = '/me/Local/PixelPet/link'
type On = Parameters<typeof mock.env>[0]

// A folder in memory, with the desktop pet at the other end when `answer` is given.
const desk = (on: On, options: { isIn: boolean; answer?: string; home?: string }) => {
  const files = new Map<string, string>()
  const seen: string[] = []
  const tools: string[] = []
  mock.env(on, options.home === '' ? {} : { LOCALAPPDATA: '\\me\\Local' })
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('tool.register', (_, e) => {
    tools.push(e.name)

    return { value: { tool: `mcp__pixel-pet__${e.name}` } }
  })
  on('prompt.submit', (_, e) => ({ text: e.text }))
  on('fs.exists', (_, e) => ({ value: e.path === LINK ? options.isIn : files.has(e.path) }))
  on('fs.write', (_, e) => {
    files.set(e.path, e.text)

    return { value: undefined }
  })
  on('fs.rename', (_, e) => {
    const text = files.get(e.from) ?? ''
    files.delete(e.from)
    seen.push(`${e.to.slice(LINK.length + 1)}=${text}`)
    const ask = /ask-(.+)\.txt$/.exec(e.to)
    if (ask && options.answer) files.set(`${LINK}/done-${ask[1]}.txt`, options.answer)
    else files.set(e.to, text)

    return { value: undefined }
  })
  on('fs.read', (_, e) => ({ value: files.get(e.path) ?? '' }))
  on('fs.remove', (_, e) => {
    files.delete(e.path)

    return { value: undefined }
  })

  return { files, seen, tools }
}
const START = { cwd: '/', surface: 'desktop', isInteractive: true } as const
const typed = (text: string) => ({ text, wait: false, origin: { kind: 'composer' } }) as const
const OPEN = { tool: 'mcp__pixel-pet__open', target: 'Chrome' } as const

test('what you type goes over to him, and the tool opens things', async ($, on) => {
  const clock = mock.clock(on)
  const { seen, files, tools } = desk(on, { isIn: true, answer: 'opened\nGoogle Chrome' })
  await $.session.start(START)
  expect(tools).toEqual(['open'])
  await $.prompt.submit(typed('open  chrome\nfor me'))
  expect(seen).toEqual(['say.txt=open chrome for me'])

  const going = $.tool.call(OPEN)
  await clock.settle?.()
  await clock.advance(1000)
  const ran = await going
  expect(ran.result).toBe("Clawd opened Google Chrome on the user's desktop.")
  expect(seen[1]).toMatch(/^ask-[a-z0-9-]+\.txt=Chrome\nopen chrome for me$/)
  expect([...files.keys()].some(name => /ask|done/.test(name))).toBe(false)
})

test('something he cannot find comes back with near names', async ($, on) => {
  const clock = mock.clock(on)
  desk(on, { isIn: true, answer: 'missing\nChromium, Chess' })
  await $.session.start(START)
  const going = $.tool.call(OPEN)
  await clock.advance(1000)
  expect(JSON.stringify(await going)).toContain('Chromium, Chess')
})

test('when he is not running it says so and leaves nothing behind', async ($, on) => {
  const clock = mock.clock(on)
  const { files, seen } = desk(on, { isIn: false })
  await $.session.start(START)
  await $.prompt.submit(typed('hello'))
  const going = $.tool.call(OPEN)
  await clock.advance(1000)
  expect(JSON.stringify(await going)).toContain('PixelPet.exe')
  expect(seen).toEqual([])
  expect(files.size).toBe(0)
})

test('when he crashed the note is taken back', async ($, on) => {
  const clock = mock.clock(on)
  const { files } = desk(on, { isIn: true })
  await $.session.start(START)
  const going = $.tool.call(OPEN)
  await clock.advance(6000)
  expect(JSON.stringify(await going)).toContain('PixelPet.exe')
  expect(files.size).toBe(0)
})

test('off Windows, in the cloud say, there is no tool and no note', async ($, on) => {
  mock.clock(on)
  const { seen, tools } = desk(on, { isIn: true, home: '' })
  await $.session.start(START)
  await $.prompt.submit(typed('hello'))
  expect(tools).toEqual([])
  expect(seen).toEqual([])
})
