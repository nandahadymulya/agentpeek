#!/bin/sh
# Usage: ./check.sh [scripts|app]
set -eu
cd "$(dirname "$0")"

check_scripts() {
  shellcheck build.sh check.sh install.sh Tests/install-test.sh
}

check_app() {
  swift format lint --strict --recursive Package.swift Sources Tests
  swift test
  Tests/install-test.sh
  ./build.sh
  size=$(du -sk AgentPeek.app | cut -f1)
  echo "AgentPeek.app is $size KB, and the limit is 700 KB."
  [ "$size" -le 700 ]
}

case "${1:-all}" in
  scripts) check_scripts ;;
  app) check_app ;;
  all)
    check_scripts
    check_app
    ;;
  *)
    echo "Usage: ./check.sh [scripts|app]" >&2
    exit 2
    ;;
esac
