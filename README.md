# Claude pets

Clawd as a tiny pixel-art pet: one lives on the desktop (Windows or Mac), one in the Claude app's Code tab.

Fan art for personal use. Not made or endorsed by Anthropic.

## Download

On the Releases page: `Clawd-Mac.dmg` for a Mac and `Clawd-Windows.exe` for Windows. GitHub builds both again whenever the files here change.

- **Mac:** open the .dmg and drag Clawd into Applications. The app is not signed with an Apple developer account, so macOS blocks it the first time. If you trust it, open System Settings, Privacy & Security, and choose **Open Anyway**.
- **Windows:** open the .exe; there is nothing to install. It is not signed either, so Windows may show a warning.

Giving him tasks also needs Claude Code, installed and signed in.

## Desktop pet (`desktop-mouse`)

He walks on your windows, icons and taskbar. His eyes stay on the mouse, and now and then he chases it for 15 seconds. Switch the chasing off or on with **Follow my mouse** in his right-click menu, on Windows and Mac.

Right-click him and choose **Give me a task...** to have him do something on the PC. He hands it to Claude Code (`claude.exe`, signed in), so tasks count towards your Claude usage. It runs in auto mode: Claude's safety check decides on each step instead of asking you, and he is told to ask first before deleting, sending, buying or installing. New files go in `Documents\Clawd`.

`PixelPet.original.exe` is the original pet, whose source is not here. `MousePet.cs` runs it unchanged and adds the mouse behaviour; `Tasks.cs` adds the tasks.

Build it on Windows, with nothing to install:

```powershell
powershell -ExecutionPolicy Bypass -File desktop-mouse\build.ps1 -Test
```

Then open `desktop-mouse\out\PixelPet.exe`. Only one pet app runs at a time: right-click him and choose Quit first.

## Mac pet (`mac`)

A separate version written for the Mac. He walks on your windows and above the Dock, keeps his eyes on the mouse, chases it for 15 seconds now and then, can be picked up and thrown, and has **Give me a task...** in his right-click menu. Spawn up to seven friends, name and color them, and start a **1v1**: they shoot, build walls and climb crates until one is out. Grappling and freebuilding are only in the Windows pet.

To build it yourself, in Terminal on macOS 11 or later:

```bash
bash "<path to this folder>/mac/build.sh"
```

It builds him, tests him, and puts `Clawd.app` in the Applications folder inside your home folder. It needs Apple's free command line tools and tells you if they are missing. Tasks also need Claude Code installed and signed in, and new files go in the `Clawd` folder in your home folder.

## Claude Code plugin (`pixel-pet`)

A pet in the Code tab that watches and chases the mouse over the chat. With the desktop pet running, Claude can also ask him to open apps, sites and folders.

From a copy of this repository:

```powershell
claude plugin marketplace add "<full path to this folder>"
claude plugin install pixel-pet@my-pets
```

What he passes on: up to the first 400 characters of each message you type go to the desktop pet, through a folder on your own PC (`%LOCALAPPDATA%\PixelPet\link`).

Test it with `claude plugin test pixel-pet`. Two tests about passing notes to the desktop pet are known to fail on Windows.
