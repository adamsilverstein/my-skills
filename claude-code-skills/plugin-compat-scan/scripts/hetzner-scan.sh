#!/usr/bin/env bash
#
# One command: create a Hetzner Cloud server, run the plugin compatibility scan on it,
# copy the results to ~/Downloads, and delete the server (also on failure or Ctrl-C).
#
# Needs: hcloud CLI (brew install hcloud) with an active context or HCLOUD_TOKEN, and the
# SSH key ~/.ssh/hetzner_plugin_compat whose public half is saved in the Hetzner project as
# "plugin-compat-runner".
#
# Usage:
#   hetzner-scan.sh [run-remote.sh options]   e.g. --count=1000 --candidate=7.3-RC1 --jobs=4
#
# Environment:
#   SERVER_TYPE  default cpx32 (4 vCPU / 8 GB, about $0.06/h). Use cpx42 with --jobs=8 for big runs.
#   LOCATION     default hel1. Cost-optimized CX types are often unavailable; CPX works.
#   KEEP_SERVER  set to 1 to leave the server running after the scan.

set -euo pipefail

DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
SERVER_TYPE="${SERVER_TYPE:-cpx32}"
LOCATION="${LOCATION:-hel1}"
NAME="plugin-compat-$(date +%Y%m%d-%H%M%S)-$$"

command -v hcloud > /dev/null || { echo "Install hcloud: brew install hcloud" >&2; exit 1; }
hcloud server-type describe "$SERVER_TYPE" > /dev/null || { echo "hcloud is not authenticated (hcloud context create plugin-compat)" >&2; exit 1; }

cleanup() {
	if [ "${KEEP_SERVER:-0}" = "1" ]; then
		echo "KEEP_SERVER=1: leaving $NAME running. Delete it with: hcloud server delete $NAME"
		return
	fi
	if hcloud server describe "$NAME" > /dev/null 2>&1; then
		echo "Deleting server $NAME"
		hcloud server delete "$NAME" > /dev/null && echo "Server deleted." \
			|| echo "Could not delete $NAME. Delete it with: hcloud server delete $NAME" >&2
	fi
}
# Set before creating the server, so an interrupt during creation still deletes it.
trap cleanup EXIT

CLOUD_INIT="$(mktemp)"
cat > "$CLOUD_INIT" <<'YAML'
#cloud-config
packages:
  - jq
  - git
  - tmux
  - curl
YAML

hcloud server create \
	--name "$NAME" \
	--type "$SERVER_TYPE" \
	--location "$LOCATION" \
	--image docker-ce \
	--ssh-key plugin-compat-runner \
	--user-data-from-file "$CLOUD_INIT"
rm -f "$CLOUD_INIT"

IP="$(hcloud server ip "$NAME")"
ssh-keygen -R "$IP" -f "$HOME/.ssh/known_hosts_plugin_compat" > /dev/null 2>&1 || true

"$DIR/run-remote.sh" "$IP" "$@"
