#!/bin/bash

set -euo pipefail

provider="${1:-}"
session_id="${2:-}"
context_prompt="${3:-}"

cd "$HOME"

args=()
if [[ -n $provider ]]; then
  args+=(--agent "$provider")
fi

if [[ -n $session_id ]]; then
  args+=(--session "$session_id")
elif [[ -n $context_prompt ]]; then
  args+=(--prompt "$context_prompt")
fi

exec omarchy-agent "${args[@]}"
