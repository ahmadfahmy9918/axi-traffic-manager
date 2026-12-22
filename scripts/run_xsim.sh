#!/usr/bin/env bash
################################################################################
# run_xsim.sh -- run every directed testbench in Vivado's simulator (XSIM),
#                in batch mode, with no GUI.
#
# Usage, from the repository root, in a shell where Vivado is on the PATH
# (source <Vivado install>/settings64.sh first if `which xvlog` finds nothing):
#   ./scripts/run_xsim.sh                    # every tb/tb_*.sv
#   ./scripts/run_xsim.sh tb_atm_axil_csr    # just the ones named
#
# Prints one line per testbench (its RESULTS line), then every [FAIL] line under
# it. Full logs go to sim_out/<tb>.log.
################################################################################
set -u
cd "$(dirname "$0")/.."

RTL=(
  rtl/atm_pkg.sv
  rtl/atm_reg_slice.sv
  rtl/atm_ingress_port.sv
  rtl/atm_ar_arbiter.sv
  rtl/atm_aw_arbiter.sv
  rtl/atm_admission_ctrl.sv
  rtl/atm_qos_mapper.sv
  rtl/atm_egress_mux.sv
  rtl/atm_wdata_steer.sv
  rtl/atm_resp_scoreboard.sv
  rtl/atm_perf_counters.sv
  rtl/atm_axil_csr.sv
  rtl/axi_traffic_manager_top.sv
)

if [ $# -gt 0 ]; then
  TBS=("$@")
else
  TBS=()
  for f in tb/tb_*.sv; do TBS+=("$(basename "$f" .sv)"); done
fi

command -v xvlog >/dev/null || { echo "xvlog not found: source Vivado's settings64.sh first"; exit 1; }

mkdir -p sim_out
cd sim_out
for tb in "${TBS[@]}"; do
  if ! xvlog -sv "${RTL[@]/#/../}" "../tb/$tb.sv" > "$tb.xvlog.log" 2>&1; then
    echo "$tb: COMPILE ERROR (see sim_out/$tb.xvlog.log)"
    grep -E "^ERROR" "$tb.xvlog.log" | head -5 | sed 's/^/    /'
    continue
  fi
  if ! xelab -debug off -s "${tb}_sim" "$tb" > "$tb.xelab.log" 2>&1; then
    echo "$tb: ELABORATION ERROR (see sim_out/$tb.xelab.log)"
    grep -E "^ERROR" "$tb.xelab.log" | head -5 | sed 's/^/    /'
    continue
  fi
  timeout 300 xsim "${tb}_sim" -R > "$tb.log" 2>&1
  rc=$?
  res=$(grep -E "RESULTS" "$tb.log" | tail -1 | sed 's/^ *//')
  if [ $rc -eq 124 ]; then
    echo "$tb: TIMEOUT after 300 s (probably a testbench wait loop that never exits)"
  else
    echo "$tb: ${res:-no RESULTS line (see sim_out/$tb.log)}"
  fi
  grep -E "^\[FAIL\]|^\[ERROR\]|Fatal" "$tb.log" | sed 's/^/    /'
done
