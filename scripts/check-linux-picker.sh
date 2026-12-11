#!/usr/bin/env bash
# Exercise the interactive picker from the user's usual Codex launch directory.
set -euo pipefail
umask 077
codex=$(type -P codex)
tmp=$(mktemp -d)
mux=(tmux -S "$tmp/mux")
cleanup() {
  "${mux[@]}" kill-server 2>/dev/null || true
  rm -rf -- "$tmp"
}
trap cleanup EXIT
"${mux[@]}" new-session -d -x 170 -y 38 -s verify -c "$PWD" "$codex" --no-alt-screen
pane() { "${mux[@]}" capture-pane -p -t verify:0; }
wait_for() {
  for ((i=0; i<100; i++)); do
    if [[ $(pane) == *"$1"* ]]; then return 0; fi
    sleep .1
  done
  printf 'Timed out waiting for %s.\n' "$1" >&2
  return 1
}
wait_for 'OpenAI Codex'
for ((attempt=0; attempt<5; attempt++)); do
  "${mux[@]}" send-keys -t verify:0 -l '/model'
  sleep .4
  if ! pane | grep -Eq '^[[:space:]]*[›>] /model[[:space:]]*$'; then
    printf 'Codex did not show /model in its input. Check startup prompts in your launcher.\n' >&2
    exit 1
  fi
  "${mux[@]}" send-keys -t verify:0 Enter
  sleep 1
  view=$(pane)
  if [[ $view == *'Select Model and Effort'* || $view != *'disabled until startup completes'* ]]; then break; fi
done
wait_for 'Select Model and Effort'
if (( $# == 0 )); then set -- 'GLM 5.3 Flash' 'GLM 5.4'; fi
for model in "$@"; do
  for ((step=0; step<64; step++)); do
    rows=$(pane | sed -nE 's/^[[:space:]›]*[0-9]+\. ([^ ].*)/\1/p')
    if awk -v name="$model" 'index($0, name " ") == 1 { seen=1 } END { exit !seen }' <<< "$rows"; then break; fi
    "${mux[@]}" send-keys -t verify:0 Down
    sleep .1
  done
  (( step < 64 )) || { printf 'Missing in /model: %s\n' "$model" >&2; exit 1; }
  printf 'Visible in /model: %s\n' "$model"
done
