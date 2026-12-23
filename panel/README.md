# panel

The phone and web panel (decisions 0035 and 0036). It connects to the world like the PC client does, and shows the game time, the speed and a card for each villager. You can send the village a command, read what it understood, and confirm or cancel it, and set the speed to normal, fast, or fast until the next morning. The map shows the island from above: tap a villager or a place to see more, and zoom with two fingers or the buttons. The Requests screen has what villagers ask for, with a badge for how many wait: say yes, no or "build it", which opens a filled-in GitHub issue for you to submit. A card also shows someone's age, partner and children, and stands out when they're ill or starving. The News screen has each day's news and the village's history, and the Families screen a family tree of everyone who ever lived there. The Knowledge screen has what they know and what they are learning, with a bar for how far they are: tap a skill to see what it makes possible. It also says how many key skills are missing until a new age begins, and the sign at the top has the age. The Powers screen has what you can do yourself, like gifts, blessings and healing: pick one, tap the map or choose who it's for, and the village's answer appears at the bottom. Gifts that still lie about are on the map, too. The Letters screen has what villagers wrote to you, the unread ones first, with a badge: tap one to read it, write one line back, or talk with whoever wrote it. "Talk" on a card opens a talk with that villager. The box at the bottom is for speaking then, their answer appears while it's being written, and a request of yours shows its plan with yes and no as ever. Graves are on the map. If you come back after a while, a "While you were away" card tells you in a few sentences what you missed, until you close it.

It's plain HTML, CSS and JavaScript modules, with no build step and no packages. Nothing comes from other sites, so it works on the Tailscale network alone.

## Run it against a dev world

In two terminals:

```sh
infra/run-server.sh --save-dir /tmp/dev-world --client-port 9000 --brain-url none
infra/panel-server.py --port 9001
```

Then open `http://<the machine>:9001/?port=9000`.

- **Which world:** the one on the same machine that serves the page, at port 8770 unless `?port=` says otherwise.
- **The panel's own port** is 8771 unless `--port` says otherwise. There's no login, so keep it on the Tailscale network.
- **When the world is away,** the panel tries again after 1, 2 and then every 5 seconds, and shows how the village last looked. It also connects again when nothing has arrived for 30 seconds, or when you come back to the page.
- **An open panel counts as someone watching,** as the PC client does, so the world runs at normal speed instead of idle.
- **There's no idle button:** the world goes idle by itself when every client is closed (decision 0016).

## Files

| File | What's in it |
| --- | --- |
| `index.html`, `style.css`, `icons.svg` | The page, its look and our own icons. The colors are variables at the top of `style.css`. |
| `messages.mjs` | The message envelope, the `hello` and the world's address |
| `last-seen.mjs` | The last tick you saw, kept in the browser for the recap |
| `connection.mjs` | The link: hello, waiting, trying again |
| `world.mjs` | What's known about the world, from the sim's messages |
| `controls.mjs` | Commands and the speed: what was asked for, and what the sim made of it |
| `map.mjs` | The map's maths: positions, zooming, what a tap hits and what its card says |
| `families.mjs` | Who is whose partner, parent and child: the card's family line and the family tree |
| `letters.mjs`, `talk.mjs` | The Letters screen, and a talk with one villager |
| `chronicle.mjs` | The News screen: the days' news and the history, newest first |
| `requests.mjs` | The request board: what a card says, which answers it takes, and the GitHub link (`REPO_URL`) |
| `powers/` | The artist's pictures of the powers, copied from `sim/client/look/ui/powers/`. A power without one has a star |
| `powers.mjs` | The powers: what one still needs, what it can be used on, and what came of it. The world lists them, so a new one shows up by itself |
| `updates.mjs` | The switch that stops updates of the real world. Only that world's `panel-server.py` answers it, so other panels don't show it |
| `format.mjs` | The sim's words, made ready to show |
| `view.mjs`, `map-view.mjs`, `requests-view.mjs`, `chronicle-view.mjs`, `families-view.mjs`, `powers-view.mjs`, `main.mjs` | Drawing the page, the map, the board, the news and the family tree, and putting it all together |

`make test-panel` tests everything except the last row, with Node 18 or later. The panel's `hello` has to equal the example in `tests/contracts/client/examples/hello_panel.json`, which the contract tests check against `schemas/`.
