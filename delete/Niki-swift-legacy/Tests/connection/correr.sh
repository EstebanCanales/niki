#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
swiftc -O -o /tmp/niki-connection main.swift ../../Sources/Desktop/Core/NikiConnectionPresentation.swift
/tmp/niki-connection
