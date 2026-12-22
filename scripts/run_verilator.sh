#!/usr/bin/env bash
################################################################################
# run_verilator.sh -- run every directed testbench in Verilator 5 (free,
#                     open source; no Vivado needed). Same output format as
#                     run_xsim.sh. Tested with Verilator 5.020.
#
# Usage, from the repository root:
#   ./scripts/run_verilator.sh                 # every tb/tb_*.sv
#   ./scripts/run_verilator.sh tb_atm_reg_slice
################################################################################
set -u
cd "$(dirname "$0")/.."

RTL=(
  rtl/atm_pkg.sv rtl/atm_reg_slice.sv rtl/atm_ingress_port.sv
  rtl/atm_ar_arbiter.sv rtl/atm_aw_arbiter.sv rtl/atm_admission_ctrl.sv
  rtl/atm_qos_mapper.sv rtl/atm_egress_mux.sv rtl/atm_wdata_steer.sv
  rtl/atm_resp_scoreboard.sv rtl/atm_perf_counters.sv rtl/atm_axil_csr.sv
  rtl/axi_traffic_manager_top.sv
)

if [ $# -gt 0 ]; then TBS=("$@"); else
  TBS=(); for f in tb/tb_*.sv; do TBS+=("$(basename "$f" .sv)"); done
fi
command -v verilator >/dev/null || { echo "verilator not found (Ubuntu: sudo apt install verilator)"; exit 1; }

mkdir -p sim_out/verilator
for tb in "${TBS[@]}"; do
  obj="sim_out/verilator/obj_$tb"
  rm -rf "$obj"; mkdir -p "$obj"
  if ! verilator --binary --timing --assert -j 0 -Wno-fatal -Wno-lint -Wno-style \
        -Wno-MULTIDRIVEN -Wno-INITIALDLY --top-module "$tb" -Mdir "$obj" \
        "${RTL[@]}" "tb/$tb.sv" > "sim_out/verilator/$tb.build.log" 2>&1; then
    echo "$tb: BUILD ERROR (see sim_out/verilator/$tb.build.log)"
    continue
  fi
  timeout 300 "$obj/V$tb" > "sim_out/verilator/$tb.log" 2>&1
  rc=$?
  res=$(grep -E "RESULTS" "sim_out/verilator/$tb.log" | tail -1 | sed 's/^ *//')
  if [ $rc -eq 124 ]; then echo "$tb: TIMEOUT"; else echo "$tb: ${res:-no RESULTS line}"; fi
  grep -E "^\[FAIL\]|^\[ERROR\]" "sim_out/verilator/$tb.log" | sed 's/^/    /'
done
