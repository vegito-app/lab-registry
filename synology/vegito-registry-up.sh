#!/bin/sh

set -eu

BASE="${VEGITO_REGISTRY_BASE:-/volume1/homes/admin/registry}"
DATA="${VEGITO_REGISTRY_DATA:-/volume1/registry}"
BIN="${VEGITO_REGISTRY_BIN:-/usr/local/bin/registry}"

RUNTIME="$BASE/.runtime"

umask 077
mkdir -p "$RUNTIME"

start_registry() {
    INSTANCE="$1"
    PORT="$2"

    PIDFILE="$RUNTIME/$INSTANCE.pid"
    LOGFILE="$RUNTIME/$INSTANCE.log"

    if [ -f "$PIDFILE" ]; then
        PID="$(cat "$PIDFILE")"

        if kill -0 "$PID" 2>/dev/null &&
           grep -aq "registry serve" "/proc/$PID/cmdline" 2>/dev/null
        then
            echo "Registry $INSTANCE already running"
            return 0
        fi

        rm -f "$PIDFILE"
    fi

    if [ ! -d "$DATA/$INSTANCE" ] ||
       [ ! -w "$DATA/$INSTANCE" ]; then
        echo "Storage unavailable: $DATA/$INSTANCE" >&2
        return 1
    fi

    echo "Starting registry-$INSTANCE on port $PORT"

    OTEL_TRACES_EXPORTER=none \
    REGISTRY_HTTP_ADDR="127.0.0.1:$PORT" \
    REGISTRY_HTTP_HOST="https://registry-$INSTANCE.vegito.app" \
    REGISTRY_STORAGE_FILESYSTEM_ROOTDIRECTORY="$DATA/$INSTANCE" \
    REGISTRY_STORAGE_DELETE_ENABLED=true \
    nohup "$BIN" serve "$BASE/registry-config.yml" \
        >> "$LOGFILE" 2>&1 < /dev/null &

    PID=$!

    echo "$PID" > "$PIDFILE"

    sleep 2

    if ! kill -0 "$PID" 2>/dev/null; then
        tail -n 50 "$LOGFILE"
        rm -f "$PIDFILE"
        return 1
    fi

    echo "Registry $INSTANCE started: PID=$PID"
}

start_registry public 15000
start_registry private 15001
start_registry cache 15002

for port in 15000 15001 15002; do
    echo "=== Registry $port ==="

    curl -sS -i "http://127.0.0.1:$port/v2/"

    echo
done

for port in 15000 15001 15002; do
    echo "=== Registry $port ==="

    curl -sS "http://127.0.0.1:$port/v2/_catalog"

    echo
done

for pid in $(pidof registry); do
    echo "=== Registry PID $pid ==="

    tr '\000' '\n' < "/proc/$pid/environ" |
        grep -E '^REGISTRY_HTTP_|^REGISTRY_STORAGE_'

    echo
done