---
okf_version: "0.2"
---

# CityFix project wiki

> **This wiki is not evidence.** It points at things that live elsewhere. When a page disagrees with the code
> or with a run of the checks, they win and the page gets fixed.

An app to report what is broken in a city, and [the server](../../../AGENTS.md#the-three-parts) that it talks
to.

| Page | What it tells |
| --- | --- |
| [code-map.md](code-map.md) | Where things are: every file of the code with a line |
| [data-flow.md](data-flow.md) | How a report gets from the phone to the database and back, also without a network |
| [status.md](status.md) | What the last checks gave, and the known gaps |
| [log.md](log.md) | What changed, day by day |

The rules for changing the code are in [AGENTS.md](../../../AGENTS.md), the reasons in
[decisions](../../decisions.md), and what the app and the server say to each other in [the API](../../api.md).

## Rules for this wiki

1. Link, don't copy. Name the file or the function instead of pasting code or output.
2. The format is Google's Open Knowledge Format (OKF) 0.2. Every page starts with `type`, `title`, `sources`,
   `generated`, `verified` and `status`. Change `generated` when you rewrite a page. `status` is `draft` and
   `verified` empty until a human has checked the page. A source is a path, or a command in quotes.
3. After `stale_after` in [status.md](status.md), run its checks again before relying on it.

`dart tool/check.dart docs` checks all links and sources, and that the code map has every file.
