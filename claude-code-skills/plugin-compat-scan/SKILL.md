---
name: plugin-compat-scan
description: Use when Adam asks to test WordPress.org plugins against an upcoming WordPress release (beta/RC) in the cloud - "run the plugin compat scan", "test the top 1000 plugins against the RC", "check plugins for new fatals before release". Spins up a Hetzner server, runs tools/plugin-compatibility/test-all-plugins.sh from wordpress-develop (PR #15382 until merged), reports regressions, publishes a secret gist, and always deletes the server.
---

# Plugin compatibility scan on Hetzner

Runs `tools/plugin-compatibility/test-all-plugins.sh` from wordpress-develop
([PR #15382](https://github.com/WordPress/wordpress-develop/pull/15382) until it merges) on a throwaway Hetzner
Cloud server. It compares the current release (baseline) with the newest beta/RC (candidate) and reports plugins
that pass on the baseline and fatal on the candidate.

Scripts live in this skill's `scripts/` directory (`~/.claude/skills/plugin-compat-scan/scripts/` once installed):

| Script | What it does |
| --- | --- |
| `hetzner-scan.sh [options]` | The whole thing: create the server with `hcloud`, scan, copy results, delete the server (also on failure or Ctrl-C). Env: `SERVER_TYPE` (default `cpx32`), `LOCATION` (default `hel1`), `KEEP_SERVER=1`. |
| `run-remote.sh <ip> [options]` | Scan on an existing server: clone the code, run in tmux, print `PROGRESS` lines every `POLL_SECONDS` (default 120), copy results back. Rerun against the same host to resume. |

Options for both: `--count=1000 --baseline=<ver> --candidate=<ver> --jobs=4 --pr=15382 | --ref=trunk --out=<dir>`.

## One-time setup

- SSH key `~/.ssh/hetzner_plugin_compat`, public half saved in the Hetzner "Default" project (id 17053028) as
  `plugin-compat-runner`.
- For `hetzner-scan.sh`: `brew install hcloud`, create an API token (console > Security > API tokens, read & write),
  then `hcloud context create plugin-compat`.

## Steps

1. **Versions.** Unless Adam names them: baseline = current stable, candidate = newest beta/RC
   (`run-remote.sh` looks both up from api.wordpress.org). State them before starting.
2. **Code.** Use `--pr=15382` while that PR is open; once merged
   (`gh pr view 15382 --repo WordPress/wordpress-develop --json state`), use `--ref=trunk`.
3. **Server.**
   - If `hcloud context list` shows an active context: run `hetzner-scan.sh` in the background with output to a
     `run.log` in the scratchpad; it creates, scans and deletes.
   - Otherwise use the Hetzner console in Chrome: Create server > Regular Performance CPX32 (CPX42 with `--jobs=8`
     for 5,000+ plugins) > Helsinki > Apps: Docker CE > SSH keys: select `plugin-compat-runner` > Cloud config
     installing jq, git, tmux, curl > name `plugin-compat-runner`. Then run `run-remote.sh <ip> ...` in the
     background with output to `run.log`.
4. **Progress.** Monitor `run.log` for `PROGRESS` lines (re-arm the monitor every 30 minutes). Adam wants periodic
   updates. When a failure appears, check whether it is new on the candidate, on the server under
   `/home/runner/results/`:
   `awk -F'\t' '$3=="FAIL"{print $1}' <candidate>/part-*.tsv | grep -vxF -f <(awk -F'\t' '$3=="FAIL"{print $1}' <baseline>/part-*.tsv)`.
   If the first PROGRESS lines show 0 passes for minutes, read `/home/runner/results/<ver>/part-1.log` - don't wait
   out the run.
5. **Results.** Copied to `~/Downloads/plugin-compat-<baseline>-vs-<candidate>-top<N>/`; `report.md` lists regressed
   (pass on baseline, fail on candidate) and fail-on-both. For each regression, pull the fatal from the TSV's 5th
   column. `run-remote.sh` passes on the scan's status: 1 means something regressed (a result, not a failed run),
   2 means the results are incomplete (also when the scan session died, e.g. after a reboot), 3 means the host was
   unreachable for `MAX_UNREACHABLE` polls in a row (default 15), and 65 means the host already ran a scan with
   different options - use a fresh server.
6. **Delete the server** (`hetzner-scan.sh` does it; in the console: server > Delete, type the name) and confirm the
   server list is empty. Do this even when the scan failed. Stopped servers still bill.
7. **Gist.** Write a summary (counts table, regressions with errors, fail-on-both table, how it ran, cost) using
   claude-attribution + post-review-gate, then `gh gist create` (secret) with the summary and both result TSVs.
   Log with `log-post.sh` and give Adam the link.

## Gotchas

- **Attach the SSH key in the console's "SSH keys" section.** Putting it only in cloud-config leaves root with an
  expired password, and SSH refuses non-interactive logins.
- **The scan must not run as root.** `test-plugins.sh` runs WP-CLI as the calling uid and WP-CLI refuses root, so
  every WordPress download fails and nothing is tested. `run-remote.sh` creates a `runner` user in the docker group.
- **Cost-optimized CX types often show "limited availability";** CPX works. CPX32 is about $0.06/h, billed per
  started hour.
- **The results archive is untrusted.** `run-remote.sh` sends only regular result files and refuses to extract an
  archive with links, devices, absolute or `..` paths. Keep that check if editing the fetch step.

## Reference run

2026-12-07: top 1,000, 7.1.5 vs 7.2-RC6, CPX32, 4 jobs - 69 minutes, about $0.12, 0 regressed, 9 fail on both:
https://gist.github.com/adamsilverstein/f281d7e3c622c97e417e404f3f9e53e4
