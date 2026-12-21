module check;
  logic clk=0,rst=1,sync_in=0;
  wire locked,assm;
  always #5 clk=~clk;
  aes50_sync_rx #(.LOCK_TICKS(64)) dut(.clk,.rst,.sync_in,.locked,.assm);
  task pulse(input integer ticks);
    sync_in=1; repeat(ticks) @(negedge clk);
    sync_in=0; repeat(16-ticks) @(negedge clk);
  endtask
  integer marks=0;
  always @(posedge clk) if(assm) marks++;
  initial begin
    repeat(5) @(negedge clk); rst=0;
    repeat(10) pulse(8);
    if(!locked) $fatal(1,"failed acquisition");
    pulse(6); pulse(10);
    if(marks!=1) $fatal(1,"bad marker detection");
    repeat(80) @(negedge clk);
    pulse(8);
    if(!locked) $fatal(1,"lost lock on short gap");
    repeat(160) @(negedge clk);
    if(locked) $fatal(1,"stuck lock");
    repeat(10) pulse(8);
    if(!locked) $fatal(1,"failed reacquisition");
    $display("PASS lock, marker, short gap, disconnect, reacquisition"); $finish;
  end
endmodule
