# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2025.12
# platform  : Linux 4.18.0-553.126.1.el8_10.x86_64
# version   : 2025.12p002 64 bits
# build date: 2026.02.24 13:13:22 UTC
# ----------------------------------------
# started   : 2026-06-03 08:24:17 EDT
# hostname  : grendel53.ece.ncsu.edu.(none)
# pid       : 357298
# arguments : '-style' 'windows' '-label' 'session_0' '-console' '//127.0.0.1:38349' '-exitonerror' '-data' 'AAAAwnicY2AAAUYgtqn///8/A4T7AEIz2DAyoAIQnwlVJLABhWZgYEVIMgMxD4MuQxJDIkMJQzJDBpAvw5APhvEMaUCyiCEXKJfDoAeWzwHKawHVg0RygLLlQFWlDHkMxUCyAAhB6ksYUhlSgOL+DMFgOwBTNxcb' '-bridge_url' '152.14.98.103:44323' '-proj' '/mnt/ncsudrive/i/idatta2/ooo_engine_uvm/formal/jgproject/sessionLogs/session_0' '-init' '-hidden' '/mnt/ncsudrive/i/idatta2/ooo_engine_uvm/formal/jgproject/.tmp/.initCmds.tcl' 'ooo_formal.tcl' '-hidden' '/mnt/ncsudrive/i/idatta2/ooo_engine_uvm/formal/jgproject/.tmp/.postCmds.tcl'
# ─── OoO Engine Formal Verification ─────────────────────────
clear -all

# ─── Read RTL ────────────────────────────────────────────────
analyze -sv12 \
  ../rtl/ooo_pkg.sv \
  ../rtl/arch_reg_file.sv \
  ../rtl/phys_reg_file.sv \
  ../rtl/rename_table.sv \
  ../rtl/reservation_station.sv \
  ../rtl/reorder_buffer.sv \
  ../rtl/exec_units.sv \
  ../rtl/cdb.sv \
  ../rtl/ooo_top.sv \
  ../assertions/ooo_sva.sv \
  ../formal/tb_formal.sv

# ─── Elaborate ───────────────────────────────────────────────
elaborate -top tb_formal -bbox_mul 32

# ─── Clock and reset ─────────────────────────────────────────
clock clk
reset -expression {!rst_n}

# ─── Prove ───────────────────────────────────────────────────
set_prove_time_limit 300s
prove -all

# ─── Reports ─────────────────────────────────────────────────
set fp [open ./reports/summary.rpt w]
puts $fp [report -summary]
close $fp

set fp [open ./reports/results.rpt w]
puts $fp [report -results]
close $fp
exit -force
