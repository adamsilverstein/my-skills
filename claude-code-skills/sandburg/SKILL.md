---
name: sandburg
description: "Use when a local Node web project (Vite, Next.js, SvelteKit, Nuxt, Astro, Angular, React Router, SolidStart, Express, a static site) needs to be run and checked end to end: 'test this app', 'does it still work', 'verify my change in the browser', 'smoke test this branch', 'run it in Sandburg', a worktree with no node_modules, a dev-server port that is already taken, several branches or generated apps to compare side by side. Not for WordPress, PHP or Gutenberg."
---

# Sandburg

[Sandburg](https://github.com/swissspidy/sandburg) starts a project's own dev script on a Node.js runtime inside a Chromium tab and checks it there with Playwright. One command installs, starts, renders and checks the app, then exits with a verdict. Nothing runs on a local port and nothing is installed in the project, so it works in a fresh worktree and beside other runs.

## When it fits

| Fits | Use something else |
|---|---|
| A project with a `dev` or `start` script, or an `index.html` | WordPress, PHP, Gutenberg: `wp-admin-tester`, `wp-playground` |
| "Does it start and render" after a change | A dev script that needs `git`, `python`, Docker or a native addon without a WebAssembly build |
| Scripted clicks, forms and routes against the running app | A site that is already running and only needs a look: a browser tool |
| Many apps or branches at once (`batch`) | Unit tests: the project's own test runner |

## The wrapper

Always go through the wrapper, never `npx sandburg` in the project:

```sh
bash ~/.claude/skills/sandburg/scripts/sandburg.sh <command> [args...]
```

It finds Node 24 through nvm (Sandburg needs 24 or later), installs Sandburg, its exact Playwright and Chromium into `~/.sandburg` on first use (`serve` needs only Sandburg), and runs from there. The project gets no dependency and no `.sandburg/` directory, and installs stay cached across projects. Relative paths resolve against the directory it is called from.

| Command | What it does |
|---|---|
| `run <project> [--checks file]` | Run one project and check it |
| `last [dir]` | Digest of the newest finished run: failure, failed checks, page errors, artifact paths. Pass the run's directory, or the `--out` directory, when the run used `--out` |
| `batch <dir> [--parallel n]` | Run every subdirectory or `.zip` of `<dir>`. A project's own `checks.spec.ts` (or a `.checks.spec.ts` beside a `.zip`) is picked up without `--checks` and runs on the host with the user's permissions: for projects the user did not write, add `--checks-in page` |
| `open <project>` | Show it in a visible Chromium tab and keep it open (run in the background) |
| `serve <project> [--port 0]` | Serve it for the user's own browser; no checks, no sandbox |
| `setup`, `update`, `clean` | Install or repair, move to the latest release, delete stored runs |

`<project>` is a directory, a `.zip` or `snapshot:<id>`. A workspace package's directory (`mono/apps/web`) runs inside its monorepo.

## Workflow

1. **Run with no checks file first.** The built-in checks fail the run on a server error or an uncaught error in the app, and record a screenshot, the accessibility tree and an axe scan.

   ```sh
   bash ~/.claude/skills/sandburg/scripts/sandburg.sh run .
   ```

2. **Read the exit code**, then the summary's `failure` line.

   | Exit | Meaning | Next |
   |---|---|---|
   | `0` | Passed | Done, or add checks for the behavior that changed |
   | `1` | The app ran, a blocking check failed | `last` for expected and received values |
   | `2` | The run did not reach the checks | The `failure` line names the class |
   | `3` | The wrapper could not start Sandburg (no Node 24, a failed install). No run, no summary | Read the `sandburg.sh:` line on stderr |
| `64` | Usage error, from the wrapper or Sandburg | Fix the command |

3. **Act on the failure class.**

   | Class | Means | Do |
   |---|---|---|
   | `app-bug` | The app is wrong and would fail anywhere. The message has the file and line (`compile-error`), the undeclared or missing package, or the failed checks | Fix the app, or the check if the check is wrong |
   | `runtime-unsupported` | The app needs something the in-browser runtime lacks | Do not retry. Tell the user and test another way |
   | `timeout` | A phase ran out of time, usually `ready` | Add `--ready '<selector>'` if the app shows a loading state first, or watch it with `open` |
   | `infra` | Sandburg or the network failed, already retried once | Run again. Not the app's fault |
   | `unknown` | Nothing matched, or the checks file did not load | `last`, then the run's `runtime.log` |

4. **Write checks for the behavior under test** and run again with `--checks`. Put a checks file that only verifies the current change in the scratchpad. Put it in the project only when the user wants it kept.

5. **Look at what rendered.** `last` prints the paths of `screenshot.png` and `a11y.yaml`. Read the screenshot before telling the user the app looks right.

6. **Report** the status, the checks that ran, and the failure class and message for anything that did not pass. A run with no checks file proves only that the app starts and renders without an uncaught error: say so.

## Writing checks

A checks file default-exports named functions. Each gets `app` (the app's Playwright `Frame`), `expect`, `appUrl(path)`, `page` and `signal`.

```ts
import type { Checks } from 'sandburg';

export default {
  'counter increments on click': async ({ app, expect }) => {
    const button = app.getByRole('button', { name: /count is/ });
    await button.click();
    await expect(button).toHaveText('count is 1');
  },
  'about page renders': async ({ app, expect, appUrl }) => {
    await app.goto(appUrl('/about'));
    await expect(app.getByRole('heading', { level: 1 })).toHaveText('About');
  },
} satisfies Checks;
```

- Every check is blocking. Checks run in file order against one running app: cookies, `localStorage` and the server's data carry over from one check to the next.
- Use role and label locators with web-first assertions. No fixed sleeps.
- Reach the app's own routes through the app: `app.goto(appUrl('/api/health'))` or `app.evaluate(() => fetch(...))`. A `fetch` from the checks file itself does not reach them.
- Checks written in this session run on the host (the default). For a checks file from anywhere else, add `--checks-in page`: it then runs inside the sandbox tab, cannot import anything, has no `:hover`, native `<select>` list, file chooser, screenshots or `page.route`, and a failing assertion waits its full 20 s.

## Common mistakes

- **Installing Sandburg in the project**, or running `npx sandburg` there. It adds three dev dependencies and a `.sandburg/` directory to the user's repository.
- **Looking for `result.json` in the project.** Results are in `~/.sandburg/.sandburg/runs/<runId>/`; the path the summary prints is relative to `~/.sandburg`. Use `last`.
- **Retrying a `runtime-unsupported` run.** It fails the same way every time.
- **Treating a blocked request as a failure.** A sandbox reaches the network through an allowlist. Blocked requests are reported by the non-blocking `network` check and listed by `last`; the run fails only if the app breaks without them.
- **Using `serve` to test.** It runs no checks and no sandbox. It is for the user to click through the app.
- **Judging speed from the first run.** A cold run installs the packages (Next.js can take a minute). The next run of the same or a similar project takes seconds.

More detail, when a case here does not cover it: the [checks](https://github.com/swissspidy/sandburg/blob/main/docs/guide/writing-checks.md), [CLI](https://github.com/swissspidy/sandburg/blob/main/docs/guide/cli.md) and [troubleshooting](https://github.com/swissspidy/sandburg/blob/main/docs/guide/troubleshooting.md) guides.
