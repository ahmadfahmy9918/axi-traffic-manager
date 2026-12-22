# =============================================================================
# impl_reports.tcl - post-implementation reports for the AXI4 Traffic Manager
#
# Opens an implemented run and writes the report set used in docs/reports/,
# plus summary.txt with the headline numbers for the README.
#
# Usage, Vivado Tcl console with the project open:
#     source scripts/impl_reports.tcl
#         Defines atm_impl_reports and runs it once with defaults:
#         run impl_1, output in <project dir>/reports/<run>_<date>_<time>/.
#     atm_impl_reports -dir docs/reports/6_option_b_143mhz
#     atm_impl_reports -run impl_2 -dir /tmp/rpt -force
#         Call it again with options. -dir is relative to Vivado's current
#         directory (pwd); the script prints the absolute path.
#
#     To source without running it:
#         set ::atm_no_autorun 1; source scripts/impl_reports.tcl
#
# Usage, batch mode:
#     vivado -mode batch -source scripts/impl_reports.tcl \
#            -tclargs <project.xpr> [-run impl_1] [-dir <path>] [-force]
#
# Options:
#     -run   <name>    implementation run (default impl_1)
#     -dir   <path>    output directory (default as above)
#     -cell  <name>    traffic manager instance (default: the single
#                      hierarchical cell named *axi_traffic_manager_0)
#     -force           write into a directory that already holds reports
#
# Freshness checks (warnings only, reports are still written):
#     - the run, or the IP's own synthesis run, is out of date;
#     - the netlist has no Option B latency registers (*ar_bus_hs_q*),
#       which means it was built from RTL older than the repo.
# =============================================================================

namespace eval ::atm_rpt {}

proc ::atm_rpt::util_field {rpt label} {
    # "Used" column of one row of report_utilization.
    if {[regexp -line "^\\|\\s*${label}\\*?\\s*\\|\\s*(\[0-9.\]+)" $rpt -> v]} {
        return $v
    }
    return NA
}

proc ::atm_rpt::timing_summary_fields {ts} {
    # Design Timing Summary table: header line, dashes line, values line.
    # Returns {WNS TNS WHS THS}.
    if {![regexp {WNS\(ns\)[^\n]*\n[^\n]*\n\s*(\S+)\s+(\S+)\s+\S+\s+\S+\s+(\S+)\s+(\S+)} \
              $ts -> wns tns whs ths]} {
        error "impl_reports: could not parse the Design Timing Summary"
    }
    return [list $wns $tns $whs $ths]
}

proc ::atm_rpt::worst_slack {args} {
    # Slack of the worst setup path matching the get_timing_paths arguments,
    # or NA when no path matches.
    set p [get_timing_paths -setup -max_paths 1 -nworst 1 {*}$args]
    if {[llength $p] == 0} { return NA }
    return [get_property SLACK $p]
}

proc ::atm_rpt::path_ends {args} {
    # "startpoint -> endpoint" of the worst setup path matching the arguments.
    set p [get_timing_paths -setup -max_paths 1 -nworst 1 {*}$args]
    if {[llength $p] == 0} { return NA }
    return "[get_property STARTPOINT_PIN $p] -> [get_property ENDPOINT_PIN $p]"
}

proc ::atm_rpt::fmt_slack {s} {
    if {$s eq "NA" || ![string is double -strict $s]} { return $s }
    return [format %+.3f $s]
}

