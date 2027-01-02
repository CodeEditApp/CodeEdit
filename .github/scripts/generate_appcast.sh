#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
INFO_PLIST="${REPO_ROOT}/C3.CodeEdit/Info.plist"
CHANNEL=""
TAG=""
DMG_PATH=""

usage() {
    cat <<'EOF'
Usage: generate_appcast.sh [--channel <name>] [version-tag] [dmg-path]

Options:
  --channel <name>   Optional Sparkle channel (e.g. dev for pre-releases).
  -h, --help         Show this help message.

Environment variables:
  SPARKLE_BIN        Directory containing Sparkle's generate_appcast binary.
  SPARKLE_KEY_FILE   Optional path to an exported Sparkle EdDSA private key file.
                     If omitted, the key stored in the macOS Keychain is used.
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --channel)
            if [[ $# -lt 2 ]]; then
                echo "Error: --channel requires a value." >&2
                exit 1
            fi
            CHANNEL="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --)
            shift
            break
            ;;
        -*)
            echo "Error: Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
        *)
            if [[ -z "${TAG}" ]]; then
                TAG="$1"
            elif [[ -z "${DMG_PATH}" ]]; then
                DMG_PATH="$1"
            else
                echo "Error: Unexpected argument: $1" >&2
                usage >&2
                exit 1
            fi
            shift
            ;;
    esac
done

APP_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${INFO_PLIST}")"
TAG="${TAG:-v${APP_VERSION}}"
DMG_PATH="${DMG_PATH:-${REPO_ROOT}/build/Release/C3.CodeEdit-${APP_VERSION}.dmg}"

if [[ ! -f "${DMG_PATH}" ]]; then
    echo "Error: DMG not found at ${DMG_PATH}" >&2
    exit 1
fi

find_generate_appcast() {
    if [[ -n "${SPARKLE_BIN:-}" && -x "${SPARKLE_BIN}/generate_appcast" ]]; then
        printf '%s\n' "${SPARKLE_BIN}/generate_appcast"
        return 0
    fi
    local default_bin="/tmp/c3codeedit-dd/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast"
    if [[ -x "${default_bin}" ]]; then
        printf '%s\n' "${default_bin}"
        return 0
    fi
    local candidate
    for candidate in "${HOME}"/Library/Developer/Xcode/DerivedData/*/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast; do
        if [[ -x "${candidate}" ]]; then
            printf '%s\n' "${candidate}"
            return 0
        fi
    done
    return 1
}

if ! GENERATE_APPCAST="$(find_generate_appcast)"; then
    echo "Error: Could not find Sparkle's generate_appcast binary. Set SPARKLE_BIN." >&2
    exit 1
fi

STAGING_DIR="$(mktemp -d)"
trap 'rm -rf "${STAGING_DIR}"' EXIT

DMG_NAME="$(basename "${DMG_PATH}")"
OUT_DIR="$(cd "$(dirname "${DMG_PATH}")" && pwd)"
OUT_APPCAST="${OUT_DIR}/appcast.xml"
cp "${DMG_PATH}" "${STAGING_DIR}/${DMG_NAME}"

ARGS=(
    --download-url-prefix "https://github.com/c0d3d-net/C3.CodeEdit/releases/download/${TAG}/"
    --link "https://github.com/c0d3d-net/C3.CodeEdit"
    --maximum-deltas 0
)

if [[ -n "${CHANNEL}" ]]; then
    ARGS+=(--channel "${CHANNEL}")
fi

if [[ -n "${SPARKLE_KEY_FILE:-}" ]]; then
    if [[ ! -f "${SPARKLE_KEY_FILE}" ]]; then
        echo "Error: SPARKLE_KEY_FILE not found: ${SPARKLE_KEY_FILE}" >&2
        exit 1
    fi
    ARGS+=(--ed-key-file "${SPARKLE_KEY_FILE}")
fi

"${GENERATE_APPCAST}" "${ARGS[@]}" "${STAGING_DIR}"
cp "${STAGING_DIR}/appcast.xml" "${OUT_APPCAST}"

echo "Generated ${OUT_APPCAST} for tag ${TAG} (${DMG_NAME})."
