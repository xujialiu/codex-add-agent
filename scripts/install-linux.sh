#!/usr/bin/env bash
set -euo pipefail
umask 077

platform=Linux
default_catalog=bigmodel.json
service_preflight() {
  systemctl --user show-environment >/dev/null ||
    fail 'Run the installer from a login session with a systemd user manager.'
  local suffix
  suffix=$(printf '%s' "$codex_dir" | sha256sum | cut -c 1-12)
  unit_name="codex-model-router-$suffix.service"
  unit_dir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
  unit_path="$unit_dir/$unit_name"
  local load_state
  load_state=$(systemctl --user show -p LoadState --value "$unit_name") ||
    [[ $load_state == not-found ]] || fail "Could not inspect $unit_name."
  [[ $load_state == not-found && ! -e $unit_path && ! -L $unit_path ]] ||
    fail "A user unit already exists for this Codex home. Review $unit_name before installing."
}

service_install() {
  "$node_bin" --input-type=module - "$node_bin" "$router_dir" <<'NODE'
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
const [node, dir] = process.argv.slice(2);
function unitArgument(path) {
  if (/[\x00-\x1f\x7f]/.test(path)) throw new Error('Control character in service path');
  return '"' + path.replaceAll('\\', '\\\\').replaceAll('"', '\\"').replaceAll('%', '%%') + '"';
}
// The ":" prefix disables systemd environment expansion in ExecStart arguments.
const command = [':' + node, join(dir, 'router.mjs'), join(dir, 'router.json')].map(unitArgument);
writeFileSync(join(dir, 'router.service'), [
  '[Unit]', 'Description=Codex model router',
  '', '[Service]', 'Type=simple', 'ExecStart=' + command.join(' '),
  'UMask=0077', 'Restart=on-failure', 'RestartSec=2',
  '', '[Install]', 'WantedBy=default.target', '',
].join('\n'));
NODE
  mkdir -p "$unit_dir"
  (set -C; : > "$unit_path") || fail "Review the existing user unit at $unit_path."
  service_file_created=1
  cat "$router_dir/router.service" > "$unit_path"
  systemctl --user daemon-reload
  service_started=1
  systemctl --user enable --now "$unit_name"
}

service_rollback() {
  if (( service_started )) && ! systemctl --user disable --now "$unit_name"; then
    printf 'Could not disable %s. Review the unit and router directory.\n' "$unit_name" >&2
    return 1
  fi
  if (( service_file_created )); then
    rm -f "$unit_path" && systemctl --user daemon-reload || return 1
  fi
  return 0
}

service_report() {
  printf 'Installed %s\nUser unit %s\n' "$unit_name" "$unit_path"
  printf 'If /model only shows GPT, see the shared daemon check in docs/linux.md.\n'
}

source "$(dirname -- "${BASH_SOURCE[0]}")/install-unix-common.sh"
