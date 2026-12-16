#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
swiftc -O -o /tmp/niki-companion-navigation main.swift ../../Sources/Desktop/Models/DockItem.swift
/tmp/niki-companion-navigation
