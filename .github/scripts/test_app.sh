#!/bin/bash

case "${1:-$(uname -m)}" in
    arm|arm64) ARCH="arm64" ;;
    x86_64) ARCH="x86_64" ;;
    *)
        printf '%s\n' "Unsupported test architecture: $1" >&2
        exit 2
        ;;
esac

echo "Building with Xcode: $(xcodebuild -version)"
echo "Building with arch: ${ARCH}"
echo "SwiftLint Version: $(swiftlint --version)"

export LC_CTYPE=en_US.UTF-8

# xcbeautify flags: 
# - renderer: render to gh actions
# - q: quiet output
# - is-ci: include test results in output

set -o pipefail && arch -"${ARCH}" xcodebuild \
           -project C3.CodeEdit.xcodeproj \
           -scheme C3.CodeEdit \
           -destination "platform=macOS,arch=${ARCH}" \
           CODE_SIGNING_ALLOWED="${CODE_SIGNING_ALLOWED:-YES}" \
           -skipPackagePluginValidation \
           clean test | xcbeautify --renderer github-actions -q --is-ci
