#!/usr/bin/env bash
# Thin wrapper: the canonical init lives in the dev-init skill so it ships with
# `npx skills add ... --skill dev-init`. This wrapper is for full-repo clones.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec bash "$here/../skills/dev-init/scripts/init.sh" "$@"
