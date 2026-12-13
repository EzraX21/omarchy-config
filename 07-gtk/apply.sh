#!/usr/bin/env bash
exec bash "$(cd "$(dirname "${BASH_SOURCE[0]}")/../lib" && pwd)/apply-tree.sh" \
    "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" "$@"
