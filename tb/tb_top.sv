`include "uvm_macros.svh"
import uvm_pkg::*;
import ooo_pkg::*;
import ooo_tb_pkg::*;

module tb_top;

  logic clk;
  initial clk = 0;
  always #5 clk = ~clk;

  ooo_if dut_if(.clk(clk));

  ooo_top u_dut (
    .clk         (clk),
    .rst_n       (dut_if.rst_n),
    .fetch_valid (dut_if.fetch_valid),
    .fetch_instr (dut_if.fetch_instr),
    .fetch_stall (dut_if.fetch_stall),
    .commit      (dut_if.commit),
    .rob_full    (dut_if.rob_full),
    .rob_empty   (dut_if.rob_empty),
    .rs_full     (dut_if.rs_full),
    .rs_empty    (dut_if.rs_empty),
    .cdb_conflict(dut_if.cdb_conflict),
    .rob_count   (dut_if.rob_count),
    .free_count  (dut_if.free_count),
    .cdb_out     (dut_if.cdb_out)
  );

  initial begin
    dut_if.rst_n       = 0;
    dut_if.fetch_valid = 0;
    dut_if.fetch_instr = '0;
    repeat(5) @(posedge clk);
    dut_if.rst_n = 1;
  end

  initial begin
    // Share VIF with all components that need it
    uvm_config_db #(virtual ooo_if)::set(null, "uvm_test_top.*", "vif", dut_if);
    run_test();
  end

endmodule
