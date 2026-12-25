#!/bin/bash
# Runs `swift <command> ...`, adding what a Mac without Xcode needs (ADR 0005).
set -euo pipefail
cd "$(dirname "$0")/.."
command="$1"; shift
flags=()
developer="$(xcode-select -p)"
if [[ "$developer" == */CommandLineTools ]]; then
  flags+=(--build-system native)
  if [[ "$command" == test ]]; then
    lib="$developer/Library/Developer"
    flags+=(-Xswiftc -F -Xswiftc "$lib/Frameworks" -Xlinker -F -Xlinker "$lib/Frameworks"
            -Xlinker -rpath -Xlinker "$lib/Frameworks" -Xlinker -rpath -Xlinker "$lib/usr/lib")
  fi
fi
exec swift "$command" ${flags[@]+"${flags[@]}"} "$@"
