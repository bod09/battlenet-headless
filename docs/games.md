# Games and addons

## Installing

Install from Battle.net as on Windows. It offers drive `D:`, which is the games folder, so each game ends up in a plain folder of its own on the server, for example `games/World of Warcraft`.

A download paused in Battle.net carries on after the container is updated.

## Bringing a game you already have

1. Copy the game's folder (from a Windows install, or from Wine or Lutris) into the games folder, and give it to the user in `PUID` and `PGID`.
2. In Battle.net, open the game's page and choose "Locate the game" under the install button. Point it at `D:\<folder>`.

Battle.net checks the files and downloads only what is missing.

## When a game starts

Battle.net closes when a game starts, to leave its memory to the game, and comes back when the game is closed. This is Battle.net's own "On game launch" setting, which this image sets to exit on the first start. Change it in Battle.net's settings if you prefer; the other choices work too.

A fullscreen game runs at the size of the stream (`RESOLUTION`, 1920x1080 unless set).

## Playing in the browser

- Fullscreen: Ctrl+Shift+F, or the side menu of the stream. In a window the browser shows "To show your cursor, press Esc" each time the game captures the mouse; in fullscreen it shows it once.
- Mouse look works by holding the mouse button, as on a desktop. The mouse is captured only while the game hides its cursor.
- Copy and paste between your computer and the session needs a Chromium based browser, which lets the page read the clipboard. Text only.

## Addons

Addons are plain folders in the games folder, for example `games/World of Warcraft/_forever_/Interface/AddOns`. Copy them in on the server and keep the owner at `PUID` and `PGID`.

### WowUp

[WowUp, CurseForge edition](https://github.com/WowUp/WowUp.CF) installs and updates addons for you. Set `WOWUP: "true"` and recreate the container. It is downloaded on the next start and opened from the Start menu or the desktop icon in the stream.

- Every World of Warcraft that Battle.net has installed shows up in it by itself. If WowUp was open while a game was installed, close and reopen it.
- The container keeps it current: it checks for a new release at start and every six hours, and updates once WowUp is closed.
- Its window opens at five sixths of the stream size and cannot be resized by dragging.
- Setting `WOWUP` back to `"false"` removes the icons and stops the updates.
