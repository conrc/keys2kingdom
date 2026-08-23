#!/bin/zsh
set -euo pipefail

script_dir=${0:A:h}
repo_dir=${script_dir:h}
install_dir="$HOME/Library/Application Support/Keys2Kingdom"
host_manifest_dir="$HOME/Library/Application Support/Google/Chrome/NativeMessagingHosts"
extension_id="gfongbgapmkmeffkdbfjfpchabmhdfaj"
profile_path=${1:-}

if [[ -z "$profile_path" ]]; then
  print -r -- "usage: ./scripts/install.sh <profile.json>"
  exit 2
fi

swift build --package-path "$repo_dir" -c release

mkdir -p "$install_dir/bin" "$install_dir/extension" "$host_manifest_dir"
install -m 700 "$repo_dir/.build/release/k2k" "$install_dir/bin/k2k"
install -m 600 "$repo_dir/extension/service-worker.js" "$install_dir/extension/service-worker.js"
install -m 600 "$repo_dir/extension/content.js" "$install_dir/extension/content.js"
"$install_dir/bin/k2k" install-profile "$profile_path"

host_path="$install_dir/bin/k2k"
manifest_path="$host_manifest_dir/com.keys2kingdom.host.json"
{
  print -r -- '{'
  print -r -- '  "name": "com.keys2kingdom.host",'
  print -r -- '  "description": "Keys2Kingdom local Keychain helper",'
  print -r -- "  \"path\": \"$host_path\","
  print -r -- '  "type": "stdio",'
  print -r -- '  "allowed_origins": ['
  print -r -- "    \"chrome-extension://$extension_id/\""
  print -r -- '  ]'
  print -r -- '}'
} > "$manifest_path"
chmod 600 "$manifest_path"

print -r -- "installed=true"
print -r -- "extension_folder=$install_dir/extension"
