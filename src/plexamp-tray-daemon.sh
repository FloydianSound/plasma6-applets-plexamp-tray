#!/usr/bin/env bash
set -euo pipefail

DATA_BASE="${XDG_DATA_HOME:-${HOME}/.local/share}/plexamp-tray"
RUNTIME_DIR="${PLEXAMP_TRAY_RUNTIME_DIR:-${DATA_BASE}/runtime}"

NODE_BIN="${PLEXAMP_NODE_BIN:-${RUNTIME_DIR}/node20/bin/node}"
PLEXAMP_JS="${PLEXAMP_JS:-${RUNTIME_DIR}/plexamp/js/index.js}"

# Fallback to system-installed plexamp-headless if portable runtime is absent
if [[ ! -f "${PLEXAMP_JS}" && -f "/opt/plexamp-headless/js/index.js" ]]; then
    PLEXAMP_JS="/opt/plexamp-headless/js/index.js"
fi

if [[ ! -x "${NODE_BIN}" ]]; then
    echo "Error: Node 20 runtime not found at ${NODE_BIN}." >&2
    echo "Run 'plexamp-tray-setup-headless' first, or set PLEXAMP_NODE_BIN to a Node 20 binary." >&2
    exit 1
fi

if [[ ! -f "${PLEXAMP_JS}" ]]; then
    echo "Error: plexamp-headless not found at ${PLEXAMP_JS}." >&2
    echo "Run 'plexamp-tray-setup-headless' first, or set PLEXAMP_JS." >&2
    exit 1
fi

SHIM_JS="/usr/lib/plexamp-tray/plexamp-tray-localhost.cjs"
if [[ ! -f "${SHIM_JS}" ]]; then
    SHIM_JS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/plexamp-tray-localhost.cjs"
fi

umask 077
mkdir -p "${DATA_BASE}/data" "${DATA_BASE}/config" "${DATA_BASE}/cache"
chmod 700 "${DATA_BASE}" "${DATA_BASE}/data" "${DATA_BASE}/config" "${DATA_BASE}/cache"

export XDG_DATA_HOME="${DATA_BASE}/data"
export XDG_CONFIG_HOME="${DATA_BASE}/config"
export XDG_CACHE_HOME="${DATA_BASE}/cache"
export PLEXAMP_HTTP_PORT="${PLEXAMP_HTTP_PORT:-32500}"
export PLEXAMP_BIND_HOST="${PLEXAMP_BIND_HOST:-127.0.0.1}"

exec "${NODE_BIN}" --require "${SHIM_JS}" "${PLEXAMP_JS}"
