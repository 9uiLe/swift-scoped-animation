#!/usr/bin/env bash
# Lean の模型を検査する。sorry / admit / axiom は、証明していない箇所を通してしまう。
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "${root}"

if grep -RInE --include='*.lean' '(^|[^A-Za-z0-9_])(sorry|admit|axiom)([^A-Za-z0-9_]|$)' proofs; then
  echo "::error::proofs に sorry、admit、axiom があります" >&2
  exit 1
fi

if ! command -v lake >/dev/null 2>&1; then
  echo "lake が PATH にありません。elan で Lean を導入してください。" >&2
  exit 1
fi

cd proofs
lake build
