#!/usr/bin/env bash
# Checks formatting and style. Fails on any warning.
set -euo pipefail
cd "$(dirname "$0")/.."
swift format lint --strict --recursive Sources
