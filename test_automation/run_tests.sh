#!/usr/bin/env bash
# Runs all of FeedTech's automatic tests without any input and saves the results (see README.md).
#   bash run_tests.sh [--device ID] [--tests all|unit|widget|integration] [--out FOLDER] [--package]
# The work is in run_tests.mjs, which run_tests.ps1 uses too, so both do exactly the same.

if ! command -v node >/dev/null; then
  echo 'Node.js 20 or newer is needed and was not found: https://nodejs.org' >&2
  exit 2
fi
exec node "$(dirname "$0")/run_tests.mjs" "$@"
