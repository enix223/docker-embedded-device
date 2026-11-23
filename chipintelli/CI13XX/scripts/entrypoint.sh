#!/usr/bin/env bash
#
# Container entrypoint: configure the ChipIntelli build environment, then run
# the requested command (defaults to an interactive bash in /sdk).
set -e

# The SDK links with -flto; GCC's LTO can open a large number of archives at
# once. Raise the descriptor limit where the container runtime allows it.
ulimit -n 65535 2>/dev/null || ulimit -n 8192 2>/dev/null || true

exec "$@"
