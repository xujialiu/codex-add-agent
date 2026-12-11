#!/usr/bin/env bash
set -euo pipefail
umask 077

platform=Darwin
default_catalog=glm-5.3-flash.json
service_preflight() {
  launch_label="local.codex-model-router.$(printf '%s' "$codex_dir" | shasum -a 256 | cut -c 1-12)"
  launch_domain="gui/$(id -u)"
  launch_job="$launch_domain/$launch_label"
  launch_dir="$HOME/Library/LaunchAgents"
  launch_plist="$launch_dir/$launch_label.plist"
  if [[ -e $launch_plist || -L $launch_plist ]] || launchctl print "$launch_job" >/dev/null 2>&1; then
    fail "A LaunchAgent already exists for this Codex home. Review $launch_plist first."
  fi
}

service_install() {
  "$node_bin" --input-type=module - "$launch_label" "$node_bin" "$router_dir" <<'NODE'
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
const [Label, node, dir] = process.argv.slice(2);
const routerFile = join(dir, 'router.json');
const string = value => '<string>' + value.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;') + '</string>';
writeFileSync(join(dir, 'launch-agent.plist'), `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>${string(Label)}
  <key>ProgramArguments</key>
  <array>${[node, join(dir, 'router.mjs'), routerFile].map(string).join('')}</array>
  <key>WorkingDirectory</key>${string(dir)}
  <key>KeepAlive</key><true/>
  <key>StandardErrorPath</key>${string(join(dir, 'service-error.log'))}
</dict>
</plist>
`);
NODE
  plutil -lint "$router_dir/launch-agent.plist"
  mkdir -p "$launch_dir"
  (set -C; : > "$launch_plist") || fail "Review the existing LaunchAgent at $launch_plist."
  service_file_created=1
  cat "$router_dir/launch-agent.plist" > "$launch_plist"
  service_started=1
  launchctl bootstrap "$launch_domain" "$launch_plist"
}

service_rollback() {
  if (( service_started )) && launchctl print "$launch_job" >/dev/null 2>&1 &&
    ! launchctl bootout "$launch_job"; then
    printf 'Could not stop %s. The LaunchAgent and router files are still installed.\n' "$launch_job" >&2
    return 1
  fi
  if (( service_file_created )) && ! rm -f "$launch_plist"; then return 1; fi
  return 0
}

service_report() {
  printf 'Installed %s\nLaunchAgent plist %s\n' "$launch_job" "$launch_plist"
}

source "$(dirname -- "${BASH_SOURCE[0]}")/install-unix-common.sh"
