################################################################################
# ooc_build.tcl -- Non-project out-of-context synth + impl for atm_top_wrapper
#
# Usage (from any directory):
#   vivado -mode batch -source scripts/ooc_build.tcl                    ;# 7.000 ns
#   vivado -mode batch -source scripts/ooc_build.tcl -tclargs 20 10 7 6.667
#
# Each period gets its own build/ooc_<P>ns/ directory with checkpoints and
# reports. A single-line summary per run is appended to build/ooc_summary.csv.
#
# Expected layout (edit RTL_DIR / XDC_SRC below if yours differs):
#   <root>/rtl/*.sv
#   <root>/constraints/atm_ooc.xdc
#   <root>/scripts/ooc_build.tcl   (this file)
################################################################################

set ROOT     [file normalize [file join [file dirname [info script]] ..]]
set RTL_DIR  [file join $ROOT rtl]
set XDC_SRC  [file join $ROOT constraints atm_ooc.xdc]
set BUILD    [file join $ROOT build]
set PART     xc7z020clg400-1
set TOP      atm_top_wrapper

# Package first; the rest in any order.
set RTL_FILES {
    atm_pkg.sv
    atm_reg_slice.sv
    atm_ingress_port.sv
    atm_ar_arbiter.sv
    atm_aw_arbiter.sv
    atm_admission_ctrl.sv
    atm_qos_mapper.sv
    atm_egress_mux.sv
    atm_wdata_steer.sv
    atm_resp_scoreboard.sv
    atm_perf_counters.sv
    atm_axil_csr.sv
    axi_traffic_manager_top.sv
    atm_top_wrapper.sv
}

if {[llength $argv] > 0} { set PERIODS $argv } else { set PERIODS {7.000} }
file mkdir $BUILD

# ------------------------------------------------------------------------------
proc util_field {rpt label} {
    # Pull the "Used" column for a row of report_utilization.
    if {[regexp -line "^\\|\\s*${label}\\*?\\s*\\|\\s*(\[0-9.\]+)" $rpt -> v]} {
        return $v
    }
    return NA
}

proc run_ooc {period} {
    global ROOT RTL_DIR XDC_SRC BUILD PART TOP RTL_FILES

    set p   [format %.3f $period]
    set out [file join $BUILD "ooc_${p}ns"]
    file mkdir $out
    puts "\n======== ATM OOC @ ${p} ns ([format %.1f [expr {1000.0/$period}]] MHz) ========\n"

    # Per-run XDC: identical to the source file except for the period line.
    set fh [open $XDC_SRC r]; set xdc [read $fh]; close $fh
    if {![regsub -line {^set ATM_PERIOD_NS\s+\S+} $xdc "set ATM_PERIOD_NS $p" xdc]} {
        error "Could not find 'set ATM_PERIOD_NS' in $XDC_SRC"
    }
    set run_xdc [file join $out atm_ooc.xdc]
    set fh [open $run_xdc w]; puts -nonewline $fh $xdc; close $fh

    catch {close_project}
    create_project -in_memory -part $PART

    foreach f $RTL_FILES { read_verilog -sv [file join $RTL_DIR $f] }
    read_xdc -mode out_of_context $run_xdc

    # ---- synthesis -----------------------------------------------------------
    synth_design -top $TOP -part $PART -mode out_of_context
    write_checkpoint -force [file join $out post_synth.dcp]
    report_utilization       -file [file join $out post_synth_util.rpt]
    report_timing_summary    -file [file join $out post_synth_timing.rpt] -max_paths 20
    report_design_analysis   -logic_level_distribution \
                             -file [file join $out post_synth_logic_levels.rpt]

    # ---- implementation ------------------------------------------------------
    opt_design
    place_design
    phys_opt_design
    route_design
    write_checkpoint -force [file join $out post_route.dcp]

    # ---- reports -------------------------------------------------------------
    report_utilization                   -file [file join $out util.rpt]
    report_utilization -hierarchical     -file [file join $out util_hier.rpt]
    report_timing_summary -max_paths 25 -report_unconstrained \
                                         -file [file join $out timing_summary.rpt]
    report_timing -setup -max_paths 50 -nworst 1 -unique_pins -sort_by slack \
                                         -file [file join $out timing_top50_setup.rpt]
    report_design_analysis -timing -max_paths 25 \
                                         -file [file join $out design_analysis_timing.rpt]
    report_design_analysis -logic_level_distribution -logic_level_dist_paths 5000 \
                                         -file [file join $out logic_levels.rpt]
    report_design_analysis -congestion   -file [file join $out congestion.rpt]
    report_high_fanout_nets -max_nets 25 -file [file join $out high_fanout.rpt]
    report_methodology                   -file [file join $out methodology.rpt]
    check_timing -verbose                -file [file join $out check_timing.rpt]
    report_power                         -file [file join $out power.rpt]
    catch {report_qor_suggestions        -file [file join $out qor_suggestions.rpt]}

    # ---- one-line summary ----------------------------------------------------
    # Design Timing Summary table: header line, dashes line, values line.
    set ts [report_timing_summary -no_header -no_detailed_paths -return_string]
    if {![regexp {WNS\(ns\)[^\n]*\n[^\n]*\n\s*(\S+)\s+(\S+)\s+\S+\s+\S+\s+(\S+)\s+(\S+)} \
              $ts -> wns tns whs ths]} {
        error "Could not parse Design Timing Summary"
    }
    set ur  [report_utilization -return_string]
    set lut [util_field $ur {Slice LUTs}]
    set lutram [util_field $ur {LUT as Memory}]
    set ff  [util_field $ur {Slice Registers}]
    set bram [util_field $ur {Block RAM Tile}]
    set dsp [util_field $ur {DSPs}]
    set fmax [format %.1f [expr {1000.0 / ($period - $wns)}]]

    set csv [file join $BUILD ooc_summary.csv]
    set new [expr {![file exists $csv]}]
    set fh [open $csv a]
    if {$new} { puts $fh "period_ns,target_mhz,wns_ns,tns_ns,whs_ns,ths_ns,est_fmax_mhz,lut,lutram,ff,bram_tile,dsp" }
    puts $fh [join [list $p [format %.1f [expr {1000.0/$period}]] $wns $tns $whs $ths $fmax $lut $lutram $ff $bram $dsp] ,]
    close $fh

    puts "\n>>> ${p} ns : WNS=$wns  TNS=$tns  WHS=$whs  est.Fmax=${fmax} MHz  LUT=$lut (LUTRAM $lutram)  FF=$ff  BRAM=$bram  DSP=$dsp\n"
}

foreach P $PERIODS { run_ooc $P }
