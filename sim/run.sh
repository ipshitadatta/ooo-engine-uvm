#!/bin/bash
set -e

RTL_DIR="../rtl"
TB_DIR="../tb"
AST_DIR="../assertions"
UVM_HOME="/mnt/apps/public/COE/mg_apps/questa2026.1/questasim/verilog_src/uvm-1.1d/src"
UVM_DPI="/mnt/apps/public/COE/mg_apps/questa2026.1/questasim/uvm-1.1d/linux_x86_64/uvm_dpi"
TEST=${1:-ooo_sanity_test}

echo "=== Cleaning work library ==="
rm -rf work
vlib work

echo "=== Compiling RTL ==="
vlog -sv -svinputport=net \
  +incdir+${RTL_DIR} \
  ${RTL_DIR}/ooo_pkg.sv \
  ${RTL_DIR}/arch_reg_file.sv \
  ${RTL_DIR}/phys_reg_file.sv \
  ${RTL_DIR}/rename_table.sv \
  ${RTL_DIR}/reservation_station.sv \
  ${RTL_DIR}/reorder_buffer.sv \
  ${RTL_DIR}/exec_units.sv \
  ${RTL_DIR}/cdb.sv \
  ${RTL_DIR}/ooo_top.sv

echo "=== Compiling TB ==="
vlog -sv -svinputport=net \
  +incdir+${TB_DIR} \
  +incdir+${RTL_DIR} \
  +incdir+${UVM_HOME} \
  ${UVM_HOME}/uvm_pkg.sv \
  ${TB_DIR}/ooo_if.sv \
  ${TB_DIR}/ooo_tb_pkg.sv \
  ${TB_DIR}/tb_top.sv

echo "=== Running: ${TEST} ==="
vsim -batch -do "run -all; quit -f" \
  +UVM_TESTNAME=${TEST} \
  +UVM_VERBOSITY=UVM_LOW \
  -sv_seed random \
  -sv_lib ${UVM_DPI} \
  work.tb_top

echo "=== Done ==="
