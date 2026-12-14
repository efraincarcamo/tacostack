#!/usr/bin/env bash
set -eu
bash "$(dirname "$0")/files/build-fixture.sh" ./shopapp
bash "$(dirname "$0")/files/add-bloat.sh" ./shopapp
