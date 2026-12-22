# Claude pets

Clawd as a tiny pixel-art pet: one lives on the Windows desktop, one in the Claude app's Code tab.

Fan art for personal use. Not made or endorsed by Anthropic.

## Desktop pet (`desktop-mouse`)

He walks on your windows, icons and taskbar. His eyes stay on the mouse, and now and then he chases it for 15 seconds.

Right-click him and choose **Give me a task...** to have him do something on the PC. He hands it to Claude Code (`claude.exe`, signed in), so tasks count towards your Claude usage. It runs in auto mode: Claude's safety check decides on each step instead of asking you, and he is told to ask first before deleting, sending, buying or installing. New files go in `Documents\Clawd`.

`PixelPet.original.exe` is the original pet, whose source is not here. `MousePet.cs` runs it unchanged and adds the mouse behaviour; `Tasks.cs` adds the tasks.

Build it on Windows, with nothing to install:

```powershell
powershell -ExecutionPolicy Bypass -File desktop-mouse\build.ps1 -Test
```

Then open `desktop-mouse\out\PixelPet.exe`. Only one pet app runs at a time: right-click him and choose Quit first.

## Claude Code plugin (`pixel-pet`)

A pet in the Code tab that watches and chases the mouse over the chat. With the desktop pet running, Claude can also ask him to open apps, sites and folders.

From a copy of this repository:

```powershell
claude plugin marketplace add "<full path to this folder>"
claude plugin install pixel-pet@my-pets
```

What he passes on: up to the first 400 characters of each message you type go to the desktop pet, through a folder on your own PC (`%LOCALAPPDATA%\PixelPet\link`).

Test it with `claude plugin test pixel-pet`. Two tests about passing notes to the desktop pet are known to fail on Windows.
