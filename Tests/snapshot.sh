#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build
sed '/^@main struct CodeToBlend/,$d' Sources/App.swift | sed 's/let store=Store()/let store=Store(root:URL(fileURLWithPath:".build\/Demo"))/;s/Bundle.main.resourceURL!/URL(fileURLWithPath:"Resources")/' > .build/View.swift
swiftc -parse-as-library -module-cache-path .build/cache Sources/Core.swift Sources/Start.swift Sources/Production.swift Sources/Studio.swift .build/View.swift Tests/Snapshot.swift -o .build/snapshot
.build/snapshot "$@"
