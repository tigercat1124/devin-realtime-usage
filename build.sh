#!/bin/sh
# version: 2.0.0
# Build ClaudeUsageBar.app
set -e
cd "$(dirname "$0")"
mkdir -p ClaudeUsageBar.app/Contents/MacOS
swiftc -O -o ClaudeUsageBar.app/Contents/MacOS/ClaudeUsageBar main.swift
echo "Built ClaudeUsageBar.app — run with: open ClaudeUsageBar.app"
