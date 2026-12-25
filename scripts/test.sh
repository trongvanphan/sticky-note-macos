#!/bin/bash
# Runs the tests. Arguments go to `swift test`, for example: scripts/test.sh --filter Markdown
exec "$(dirname "$0")/swift.sh" test "$@"
