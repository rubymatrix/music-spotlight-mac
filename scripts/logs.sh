#!/usr/bin/env bash
# Streams the app's log messages. Stop with Ctrl+C.
set -euo pipefail
exec /usr/bin/log stream --level debug --style compact --predicate 'subsystem == "dev.musiccontroller"'
