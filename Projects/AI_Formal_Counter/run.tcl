# JasperGold FPV run script for cnt_abstract_eg
clear -all

# Read design
analyze -sv cnt_abstract_eg.sv
elaborate -top cnt_abstract_eg

# Clock and reset
clock clk
reset ~rst_n

# Find counters in design
abstract -counter -find

# Counter abstraction for 32-bit cntr
abstract -counter cntr

# Prove all properties with timeout
set_prove_time_limit 120s
prove -all

# Report results
report -results -file results.txt