proc atm_impl_reports {args} {
    # ---- options -------------------------------------------------------------
    set run   impl_1
    set dir   ""
    set cell  ""
    set force 0
    for {set i 0} {$i < [llength $args]} {incr i} {
        set a [lindex $args $i]
        switch -exact -- $a {
            -run   { set run  [lindex $args [incr i]] }
            -dir   { set dir  [lindex $args [incr i]] }
            -cell  { set cell [lindex $args [incr i]] }
            -force { set force 1 }
            default {
                error "atm_impl_reports: unknown option '$a'\
                       (expected -run, -dir, -cell, -force)"
            }
        }
    }

    set warnings {}

    # ---- run state -----------------------------------------------------------
    set r [get_runs -quiet $run]
    if {[llength $r] == 0} {
        error "atm_impl_reports: no run named '$run' in this project"
    }
    set status  [get_property STATUS $r]
    set refresh [get_property NEEDS_REFRESH $r]
    if {$refresh} {
        lappend warnings "Run $run is out of date (NEEDS_REFRESH = 1). Its\
            results predate a source or IP change. Reset and rerun it."
    }
    foreach ipr [get_runs -quiet -filter {IS_SYNTHESIS && NAME =~ *traffic_manager*}] {
        if {[get_property NEEDS_REFRESH $ipr]} {
            lappend warnings "IP synthesis run $ipr is out of date."
        }
    }

    # ---- open the implemented design ----------------------------------------
    # Always reload from disk: a copy already open in the GUI goes stale when
    # the run is redone.
    if {[lsearch -exact [get_designs -quiet] $run] >= 0} {
        current_design $run
        close_design
    }
    open_run $run

    # ---- locate the traffic manager -----------------------------------------
    if {$cell eq ""} {
        set atm [get_cells -hier -quiet \
                     -filter {NAME =~ *axi_traffic_manager_0 && IS_PRIMITIVE == 0}]
    } else {
        set atm [get_cells -quiet $cell]
    }
    if {[llength $atm] != 1} {
        error "atm_impl_reports: expected one traffic manager cell, found\
               [llength $atm] ('$atm'). Pass -cell <hierarchical name>."
    }

    # ---- output directory ---------------------------------------------------
    if {$dir eq ""} {
        set dir [file join [get_property DIRECTORY [current_project]] reports \
                     "${run}_[clock format [clock seconds] -format %Y%m%d_%H%M]"]
    }
    set dir [file normalize $dir]
    if {[file exists [file join $dir timing_summary.rpt]] && !$force} {
        error "atm_impl_reports: $dir already has reports. Use -force to\
               overwrite or choose another -dir."
    }
    file mkdir $dir
    puts "atm_impl_reports: run $run ($status), cell $atm"
    puts "atm_impl_reports: writing to $dir"

    # ---- report set (file names match docs/reports/) ------------------------
    set atm_seq   [get_cells -hier -quiet -filter "NAME =~ ${atm}/* && IS_SEQUENTIAL"]
    set atm_np    [get_cells -hier -quiet -filter \
                       "NAME =~ ${atm}/* && IS_SEQUENTIAL && NAME !~ *atm_perf_counters_inst*"]
    set atm_pins  [get_pins -quiet ${atm}/*]

    report_timing_summary -max_paths 10 -file [file join $dir timing_summary.rpt]
    report_utilization -cells $atm      -file [file join $dir atm_utilization.rpt]
    report_utilization -hierarchical -hierarchical_depth 3 \
                                        -file [file join $dir system_utilization_hier.rpt]
    report_timing -setup -max_paths 20 -nworst 1 -unique_pins \
                                        -file [file join $dir top20_paths.rpt]
    report_timing -hold  -max_paths 20 -nworst 1 -unique_pins \
                                        -file [file join $dir top20_hold_paths.rpt]
    report_timing -to $atm_seq -setup -max_paths 20 -nworst 1 -unique_pins \
                                        -file [file join $dir atm_internal_paths.rpt]
    report_timing -through $atm_pins -setup -max_paths 20 -nworst 1 -unique_pins \
                                        -file [file join $dir atm_boundary_paths.rpt]
    report_timing -to $atm_np -setup -max_paths 20 -nworst 1 -unique_pins \
                                        -file [file join $dir atm_paths_excl_perf_counters.rpt]
    if {[catch {report_ip_status -file [file join $dir ip_status.rpt]} e]} {
        puts "atm_impl_reports: report_ip_status skipped ($e)"
    }

    # ---- headline numbers ---------------------------------------------------
    lassign [::atm_rpt::timing_summary_fields \
                 [report_timing_summary -no_header -no_detailed_paths -return_string]] \
        wns tns whs ths

    set ur [report_utilization -cells $atm -return_string]
    set lut    [::atm_rpt::util_field $ur {Slice LUTs}]
    set lutram [::atm_rpt::util_field $ur {LUT as Memory}]
    set ff     [::atm_rpt::util_field $ur {Slice Registers}]
    set f7     [::atm_rpt::util_field $ur {F7 Muxes}]
    set slices [::atm_rpt::util_field $ur {Slice}]
    set bram   [::atm_rpt::util_field $ur {Block RAM Tile}]
    set dsp    [::atm_rpt::util_field $ur {DSPs}]

    set s_int  [::atm_rpt::worst_slack -to $atm_seq]
    set s_np   [::atm_rpt::worst_slack -to $atm_np]
    set s_bnd  [::atm_rpt::worst_slack -through $atm_pins]

    # Clock of the IP, from its worst internal path.
    set clk_txt NA
    set wp [get_timing_paths -setup -max_paths 1 -to $atm_seq]
    if {[llength $wp]} {
        set clk [get_property ENDPOINT_CLOCK $wp]
        set per [get_property PERIOD [get_clocks $clk]]
        set clk_txt [format "%s, %.3f ns (%.3f MHz)" $clk $per [expr {1000.0 / $per}]]
    }

    # Option B signature: registered egress AR/AW handshake.
    set optb [llength [get_cells -hier -quiet \
                           -filter "NAME =~ ${atm}/* && NAME =~ *ar_bus_hs_q*"]]
    if {$optb == 0} {
        lappend warnings "No *ar_bus_hs_q* register in the traffic manager. This\
            netlist predates the Option B latency change: repackage the IP,\
            upgrade it in the block design, and rerun synthesis and implementation."
    }

    set lines [list \
        "run              $run   status: $status   needs_refresh: $refresh" \
        "atm cell         $atm" \
        "clock            $clk_txt" \
        "" \
        "system timing    WNS [::atm_rpt::fmt_slack $wns] ns   TNS $tns ns   WHS [::atm_rpt::fmt_slack $whs] ns   THS $ths ns" \
        "atm setup slack  into IP [::atm_rpt::fmt_slack $s_int] ns   excl. perf counters [::atm_rpt::fmt_slack $s_np] ns   through boundary [::atm_rpt::fmt_slack $s_bnd] ns" \
        "worst system     [::atm_rpt::path_ends]" \
        "worst into IP    [::atm_rpt::path_ends -to $atm_seq]" \
        "atm utilization  LUT $lut (LUTRAM $lutram)   FF $ff   F7 $f7   slices $slices   BRAM tiles $bram   DSP $dsp" \
        "option B regs    [expr {$optb ? "present ($optb cells)" : "MISSING"}]" \
    ]
    if {[llength $warnings]} {
        lappend lines ""
        foreach w $warnings { lappend lines "WARNING: $w" }
    }

    set fh [open [file join $dir summary.txt] w]
    foreach l $lines { puts $fh $l }
    close $fh

    puts ""
    foreach l $lines { puts "  $l" }
    puts ""
    puts "atm_impl_reports: done. Reports in $dir"
    return $dir
}

# ---- entry point -------------------------------------------------------------
# Batch mode: first argument is the .xpr, the rest are options.
if {[info exists ::argv] && [llength $::argv] > 0 &&
    [string match *.xpr [lindex $::argv 0]]} {
    open_project [lindex $::argv 0]
    atm_impl_reports {*}[lrange $::argv 1 end]
} elseif {![info exists ::atm_no_autorun] || !$::atm_no_autorun} {
    atm_impl_reports
}
