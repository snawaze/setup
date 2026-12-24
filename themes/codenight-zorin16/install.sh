#!/bin/bash
exec python3 "$(dirname "$(readlink -f "$0")")/codenight.py" install "$@"
