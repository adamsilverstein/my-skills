#!/bin/bash
# sandburg.sh - Run Sandburg on a local project without touching the project.
#
# Sandburg, the Playwright it drives and its caches live in one shared home
# (SANDBURG_HOME, default ~/.sandburg), so a project gets no new dependency and
# no .sandburg/ directory, and installs stay warm across projects.
#
# Usage:
#   sandburg.sh setup                 Install or repair Sandburg, Playwright and Chromium
#   sandburg.sh update                Move to the latest Sandburg release
#   sandburg.sh last [dir]            Print a digest of the newest finished run, in the
#                                     default runs directory or in dir (a run or an --out)
#   sandburg.sh clean                 Delete stored runs and batches (keeps the caches)
#   sandburg.sh <command> [args...]   Any Sandburg command: run, batch, open, serve, snapshot, compare
#
# Paths (the project, --checks, --report, --out) are resolved against the
# directory the script is called from. Results go to $SANDBURG_HOME/.sandburg/runs.
#
# Exit codes: Sandburg's own (0 passed, 1 a check failed, 2 the run did not
# reach the checks), plus 64 for a usage error and 3 when the wrapper could not
# start Sandburg (no Node 24, a failed install). Both print a "sandburg.sh:"
# line on stderr and write no result.
#
# Environment:
#   SANDBURG_HOME   Where Sandburg, its Chromium and caches live (default ~/.sandburg)

set -euo pipefail

