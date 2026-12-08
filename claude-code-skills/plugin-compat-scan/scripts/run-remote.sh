#!/usr/bin/env bash
#
# Runs the plugin compatibility scan from a wordpress-develop PR on a remote Docker host,
# waits for it to finish, and copies the results back.
#
# Usage:
#   run-remote.sh <host-ip> [--pr=15382] [--count=1000] [--baseline=<ver>] [--candidate=<ver>]
#                 [--jobs=4] [--out=<local dir>] [--ref=<git ref>]
#
# Defaults: baseline is the current stable release and candidate is the newest beta/RC, both
# looked up from api.wordpress.org. The run happens in a tmux session named "scan" so it
# survives a dropped connection; rerunning this script against the same host resumes it.
#
# Progress lines ("PROGRESS ...") are printed every POLL_SECONDS so a caller can relay them.

set -euo pipefail

HOST="${1:?Usage: run-remote.sh <host-ip> [options]}"
shift

PR=15382
REF=""
COUNT=1000
BASELINE=""
CANDIDATE=""
JOBS=4
OUT=""
POLL_SECONDS="${POLL_SECONDS:-120}"
SSH_KEY="${SSH_KEY:-$HOME/.ssh/hetzner_plugin_compat}"

for arg in "$@"; do
	case "$arg" in
		--pr=*) PR="${arg#*=}" ;;
		--ref=*) REF="${arg#*=}" ;;
		--count=*) COUNT="${arg#*=}" ;;
		--baseline=*) BASELINE="${arg#*=}" ;;
		--candidate=*) CANDIDATE="${arg#*=}" ;;
		--jobs=*) JOBS="${arg#*=}" ;;
		--out=*) OUT="${arg#*=}" ;;
		*) echo "Unknown option: $arg" >&2; exit 64 ;;
	esac
done

if [ -z "$BASELINE" ]; then
	BASELINE="$(curl -fsS https://api.wordpress.org/core/version-check/1.7/ | jq -r '.offers[0].version')"
fi
if [ -z "$CANDIDATE" ]; then
	CANDIDATE="$(curl -fsS 'https://api.wordpress.org/core/version-check/1.7/?channel=beta' | jq -r '.offers[0].version')"
fi
OUT="${OUT:-$HOME/Downloads/plugin-compat-${BASELINE}-vs-${CANDIDATE}-top${COUNT}}"

SSH=( ssh -i "$SSH_KEY" -o StrictHostKeyChecking=accept-new
	-o UserKnownHostsFile="$HOME/.ssh/known_hosts_plugin_compat"
	-o ServerAliveInterval=30 -o ConnectTimeout=10 "root@$HOST" )

echo "Host:      $HOST"
echo "Code:      ${REF:-PR #$PR}"
echo "Plugins:   top $COUNT"
echo "Baseline:  $BASELINE"
echo "Candidate: $CANDIDATE"
echo "Jobs:      $JOBS"
echo "Results:   $OUT"

# Wait for SSH and cloud-init.
for _ in $(seq 1 60); do
	"${SSH[@]}" 'cloud-init status --wait > /dev/null 2>&1 || true; command -v docker jq git tmux > /dev/null' && break
	sleep 10
done

FETCH_REF="${REF:-pull/$PR/head}"

# Start the scan unless it is already running or finished.
"${SSH[@]}" bash -s -- "$FETCH_REF" "$COUNT" "$BASELINE" "$CANDIDATE" "$JOBS" <<'REMOTE'
set -euo pipefail
FETCH_REF="$1" COUNT="$2" BASELINE="$3" CANDIDATE="$4" JOBS="$5"
# test-plugins.sh runs its WP-CLI container as the calling user, and WP-CLI refuses to run as root,
# so the scan runs as an unprivileged user in the docker group.
id runner > /dev/null 2>&1 || useradd -m -G docker -s /bin/bash runner
if tmux has-session -t scan 2> /dev/null || [ -f /root/scan.exit ]; then
	echo "Scan already started; resuming the watch."
	exit 0
fi
if [ ! -d /home/runner/wpd ]; then
	su runner -c 'git init -q /home/runner/wpd && git -C /home/runner/wpd remote add origin https://github.com/WordPress/wordpress-develop.git'
fi
su runner -c "git -C /home/runner/wpd fetch -q --depth 1 origin '$FETCH_REF' && git -C /home/runner/wpd checkout -q FETCH_HEAD"
cat > /root/scan.sh <<SCAN
#!/usr/bin/env bash
su runner -c "cd /home/runner/wpd && tools/plugin-compatibility/test-all-plugins.sh --count=$COUNT --baseline=$BASELINE --wp-version=$CANDIDATE --jobs=$JOBS --out=/home/runner/results" > /root/scan.log 2>&1
echo \$? > /root/scan.exit
SCAN
chmod +x /root/scan.sh
tmux new-session -d -s scan /root/scan.sh
echo "Scan started."
REMOTE

# Watch it. Each <out>/<version>/part-N.tsv has one line per tested plugin: slug, version, PASS|FAIL|SKIPPED.
START=$(date +%s)
while true; do
	STATUS="$("${SSH[@]}" "
		if [ -f /root/scan.exit ]; then echo DONE \$(cat /root/scan.exit); exit; fi
		cat /home/runner/results/*/part-*.tsv 2> /dev/null | awk -F '\\t' 'NF { n++ } \$3 == \"FAIL\" { f++ } END { print \"RUNNING\", n + 0, f + 0 }'
	" 2> /dev/null || echo UNREACHABLE)"
	ELAPSED=$(( ( $(date +%s) - START ) / 60 ))
	case "$STATUS" in
		DONE*) echo "PROGRESS done after ${ELAPSED}m (exit ${STATUS#DONE })"; break ;;
		RUNNING*)
			read -r _ n f <<< "$STATUS"
			echo "PROGRESS ${ELAPSED}m: $n of $(( COUNT * 2 )) plugin runs recorded, $f failures so far (both versions)" ;;
		*) echo "PROGRESS ${ELAPSED}m: host unreachable, retrying" ;;
	esac
	sleep "$POLL_SECONDS"
done

# The results directory is written by code that ran plugin code, so treat the archive as untrusted:
# send only regular files, and refuse anything that is not a plain relative path before extracting.
mkdir -p "$OUT"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
ARCHIVE="$TMP_DIR/results.tgz"
"${SSH[@]}" 'cp /root/scan.log /home/runner/results/ 2> /dev/null; cd /home/runner && find results -path results/cache -prune -o -type f \( -name "*.tsv" -o -name "*.md" -o -name "*.txt" -o -name "*.log" \) -print0 | tar --null -T - -czf -' > "$ARCHIVE" || { echo "Could not fetch the results." >&2; exit 1; }
# Capture the listings first so a failed listing refuses instead of passing.
if ! LONG_LIST="$(tar -tvzf "$ARCHIVE")" || ! NAMES="$(tar -tzf "$ARCHIVE")"; then
	echo "Could not read $ARCHIVE." >&2
	exit 1
fi
if awk '$1 !~ /^[-d]/ { bad = 1 } END { exit !bad }' <<< "$LONG_LIST" \
	|| awk '/^\// || /(^|\/)\.\.(\/|$)/ { bad = 1 } END { exit !bad }' <<< "$NAMES"; then
	echo "Refusing to extract the results archive: it contains links, devices or unsafe paths." >&2
	exit 1
fi
tar -C "$OUT" -xzf "$ARCHIVE" --strip-components=1
echo "Results copied to $OUT"
[ -f "$OUT/report.md" ] && echo "Report: $OUT/report.md"
