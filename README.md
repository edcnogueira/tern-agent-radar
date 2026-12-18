# tern-agent-radar

A [Tern](https://stencil.so/tern) plugin that shows every coding agent running in Tern, across sessions, in one pane: who is waiting for you, who is working, who just finished. Click an agent to jump to its pane.

![A Tern window with the radar on the right: one agent waiting for input, two working, one turn done unseen, one idle folded, each with its title; the widget in the bar below counts them and its card lists them with Jump buttons](docs/radar.png)

## Install

```sh
tern plugin install github.com/edcnogueira/tern-agent-radar
```

It has only a window half, so install it on the machine whose Tern windows you use. It needs a Tern with widget cards and their `widget_action` event; 0.9.60 has them.

## Use

| Action | What it does |
| --- | --- |
| **Agent Radar** (palette, `⌥⌘R`) | Opens the radar at the right edge of the tab, at the width you last gave it. When it is already open in another tab or session, it moves here; when it is here, it takes the focus |
| Click an agent | Switches to its session, takes it out of the deck if it was parked, focuses it. The radar moves along to the right edge of that tab, at the same width, so it stays in view |
| Click a count at the top | Shows only that group; click it again to show all |
| **Status** / **Session** at the bottom | Groups by state (default) or by session |
| **Jump to agent** (palette, `⌥⌘J`) | A picker of every agent, grouped like the radar, for the keyboard. An agent's title is part of its name, so typing a word of its task finds it. A waiting agent shows its question first; agents alike in folder and title get their branch or `session › tab` in the name too. It doesn't move the radar |
| **Agent Radar** widget | `N need you · N working · N done` in the widget bar while any agent runs; a click runs **Agent Radar**. Rest the pointer on it for a card of every agent with its state and a **Jump** button, which doesn't move the radar either. Place it once: **Edit widgets…** in the palette |
| Toast | `<project> needs you` when an agent starts waiting for input, unless its pane is focused. **Agent Radar: turn waiting toasts on or off** in the palette switches it |

## What the radar shows

Agents are grouped and ordered by who needs you:

| Group | Agents | Order |
| --- | --- | --- |
| Needs you | Waiting for input, as a card with the agent's question | Longest wait first |
| Working | Running a turn | Longest first |
| Done | Turn ended (done, or failed in red) and you haven't focused the pane since | Newest first |
| Idle (folded) | Idle agents you've seen, and exited ones | Newest first |

Each row has the project (the agent's folder name), its git branch, how long it has been in that state, the agent's title (what omp names the session: the task it is on) and where it is (`session › tab`, or `parked`). The first line of the agent's last message (omp agents; others have none) shows too when it asks you something or ended a turn, and in place of a title the agent doesn't have. A mark before the name tells the state: a ring while working, a check or a cross when a turn ended, a hollow dot when idle. The pane you're in is highlighted.

## Width

The radar keeps the width you give it. Drag its divider once: it has that width again when it follows you to another tab, when you reopen it, and when a pane beside it closes or moves away and leaves it the room. The width is a share of the tab's width, so it scales with the window.

## Limits

- **States come from Tern.** Working and waiting come from the progress the agent reports (OSC 9;4); an agent that reports none always looks idle. A failed turn shows as failed only when the agent reports it.
- **Remote hosts.** Agents on remote hosts attached to the window are listed and you can jump to them, but they show no branch (git runs on this machine), and the radar can't move into a remote host's tab, so it stays where it was.
- **A background window updates part of it late.** States change on the radar as soon as Tern reports them, in a background window too. Ages, branches, titles, messages and tab positions refresh every 1.5 s on the window's timer, which a window in the background runs late; they catch up when you bring it back.
- **Tern's own cards stay.** Tern already shows a card at the window's top right while an agent waits, and can post a system notification while it is in the background (Settings › Agents › Notifications); the toast adds the project and session. Turn the toast off if the card is enough.

## What it runs, reads and writes

- **Runs** nothing. Branches come from Tern's git engine (`cx.git`).
- **Reads and writes** only its own `kv.json` in the plugin data folder: what it remembers per agent (state, since when, whether you've seen the end of its turn) and the grouping, filter, toast and width settings.
- **Network:** none.

## Development

```sh
git clone https://github.com/edcnogueira/tern-agent-radar
cd tern-agent-radar
tern plugin link .          # load it from this checkout; saving reloads it
tern plugin types .         # tern.d.luau for luau-lsp (git-ignored)
luau tests/radar.test.luau  # tests for the model: states, ordering, rows
```

`radar.luau` holds the model and doesn't use `tern`, so its tests run under the plain [`luau`](https://luau.org) CLI. `view.luau` turns the model into canvas nodes styled by `radar.css`; `window.luau` wires it to Tern. [DESIGN.md](DESIGN.md) has the design and the API behaviors it relies on; the mockups are in [`design/`](design).

## License

[MIT](LICENSE)
