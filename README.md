# My Skills

A collection of custom skills for Claude Code.

## What are Skills?

Skills are reusable prompts and workflows that extend Claude Code's capabilities. Each skill is defined in a `SKILL.md` file within its own directory.

## Directory Structure

- `claude-skills/` - Skills for Claude (claude.ai)
- `claude-code-skills/` - Skills for Claude Code

## Available Skills

### Claude Skills

| Skill | Description |
|-------|-------------|
| [travel-assistant](./claude-skills/travel-assistant/SKILL.md) | Travel assistant for searching flights and hotels |

### Claude Code Skills

| Skill | Description |
|-------|-------------|
| [adams-voice](./claude-code-skills/adams-voice/SKILL.md) | Write GitHub issues, PRs, comments, and Trac tickets in Adam's authentic voice |
| [claude-attribution](./claude-code-skills/claude-attribution/SKILL.md) | Fold anything Claude drafted on Adam's behalf into a collapsed, block quoted `<details>` whose `<summary>` is a varied byline naming the model, with an optional intro in his voice above it and no prose after it |
| [post-review-gate](./claude-code-skills/post-review-gate/SKILL.md) | Draft posts to a file, alert Adam, wait up to five minutes for edits, post, and keep a log of everything posted on his behalf; replies to bots post directly |
| [core-commit](./claude-code-skills/core-commit/SKILL.md) | Write WordPress core commit messages following official guidelines |
| [feature-manager](./claude-code-skills/feature-manager/SKILL.md) | Track the multi-PR features the user drives on GitHub: registry, stack status, cascade updates from trunk, CI, feedback triage, tracking issue upkeep, watch mode |
| [local-cleanup](./claude-code-skills/local-cleanup/SKILL.md) | Find and remove local developer leftovers (merged worktrees, idle node_modules, stale wp-env and Docker data, old Downloads, tool caches) with a read-only scan, a size report and per-category approval |
| [decision-cards](./claude-code-skills/decision-cards/SKILL.md) | Walk through the open decisions on the work in progress one at a time, in a one-keypress terminal UI: "X of Y" cards with the options and a recommended choice, arrow keys to move, Esc to cancel |
| [ci-fixer](./claude-code-skills/ci-fixer/SKILL.md) | Fix failing CI tests on PRs and monitor until all checks pass |
| [plugin-compat-scan](./claude-code-skills/plugin-compat-scan/SKILL.md) | Test the top WordPress.org plugins against an upcoming release on a throwaway Hetzner server, report plugins that newly fatal, and always delete the server |
| [pr-status-review](./claude-code-skills/pr-status-review/SKILL.md) | Review your open PRs in a status table (CI, mergeability, feedback) and suggest what to work on next; optionally sorts unanswered comments and failing CI checks with the Jev model |
| [waiting-on-me](./claude-code-skills/waiting-on-me/SKILL.md) | Find the open PRs, issues and Trac tickets where your feedback would help someone most (top 5, or any number), then work through them one at a time with context and a suggested reply; does not post automatically |
| [commit](./claude-code-skills/commit/SKILL.md) | Create atomic commits with clear, descriptive messages following WordPress core style |
| [web-performance-tuner](./claude-code-skills/web-performance-tuner/SKILL.md) | Diagnose and fix web performance issues with measurable validation |
| [sandburg](./claude-code-skills/sandburg/SKILL.md) | Run and check a local Node web project end to end with Sandburg (its own dev server in a browser tab, Playwright checks), without installing anything in the project or taking a port |
| [veloria](./claude-code-skills/veloria/SKILL.md) | Answer questions about code across the WordPress.org plugin and theme directory and core releases with Veloria's regex search: who hooks a filter, who calls a function, ranked by active installs, with patterns and checks that separate real use from mentions |
| [wp-admin-tester](./claude-code-skills/wp-admin-tester/SKILL.md) | Debug and test wp-admin flows locally: REST API, browser automation, PHP/JS log capture |
| [wp-cli](./claude-code-skills/wp-cli/SKILL.md) | Manage WordPress installations using WP-CLI commands |
| [worktrunk](./claude-code-skills/worktrunk/SKILL.md) | Manage git worktrees with Worktrunk (wt CLI): parallel agents, hooks, merge workflows |

## Installation

Use the included installer script to add skills to Claude Code or Claude Desktop.

### Quick Start

```bash
# List available skills
./install-skill.sh --list

# Install a skill to Claude Code (creates symlink)
./install-skill.sh travel-assistant

# Install to Claude Desktop (creates ZIP in ~/Downloads)
./install-skill.sh travel-assistant --target desktop

# Install to both
./install-skill.sh travel-assistant --target both
```

### Options

```bash
# Installation methods for Claude Code
./install-skill.sh travel-assistant --method symlink  # Default - links to repo
./install-skill.sh travel-assistant --method copy     # Copies files

# Install multiple skills with wildcard
./install-skill.sh "travel-*"

# Install all skills
./install-skill.sh --all

# Uninstall a skill
./install-skill.sh travel-assistant --uninstall

# Force overwrite without prompting
./install-skill.sh travel-assistant --force
```

### Claude Code Installation

Skills are installed to `~/.claude/skills/<skill-name>/`. The default symlink method keeps skills linked to the repository, so updates are automatic. Use `--method copy` if you prefer a standalone copy.

### Claude Desktop Installation

The script creates a ZIP file in `~/Downloads/` which you can upload via:
1. Open Claude Desktop
2. Go to Settings > Capabilities > Skills
3. Click "Upload skill"
4. Select the generated ZIP file

## Usage

Skills in this repository can be installed and used with Claude Code to provide specialized assistance for various tasks.

## Contributing

To add a new skill:
1. Create a new directory with the skill name
2. Add a `SKILL.md` file with the skill definition
3. Open a PR with your new skill
