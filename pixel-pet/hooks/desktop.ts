// The desktop Clawd and the plugin pass notes through this folder: he makes it
// when he starts and takes it away when he quits.
export const linkIn = (localAppData: string) => `${localAppData.replaceAll('\\', '/')}/PixelPet/link`

export const OPEN = {
  name: 'open',
  title: 'Clawd opens it',
  description:
    "Opens something on the user's own Windows PC: Clawd, their desktop pet, runs over to it and opens it on their screen. " +
    'Use it whenever the user asks to open, launch, start or pull up an app, game, website, folder or file on their computer. ' +
    'For a website give the full https:// URL. For an app or game give its plain name, such as "Chrome", "Spotify" or "Fortnite". ' +
    'For a folder give "downloads", "documents", "desktop", "pictures", "music", "videos" or a full path; for a document or media file, its full path. ' +
    'It takes one thing per call, and cannot run commands, pass arguments, or start a program by its path. ' +
    'Do not use it for anything the user did not ask to have opened.',
  inputSchema: {
    type: 'object',
    properties: {
      target: { type: 'string', description: 'The app name, https:// URL, folder or file path to open' },
    },
    required: ['target'],
    additionalProperties: false,
  },
  isDeferred: false,
} as const

const oneLine = (text: string) => text.replace(/\s+/g, ' ').trim()
export const words = (text: string) => oneLine(text).slice(0, 400)

type Host = {
  fs: {
    write: (path: string, data: string) => Promise<void>
    rename: (from: string, to: string) => Promise<void>
  }
}

// Written aside and then named, so he never reads half a note.
export async function leave($: Host, folder: string, name: string, text: string) {
  await $.fs.write(`${folder}/${name}.new`, text)
  await $.fs.rename(`${folder}/${name}.new`, `${folder}/${name}.txt`)
}
