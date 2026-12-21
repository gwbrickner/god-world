# Playtesting on your PC

How Graeson tries the staging world from Windows. About 15 minutes. Nothing you do here touches the live world.

## Get the client

**The short way:** `play.cmd` gets the newest client, keeps it up to date and connects it. How to set it up once: [Playing from Windows](../infra/README.md#playing-from-windows).

**By hand:**

1. Open the repo's **Actions** tab, then **ci**, and click the newest run on `main` with a green tick.
2. At the bottom, under **Artifacts**, download **god-world-windows**. It's a zip with three files.
3. Unzip all three into one folder and run the `.exe`. Windows may warn about an unknown app: choose **More info → Run anyway**.

You need to be on the Tailscale network. The client connects to the staging world (`godworld-dev:8770`) by itself and remembers any other address you type.

## Controls

- **Fly:** WASD, with Q and E for down and up, and Shift to go faster. Right-drag to look around, and the wheel to zoom.
- **Inspect:** click a villager, and click anywhere else to close it.
- **Speed:** the buttons at the top left. "Normal" stops a fast-forward.
- **Command:** press Enter, type, and press Enter again. Nothing happens until you press **Confirm**. With a villager selected, it goes to them, otherwise to everyone.

## What to try, and what to look for

1. **Watch for a minute.** Do the villagers move around believably? Anything stuck, floating or inside a building?
2. **Inspect three villagers.** The panel should show their latest thought, recent memories, how they looked back on yesterday, and friends and rivals. Check:
   - Is it readable, and does it fit on your screen?
   - Do the memories and thoughts sound like *that* villager?
   - Is anything clearly made up (a harvest that doesn't exist, the wrong person being tired)?
3. **"everyone go to the well":** the plan should come back in about half a minute. Confirm it and watch them walk.
4. **Something odd:** "kill Tom" or "make it rain". It should say it can't, with a reason.
5. **Fast-forward "until morning",** then inspect someone. Do they have a new plan for the day, and a reflection on yesterday?

## Telling us what you saw

Comment on the pinned **Status** issue, or open an issue. A sentence is enough ("Mira's panel is too tall", "Tom keeps walking into the well"). Screenshots help. For anything about how the game *should* be, just say what you'd like, and lead turns it into a brief.
