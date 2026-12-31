#!/bin/sh
# Save and stop the server; no process is left. stop.sh [--lan] [--name N]
here=$(dirname "$0"); tool=server.py
if [ "$1" = --lan ]; then tool=host.py; shift; fi
exec python3 "$here/$tool" stop "$@"
