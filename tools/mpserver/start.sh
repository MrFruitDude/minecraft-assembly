#!/bin/sh
# Start the local multiplayer server and wait until it can be joined; prints port= and control=.
#   start.sh [--name N] [--seed S] [--mode survival|creative|adventure|spectator] [--port P] [--distance D] [-- COMMAND...]
# With a COMMAND the server lives only while it runs (MP_PORT, MP_CONTROL, MP_ARENA, MP_NAME are set for it).
# start.sh --lan ... opens a singleplayer world to LAN instead (host.py): prints port= and socket=.
here=$(dirname "$0"); tool=server.py
if [ "$1" = --lan ]; then tool=host.py; shift; fi
exec python3 "$here/$tool" start "$@"
