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
