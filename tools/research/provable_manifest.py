#!/usr/bin/env python3
"""Run checks and write docs/research/provable_manifest.json (homework / CI artifact)."""

from __future__ import annotations

import json
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def run(cmd: list[str]) -> tuple[int, str]:
    p = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True)
    return p.returncode, (p.stdout + p.stderr)[-8000:]


def main() -> int:
    checks: list[dict] = []
    ok = True

    code, out = run(["forge", "test", "--summary"])
    checks.append({"id": "forge_test", "pass": code == 0, "detail": "22+ tests"})
    ok &= code == 0

    code, _ = run([sys.executable, "tools/backtest/test_parity.py"])
    checks.append({"id": "python_solidity_parity", "pass": code == 0, "detail": "fee vector 1136"})
    ok &= code == 0

    code, _ = run([sys.executable, "tools/research/scenario_study.py"])
    checks.append({"id": "scenario_h1", "pass": code == 0, "detail": "scenario_results.json"})
    ok &= code == 0

    code, _ = run(["forge", "fmt", "--check"])
    checks.append({"id": "forge_fmt", "pass": code == 0, "detail": "formatting"})
    ok &= code == 0

    manifest = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "all_pass": ok,
        "claims_doc": "docs/research/PROVABLE.md",
        "checks": checks,
        "forge_test_tail": out if checks[0]["pass"] else out[-2000:],
    }

    out_path = ROOT / "docs" / "research" / "provable_manifest.json"
    out_path.write_text(json.dumps(manifest, indent=2) + "\n")
    print(json.dumps(manifest, indent=2))
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())