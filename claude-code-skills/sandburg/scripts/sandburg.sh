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
#   sandburg.sh last                  Print a digest of the newest run's result.json
#   sandburg.sh clean                 Delete stored runs and batches (keeps the caches)
#   sandburg.sh <command> [args...]   Any Sandburg command: run, batch, open, serve, snapshot, compare
#
# Paths (the project, --checks, --report) are resolved against the directory
# the script is called from. Results go to $SANDBURG_HOME/.sandburg/runs.
#
# Environment:
#   SANDBURG_HOME   Where Sandburg and its caches live (default ~/.sandburg)

set -euo pipefail

SANDBURG_HOME="${SANDBURG_HOME:-$HOME/.sandburg}"
MIN_NODE=24
CALLER_DIR="$PWD"

die() { echo "sandburg.sh: $1" >&2; exit 2; }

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

setup() {
	local spec="${1:-sandburg}"
	mkdir -p "$SANDBURG_HOME"
	cd "$SANDBURG_HOME"
	[ -f package.json ] || echo '{"name":"sandburg-home","private":true}' >package.json
	echo "sandburg.sh: installing $spec in $SANDBURG_HOME" >&2
	npm install --silent --no-fund --no-audit "$spec" >&2
	local pw
	pw="$(playwright_version)"
	npm install --silent --no-fund --no-audit "@playwright/test@$pw" "playwright-core@$pw" >&2
	npx playwright install chromium >&2
	echo "$pw" >.chromium-for-playwright
	echo "sandburg.sh: ready (sandburg $(node -p 'require("./node_modules/sandburg/package.json").version'), Playwright $pw)" >&2
}

is_ready() {
	[ -f "$SANDBURG_HOME/node_modules/sandburg/package.json" ] &&
		[ -d "$SANDBURG_HOME/node_modules/playwright-core" ] &&
		[ "$(cat "$SANDBURG_HOME/.chromium-for-playwright" 2>/dev/null)" = "$(playwright_version)" ]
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
const dir = process.argv[1];
const r = JSON.parse(require("fs").readFileSync(dir + "/result.json", "utf8"));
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

ensure_node

case "$1" in
	setup) setup; exit 0 ;;
	update) setup sandburg@latest; exit 0 ;;
	clean)
		rm -rf "$SANDBURG_HOME/.sandburg/runs" "$SANDBURG_HOME/.sandburg/batches"
		echo "sandburg.sh: removed stored runs and batches" >&2
		exit 0
		;;
	last)
		runs="$SANDBURG_HOME/.sandburg/runs"
		# shellcheck disable=SC2012
		latest="$(ls -t "$runs" 2>/dev/null | head -1)"
		[ -n "$latest" ] || die "no runs in $runs"
		exec node -e "$LAST_JS" "$runs/$latest"
		;;
esac

is_ready || setup

# Sandburg runs from its home, so make the caller's relative paths absolute:
# the first positional argument after the command (the project or directory)
# and the values of the options that take a path.
args=("$1")
shift
project_seen=false
while [ $# -gt 0 ]; do
	case "$1" in
		--checks | --report | --out | --cache | --store)
			[ $# -ge 2 ] || die "$1 needs a value"
			args+=("$1" "$(abspath "$2")")
			shift 2
			;;
		--runtime | --install-in | --checks-in | --parallel | --ready | --save-files | --reference | --host | --port)
			[ $# -ge 2 ] || die "$1 needs a value"
			args+=("$1" "$2")
			shift 2
			;;
		-*)
			args+=("$1")
			shift
			;;
		*)
			if [ "$project_seen" = false ]; then
				args+=("$(abspath "$1")")
				project_seen=true
			else
				args+=("$1")
			fi
			shift
			;;
	esac
done

cd "$SANDBURG_HOME"
exec npx --no-install sandburg "${args[@]}"
