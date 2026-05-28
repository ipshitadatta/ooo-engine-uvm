#!/bin/bash

RTL_DIR="../rtl"
TB_DIR="../tb"
AST_DIR="../assertions"
UVM_HOME="/mnt/apps/public/COE/mg_apps/questa2026.1/questasim/verilog_src/uvm-1.1d/src"
UVM_DPI="/mnt/apps/public/COE/mg_apps/questa2026.1/questasim/uvm-1.1d/linux_x86_64/uvm_dpi"

SEEDS=${1:-10}
PASS=0; FAIL=0; TOTAL=0
LOG_DIR="regress_logs"
mkdir -p ${LOG_DIR}

echo "================================================"
echo "  OoO Engine UVM Regression -- ${SEEDS} seeds"
echo "================================================"

echo "[1/2] Compiling..."
rm -rf work && vlib work > /dev/null 2>&1

vlog -sv -svinputport=net +incdir+${RTL_DIR} \
  ${RTL_DIR}/ooo_pkg.sv \
  ${RTL_DIR}/arch_reg_file.sv \
  ${RTL_DIR}/phys_reg_file.sv \
  ${RTL_DIR}/rename_table.sv \
  ${RTL_DIR}/reservation_station.sv \
  ${RTL_DIR}/reorder_buffer.sv \
  ${RTL_DIR}/exec_units.sv \
  ${RTL_DIR}/cdb.sv \
  ${RTL_DIR}/ooo_top.sv > /dev/null 2>&1

vlog -sv -svinputport=net +incdir+${RTL_DIR} \
  ${AST_DIR}/ooo_sva.sv > /dev/null 2>&1

vlog -sv -svinputport=net \
  +incdir+${TB_DIR} +incdir+${RTL_DIR} +incdir+${UVM_HOME} \
  ${UVM_HOME}/uvm_pkg.sv \
  ${TB_DIR}/ooo_if.sv \
  ${TB_DIR}/ooo_tb_pkg.sv \
  ${TB_DIR}/tb_top.sv > /dev/null 2>&1

echo "[2/2] Running regression..."
echo ""

TESTS=("ooo_sanity_test" "ooo_raw_test" "ooo_random_test" "ooo_coverage_test")

for TEST in "${TESTS[@]}"; do
  for i in $(seq 1 ${SEEDS}); do
    SEED=$RANDOM
    TOTAL=$((TOTAL + 1))
    LOG="${LOG_DIR}/${TEST}_seed${SEED}.log"

    vsim -batch -do "run -all; quit -f" \
      +UVM_TESTNAME=${TEST} \
      +UVM_VERBOSITY=UVM_LOW \
      -sv_seed ${SEED} \
      -sv_lib ${UVM_DPI} \
      work.tb_top > ${LOG} 2>&1

    SB_FAIL=0; SVA_FAIL=0; HAS_FATAL=0
    grep -q "TEST FAILED" ${LOG} 2>/dev/null && SB_FAIL=1
    grep -q "SVA FAIL"    ${LOG} 2>/dev/null && SVA_FAIL=1
    grep "UVM_FATAL" ${LOG} 2>/dev/null | grep -qv ":    0" && HAS_FATAL=1

    if [ ${SB_FAIL} -eq 1 ] || [ ${HAS_FATAL} -eq 1 ] || [ ${SVA_FAIL} -eq 1 ]; then
      echo "  FAIL  ${TEST}  seed=${SEED}  sb=${SB_FAIL} fatal=${HAS_FATAL} sva=${SVA_FAIL}"
      FAIL=$((FAIL + 1))
    else
      echo "  PASS  ${TEST}  seed=${SEED}"
      PASS=$((PASS + 1))
    fi
  done
done

echo ""
echo "================================================"
echo "  RESULTS: PASS=${PASS}  FAIL=${FAIL}  TOTAL=${TOTAL}"
echo "================================================"

# Get coverage from last coverage test run
LAST_COV=$(ls -t ${LOG_DIR}/ooo_coverage_test_*.log 2>/dev/null | head -1)
if [ -n "${LAST_COV}" ]; then
  echo ""
  echo "  Coverage (last ooo_coverage_test):"
  grep "COVERAGE" ${LAST_COV} | grep "\[COV\]" | sed 's/.*\[COV\] /  /'
fi

echo ""
if [ ${FAIL} -eq 0 ]; then
  echo "  ALL TESTS PASSED"
else
  echo "  ${FAIL} FAILURES -- check ${LOG_DIR}/"
fi
echo "================================================"
