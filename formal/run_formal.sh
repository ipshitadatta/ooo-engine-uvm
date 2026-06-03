#!/bin/bash
module load jasper/2025.12

echo "=== Starting JasperGold Formal Verification ==="
echo "=== OoO Engine — 12 SVA properties ==="
echo ""

cd ~/ooo_engine_uvm/formal

jg -batch ooo_formal.tcl \
   -allow_unsupported_OS \
   2>&1 | tee ./reports/jg_run.log

echo ""
echo "=== Done. Check ./reports/ ==="
