#!/bin/sh
set -eu

usage() {
  printf 'Usage: %s [sandbox-name]\n' "$0"
  printf 'Copy selected host Pi settings and add-ons to an existing sandbox (default: pi-dev).\n'
}

if [ "$#" -eq 1 ] && { [ "$1" = "-h" ] || [ "$1" = "--help" ]; }; then
  usage
  exit 0
fi
if [ "$#" -gt 1 ]; then
  usage >&2
  exit 2
fi

sandbox=${1:-pi-dev}
host_pi=${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}
guest_pi=$(sbx exec "$sandbox" -- sh -c '
  dir=${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}
  mkdir -p "$dir" && printf "%s" "$dir"
')

case "$guest_pi" in
  /*) ;;
  *) printf 'Could not determine the Pi agent directory in %s.\n' "$sandbox" >&2; exit 1 ;;
esac

for item in settings.json keybindings.json extensions skills; do
  [ -e "$host_pi/$item" ] || continue
  printf 'Copying %s to %s\n' "$item" "$sandbox"
  sbx cp "$host_pi/$item" "$sandbox:$guest_pi/"
done
