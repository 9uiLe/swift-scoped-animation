#!/usr/bin/env python3
"""仕様 ID が、モデル・網羅テスト・日本語の説明のすべてに残っていることを確認する。"""

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CLAIMS = ROOT / "Specs" / "claims.txt"
REQUIRED = (
    ROOT / "Specs" / "ScopedAnimation.tla",
    ROOT / "Tests" / "ScopedAnimationDecisionTests" / "DecisionSpecTests.swift",
    ROOT / "docs" / "specs.ja.md",
)


def claim_ids():
    ids = []
    for line in CLAIMS.read_text(encoding="utf-8").splitlines():
        entry = line.strip()
        if entry and not entry.startswith("#"):
            ids.append(entry)
    return ids


def main():
    ids = claim_ids()
    if not ids:
        print("仕様 ID が Specs/claims.txt にありません。", file=sys.stderr)
        return 1

    missing = False
    texts = {path: path.read_text(encoding="utf-8") for path in REQUIRED}
    for claim_id in ids:
        for path, text in texts.items():
            if claim_id not in text:
                print(
                    f"{claim_id} が {path.relative_to(ROOT)} にありません。",
                    file=sys.stderr,
                )
                missing = True

    if missing:
        return 1

    print(f"仕様 ID {len(ids)} 件が TLA+、網羅テスト、日本語の説明にあります。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
