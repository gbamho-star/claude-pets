import type { Register } from 'claude-code'

import { leave, linkIn, OPEN, words } from './desktop'

// Columns the region runs past the float's reach. A surface that reports what
// is beneath always names that strip, so an empty report means "can't tell".
const OVERHANG = 4

// Who typed it: not a notification, another session or a timer.
const TYPED = new Set(['composer', 'bridge', 'sdk', 'unclassified'])
const PICKED_UP_WITHIN = 4000
const DONE_WITHIN = 25_000
const POLL = 150

// Set to false to hide Clawd inside the Claude app.
const SHOW_IN_APP: boolean = true

export const register: Register = on => {
  let isBroken = false
  let link: string | undefined
  let said = ''
  let asks = 0

  // The link to the desktop pet, on the person's own Windows PC alone.
  on('session.start', async ($, e, next) => {
    const home = await $.env.get('LOCALAPPDATA')
    link = home ? linkIn(home) : undefined
    if (link) await $.tool.register(OPEN)

    return next(e)
  })

  on('prompt.submit', async ($, e, next) => {
    if (link && !e.isMeta && !e.command && TYPED.has(e.origin.kind)) {
      said = words(e.text)
      try {
        // No folder: he isn't running.
        if (said && (await $.fs.exists(link))) await leave($, link, 'say', said)
      } catch (error) {
        $.ui.log(`pixel-pet: could not pass the prompt on: ${String(error)}`, { to: 'debug' })
      }
    }

    return next(e)
  })

  on('tool.run', { tool: 'mcp__pixel-pet__open' }, async ($, e) => {
    const { target } = e as unknown as { target?: unknown }
    if (typeof target !== 'string' || !words(target)) return { deny: 'Say what to open.' }
    if (!link || !(await $.fs.exists(link))) {
      return { deny: "Clawd isn't running on the desktop. Ask the user to start PixelPet.exe, then try again." }
    }

    const id = `${(await $.clock.now()).toString(36)}-${(asks += 1)}`
    const ask = `${link}/ask-${id}.txt`
    const done = `${link}/done-${id}.txt`
    await leave($, link, `ask-${id}`, `${target.replace(/\s+/g, ' ').trim()}\n${said}`)

    for (let waited = 0; waited < DONE_WITHIN; waited += POLL) {
      await $.clock.sleep(POLL)
      if (await $.fs.exists(done)) {
        const [how, detail = ''] = (await $.fs.read(done)).split('\n')
        await $.fs.remove(done)
        if (how === 'opened') return { result: `Clawd opened ${detail} on the user's desktop.` }
        if (how === 'failed') return { deny: `Clawd found it but Windows would not open it: ${detail}` }

        return {
          deny: `Nothing called "${target}" was found that Clawd can open.${detail ? ` Closest installed apps: ${detail}.` : ''}`,
        }
      }
      if (waited >= PICKED_UP_WITHIN && (await $.fs.exists(ask))) {
        await $.fs.remove(ask)

        return { deny: "Clawd isn't answering on the desktop. Ask the user to start PixelPet.exe, then try again." }
      }
    }

    return { deny: 'Clawd took the job but never reported back. Ask the user whether it opened.' }
  })

  on('ui.render', { component: 'BesidePrompt' }, ($, e, next) => {
    const { maxColumns, floatRows, floatColumns, isWorking } = e.props
    if (!SHOW_IN_APP || e.surface !== 'desktop' || isBroken || floatRows < 4 || floatColumns < 12) {
      return next(e)
    }
    const { Box, Client } = $.ui.resolve(e)

    return (
      <Box width={0}>
        <Box
          position="absolute"
          anchor="above"
          right={-maxColumns}
          width={floatColumns + OVERHANG}
          height={floatRows}
        >
          <Client
            key="pet"
            module="./pet.tsx"
            width="100%"
            height="100%"
            props={{ isWorking, gutter: maxColumns }}
          />
        </Box>
      </Box>
    )
  })

  // If he ever crashes he leaves quietly until the next session or reload.
  on('ui.fault', ($, e, next) => {
    isBroken = true
    $.ui.log(`pixel-pet stopped: ${e.reason}`, { to: 'debug' })

    return next(e)
  })
}
