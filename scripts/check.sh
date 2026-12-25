#!/bin/bash
# Everything a change to the app must pass: tests, release bundle, budgets. Stops at the first failure.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/test.sh
scripts/build-app.sh
scripts/measure.sh
