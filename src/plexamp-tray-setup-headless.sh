#!/usr/bin/env bash
# Downloads official portable Node 20 LTS + Plexamp Headless into user space
# (~/.local/share/plexamp-tray/runtime) without touching the system Node install.
set -euo pipefail

NODE_VER="${PLEXAMP_NODE_VER:-20.20.2}"
NODE_SHA256="df770b2a6f130ed8627c9782c988fda9669fa23898329a61a871e32f965e007d"
PLEXAMP_VER="${PLEXAMP_VER:-4.13.2}"

ARCH="$(uname -m)"
case "${ARCH}" in
    x86_64)  NODE_ARCH="x64" ;;
    aarch64) NODE_ARCH="arm64" ;;
    *)
        echo "Unsupported CPU architecture: ${ARCH}" >&2
        exit 1
        ;;
esac

DATA_BASE="${XDG_DATA_HOME:-${HOME}/.local/share}/plexamp-tray"
RUNTIME_DIR="${DATA_BASE}/runtime"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

mkdir -p "${RUNTIME_DIR}/node20" "${RUNTIME_DIR}/plexamp"

NODE_TAR="node-v${NODE_VER}-linux-${NODE_ARCH}.tar.xz"
NODE_URL="https://nodejs.org/dist/v${NODE_VER}/${NODE_TAR}"
PLEXAMP_TAR="Plexamp-Linux-headless-v${PLEXAMP_VER}.tar.bz2"
PLEXAMP_URL="https://plexamp.plex.tv/headless/${PLEXAMP_TAR}"

echo "Downloading portable Node v${NODE_VER} (${NODE_ARCH})..."
curl -fsSL "${NODE_URL}" -o "${TMP_DIR}/${NODE_TAR}"

if [[ "${NODE_VER}" == "20.20.2" && "${NODE_ARCH}" == "x64" ]]; then
    echo "${NODE_SHA256}  ${TMP_DIR}/${NODE_TAR}" | sha256sum -c -
fi

echo "Downloading Plexamp Headless v${PLEXAMP_VER}..."
curl -fsSL "${PLEXAMP_URL}" -o "${TMP_DIR}/${PLEXAMP_TAR}"

echo "Extracting runtimes to ${RUNTIME_DIR}..."
rm -rf "${RUNTIME_DIR}/node20" "${RUNTIME_DIR}/plexamp"
mkdir -p "${RUNTIME_DIR}/node20" "${RUNTIME_DIR}/plexamp"
tar -xf "${TMP_DIR}/${NODE_TAR}" -C "${RUNTIME_DIR}/node20" --strip-components=1
tar -xf "${TMP_DIR}/${PLEXAMP_TAR}" -C "${RUNTIME_DIR}/plexamp" --strip-components=1

echo ""
echo "Runtime ready under ${RUNTIME_DIR}."

if [[ $# -ge 1 ]]; then
    export PLEXAMP_CLAIM_TOKEN="$1"
    export PLEXAMP_PLAYER_NAME="${2:-$(hostname) Tray}"
    echo "Claiming player as '${PLEXAMP_PLAYER_NAME}'..."
    echo "(Press Ctrl+C once 'Plexamp is now signed in and ready!' appears, then enable the user services.)"
    exec plexamp-tray-daemon
elif [[ -t 0 ]]; then
    echo "Grab a 4-minute Plex Pass claim token at https://plex.tv/claim"
    read -rsp "Paste claim token (hidden, or press Enter to skip): " CLAIM_INPUT
    echo ""
    if [[ -n "${CLAIM_INPUT}" ]]; then
        read -rp "Player name [$(hostname) Tray]: " NAME_INPUT
        export PLEXAMP_CLAIM_TOKEN="${CLAIM_INPUT}"
        export PLEXAMP_PLAYER_NAME="${NAME_INPUT:-$(hostname) Tray}"
        echo "Claiming player as '${PLEXAMP_PLAYER_NAME}'..."
        echo "(Press Ctrl+C once 'Plexamp is now signed in and ready!' appears.)"
        exec plexamp-tray-daemon
    fi
fi

echo "Next steps:"
echo "  1. Run 'plexamp-tray-setup-headless' interactively to claim without saving tokens in shell history."
echo "  2. Enable services: systemctl --user enable --now plexamp-tray-daemon.service plexamp-tray-mpris.service"
