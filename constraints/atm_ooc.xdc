################################################################################
# atm_ooc.xdc -- Out-of-context timing constraints for atm_top_wrapper
# Project : AXI Traffic Manager (axi_traffic_manager)
# Target  : Zybo Z7-20 (xc7z020clg400-1)
#
# Scope   : USED_IN {synthesis implementation out_of_context}
#           In-context (inside the block design) the clock is clk_fpga_0, which
#           the PS7 IP constrains itself -- do NOT read this file in-context.
#
# Single synchronous clock domain: every AXI4 / AXI-Lite interface on this
# module (s_axi_in0..2, m_axi_out, s_axil_ctrl) is synchronous to aclk.
#
# I/O budgeting model
#   Neighbouring IP (AXI Traffic Generators, SmartConnect) is assumed to
#   consume ATM_IO_FRAC of the period on its side of each boundary.
#     input  ports : arrive ATM_IO_FRAC*T after the aclk edge
#     output ports : must be valid ATM_IO_FRAC*T before the next aclk edge
#   A purely combinational input->output path through this module therefore
#   gets (1 - 2*ATM_IO_FRAC)*T. That is deliberate: it is how the in-context
#   cross-IP paths will look, and it surfaces them in OOC runs.
#
# Hold (min) model for inputs
#   The neighbouring register sits on the same BUFG clock tree, so its data
#   reaches our pins one clock-insertion delay plus clock-to-out after the ideal
#   edge -- not at 0 ns. ATM_IN_MIN_NS approximates that (BUFG insertion
#   ~1.4 ns + FDRE clock-to-out ~0.4 ns on this device). With -min 0 every
#   input-to-register path showed a fictitious ~-1.4 ns hold violation, and the
#   router's attempts to fix them (adding delay) also distorted setup results.
#
# The build script rewrites ONLY the "set ATM_PERIOD_NS" line to sweep Fmax.
################################################################################

# ---- knobs -------------------------------------------------------------------
set ATM_PERIOD_NS 7.000
set ATM_IO_FRAC   0.30
set ATM_UNC_NS    0.100
set ATM_IN_MIN_NS 1.800

set ATM_IO_DLY [expr {$ATM_PERIOD_NS * $ATM_IO_FRAC}]

# ---- clock -------------------------------------------------------------------
create_clock -name aclk -period $ATM_PERIOD_NS [get_ports aclk]

# Tell OOC place/route the clock arrives on global routing (BUFG), so clock
# insertion delay / skew estimates match the in-context FCLK_CLK0 -> BUFG net.
set_property HD.CLK_SRC BUFGCTRL_X0Y0 [get_ports aclk]

# Guard band for PS FCLK jitter + in-context placement differences.
set_clock_uncertainty -setup $ATM_UNC_NS [get_clocks aclk]

# ---- AXI interface inputs ----------------------------------------------------
set_input_delay -clock aclk -max $ATM_IO_DLY \
    [get_ports -filter {DIRECTION == IN} {s_axi_in*_* m_axi_out_* s_axil_ctrl_*}]
set_input_delay -clock aclk -min $ATM_IN_MIN_NS \
    [get_ports -filter {DIRECTION == IN} {s_axi_in*_* m_axi_out_* s_axil_ctrl_*}]

# ---- AXI interface outputs ---------------------------------------------------
set_output_delay -clock aclk -max $ATM_IO_DLY \
    [get_ports -filter {DIRECTION == OUT} {s_axi_in*_* m_axi_out_* s_axil_ctrl_*}]
set_output_delay -clock aclk -min 0.000 \
    [get_ports -filter {DIRECTION == OUT} {s_axi_in*_* m_axi_out_* s_axil_ctrl_*}]

# ---- reset -------------------------------------------------------------------
# aresetn is driven by proc_sys_reset peripheral_aresetn: asserted
# asynchronously, de-asserted synchronously to aclk. Its recovery/removal
# paths depend on where proc_sys_reset lands in the full design, so they are
# timed in-context, not here.
set_false_path -from [get_ports aresetn]
