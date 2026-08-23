#!/bin/zsh
set -euo pipefail

script_dir=${0:A:h}
repo_dir=${script_dir:h}
cd "$repo_dir/proof"
python3 -m http.server 18765 --bind 127.0.0.1
