#!/bin/bash
set -e
cd "$(dirname "$0")"
swiftc -parse-as-library -o LyricsIsland main.swift -framework SwiftUI -framework AppKit
exec ./LyricsIsland
