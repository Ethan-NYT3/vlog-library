#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
umask 077
mkdir -p .build/cache
sources=(Sources/*.swift)
swiftc -swift-version 5 -parse-as-library -module-cache-path .build/cache -suppress-warnings \
    ${sources:#Sources/main.swift} Tests/BridgeUI.swift Tests/DemoUI.swift -o .build/BridgeUI