MIN_NODE=24
CALLER_DIR="$PWD"
SANDBURG_HOME="${SANDBURG_HOME:-$HOME/.sandburg}"
# The script changes into the home, so a relative home must be made absolute first.
case "$SANDBURG_HOME" in /*) ;; *) SANDBURG_HOME="$CALLER_DIR/$SANDBURG_HOME" ;; esac
# Keep Chromium in the home too, for both the install and every launch.
export PLAYWRIGHT_BROWSERS_PATH="$SANDBURG_HOME/browsers"

die() { echo "sandburg.sh: $1" >&2; exit 3; }
usage_error() { echo "sandburg.sh: $1" >&2; exit 64; }

node_major() { node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0; }

# Sandburg needs Node 24 or later. The shell's default may be older, so look for
# one in nvm before giving up.
ensure_node() {
	[ "$(node_major)" -ge "$MIN_NODE" ] && return 0
	local nvm_sh="${NVM_DIR:-$HOME/.nvm}/nvm.sh"
	if [ -s "$nvm_sh" ]; then
		set +eu
		# shellcheck disable=SC1090
		. "$nvm_sh" >/dev/null 2>&1
		nvm use "$MIN_NODE" >/dev/null 2>&1 || nvm use node >/dev/null 2>&1
		set -eu
	fi
	[ "$(node_major)" -ge "$MIN_NODE" ] ||
		die "Node $MIN_NODE or later is required (found $(node -v 2>/dev/null || echo none)). Install one: nvm install $MIN_NODE"
}

# The Playwright version is the exact one Sandburg names as its peer dependency.
playwright_version() {
	node -p 'require(process.argv[1]).peerDependencies["playwright-core"]' \
		"$SANDBURG_HOME/node_modules/sandburg/package.json"
}

# Sandburg alone, enough for `serve`, which drives no browser.
install_sandburg() {
	local spec="${1:-sandburg}"
	mkdir -p "$SANDBURG_HOME"
	(
		cd "$SANDBURG_HOME"
		[ -f package.json ] || echo '{"name":"sandburg-home","private":true}' >package.json
		echo "sandburg.sh: installing $spec in $SANDBURG_HOME" >&2
		npm install --silent --no-fund --no-audit "$spec" >&2
	) || die "could not install $spec"
}

setup() {
	install_sandburg "${1:-sandburg}"
	cd "$SANDBURG_HOME"
	local pw
	pw="$(playwright_version)"
	npm install --silent --no-fund --no-audit "@playwright/test@$pw" "playwright-core@$pw" >&2
	npx playwright install chromium >&2
	echo "$pw" >.chromium-for-playwright
	echo "sandburg.sh: ready (sandburg $(node -p 'require("./node_modules/sandburg/package.json").version'), Playwright $pw)" >&2
}

has_sandburg() { [ -f "$SANDBURG_HOME/node_modules/sandburg/package.json" ]; }

# The marker alone is not enough: the browser itself may have been deleted since.
chromium_present() {
	local exe
	exe="$(cd "$SANDBURG_HOME" && node -p 'require("playwright-core").chromium.executablePath()' 2>/dev/null)" &&
		[ -n "$exe" ] && [ -e "$exe" ]
}

is_ready() {
	has_sandburg &&
		[ -d "$SANDBURG_HOME/node_modules/playwright-core" ] &&
		[ "$(cat "$SANDBURG_HOME/.chromium-for-playwright" 2>/dev/null)" = "$(playwright_version)" ] &&
		chromium_present
}

abspath() {
	case "$1" in
		/* | snapshot:*) printf '%s' "$1" ;;
		*) printf '%s' "$CALLER_DIR/$1" ;;
	esac
}

# Digest of one run's result.json: what an agent needs to act on a failure,
# without the full console and network logs.
LAST_JS='
const fs = require("fs");
const path = require("path");
// A run directory, or a directory of runs: take its newest finished run. A run
// still in progress (such as an open window) has no result.json yet.
const readResult = (d) => {
	try { return JSON.parse(fs.readFileSync(path.join(d, "result.json"), "utf8")); } catch { return null; }
};
let dir = process.argv[1];
let r = readResult(dir);
if (!r) {
	const runs = fs.readdirSync(dir, { withFileTypes: true }).filter((e) => e.isDirectory())
		.map((e) => path.join(dir, e.name))
		.sort((a, b) => fs.statSync(b).mtimeMs - fs.statSync(a).mtimeMs);
	dir = runs.find((d) => (r = readResult(d)));
	if (!dir) {
		console.error("sandburg.sh: no finished run in " + process.argv[1]);
		process.exit(3);
	}
}
const out = {
	status: r.status,
	project: r.project && r.project.path,
	framework: r.project && r.project.framework,
	failure: r.failure,
	checksNotPassed: (r.checks || []).filter((c) => c.status !== "passed")
		.map(({ name, status, blocking, message }) => ({ name, status, blocking, message })),
	pageErrors: r.pageErrors,
	networkFailed: r.network && r.network.failed,
	networkBlocked: r.network && r.network.blocked,
	snapshot: r.project && r.project.snapshotId && r.project.snapshotId.slice(0, 12),
	runDir: dir,
	artifacts: r.artifacts,
};
console.log(JSON.stringify(out, null, 2));
'

[ $# -ge 1 ] || { sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 64; }

# Neither of these runs Sandburg, so neither needs Node 24.
case "$1" in
	clean)
		rm -rf "$SANDBURG_HOME/.sandburg/runs" "$SANDBURG_HOME/.sandburg/batches"
		echo "sandburg.sh: removed stored runs and batches" >&2
		exit 0
		;;
	last)
		command -v node >/dev/null || die "last needs Node"
		target="$SANDBURG_HOME/.sandburg/runs"
		[ $# -ge 2 ] && target="$(abspath "$2")"
		[ -d "$target" ] || die "no runs in $target"
		exec node -e "$LAST_JS" "$target"
		;;
esac

ensure_node

case "$1" in
	setup) setup; exit 0 ;;
	update) setup sandburg@latest; exit 0 ;;
	serve) has_sandburg || install_sandburg ;;
	*) is_ready || setup ;;
esac

# Sandburg runs from its home, so make the caller's relative paths absolute:
# the first positional argument after the command (the project or directory)
# and the values of the options that take a path.
args=("$1")
shift
project_seen=false
positional() {
	if [ "$project_seen" = false ]; then
		args+=("$(abspath "$1")")
		project_seen=true
	else
		args+=("$1")
	fi
}
while [ $# -gt 0 ]; do
	case "$1" in
		--)
			# Everything after the terminator is positional, even with a leading dash.
			args+=("$1")
			shift
			while [ $# -gt 0 ]; do positional "$1"; shift; done
			;;
		--checks=* | --report=* | --out=* | --cache=* | --store=*)
			args+=("${1%%=*}=$(abspath "${1#*=}")")
			shift
			;;
		--checks | --report | --out | --cache | --store)
			[ $# -ge 2 ] || usage_error "$1 needs a value"
			args+=("$1" "$(abspath "$2")")
			shift 2
			;;
		--runtime | --install-in | --checks-in | --parallel | --ready | --save-files | --reference | --host | --port)
			[ $# -ge 2 ] || usage_error "$1 needs a value"
			args+=("$1" "$2")
			shift 2
			;;
		-*)
			args+=("$1")
			shift
			;;
		*)
			positional "$1"
			shift
			;;
	esac
done

cd "$SANDBURG_HOME"
exec npx --no-install sandburg "${args[@]}"
