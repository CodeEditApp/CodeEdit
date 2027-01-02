#!/bin/sh

# Use an installed SwiftLint rather than a package plug-in that needs Xcode trust approval.
ROOT="${SRCROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)}"

if [ -n "${SWIFTLINT_EXECUTABLE:-}" ]; then
    SWIFTLINT="$SWIFTLINT_EXECUTABLE"
elif command -v swiftlint >/dev/null 2>&1; then
    SWIFTLINT="$(command -v swiftlint)"
elif [ -x /opt/homebrew/bin/swiftlint ]; then
    SWIFTLINT=/opt/homebrew/bin/swiftlint
elif [ -x /usr/local/bin/swiftlint ]; then
    SWIFTLINT=/usr/local/bin/swiftlint
else
    printf '%s\n' 'error: SwiftLint is required. Install it with brew install swiftlint.' >&2
    exit 1
fi

exec "$SWIFTLINT" lint --strict --quiet --no-cache --force-exclude \
    --config "$ROOT/.swiftlint.yml" \
    "$ROOT/C3.CodeEdit" \
    "$ROOT/C3.CodeEditUI" \
    "$ROOT/C3.CodeEditTests" \
    "$ROOT/C3.CodeEditUITests" \
    "$ROOT/OpenWithC3CodeEdit"
