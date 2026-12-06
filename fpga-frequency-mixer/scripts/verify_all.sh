#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
export PYTHONPATH="$ROOT/model${PYTHONPATH:+:$PYTHONPATH}"

echo '[1/5] Generate deterministic vectors'
python scripts/generate_vectors.py

echo '[2/5] Fixed-point unit tests'
python verification/test_fixed_model.py

echo '[3/5] Extended software audit'
python scripts/audit_software.py

echo '[4/5] RTL/model static consistency'
python scripts/check_rtl_consistency.py

echo '[5/5] HDL/Vivado checks when tools are installed'
if command -v iverilog >/dev/null 2>&1 && command -v cocotb-config >/dev/null 2>&1; then
  (cd verification && make clean >/dev/null 2>&1 || true && make)
  (cd verification && make clean >/dev/null 2>&1 || true && make TEST=top)
else
  echo 'SKIP: Icarus+cocotb unavailable; RTL simulation not certified.'
fi
if command -v vivado >/dev/null 2>&1; then
  vivado -mode batch -source scripts/synth_core.tcl
else
  echo 'SKIP: Vivado unavailable; synthesis/timing not certified.'
fi

echo 'Verification flow completed. See results/AUDIT.md and Vivado reports if generated.'
