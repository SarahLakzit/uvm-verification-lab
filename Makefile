test:
	python3 verification/test_p13.py

run: build
	./obj_dir/sim +SEED=7 +NTXNS=200

corrupt: build
	./obj_dir/sim +SEED=7 +NTXNS=10 +CORRUPT

build:
	verilator --binary --timing -Wno-fatal -o sim \
	  dut/mac_pe.sv dut/systolic_array.sv tb/uvmlite_pkg.sv tb/tb_top.sv \
	  --top-module tb_top

lint:
	verilator --lint-only -Wno-fatal dut/mac_pe.sv dut/systolic_array.sv

clean:
	rm -rf obj_dir

.PHONY: test run corrupt build lint clean
