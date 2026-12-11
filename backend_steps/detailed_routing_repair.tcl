set script_dir [file dirname [info script]]
source "$::env(SCRIPTS_DIR)/openroad/common/io.tcl"
source "$::env(SCRIPTS_DIR)/openroad/common/resizer.tcl"
source "$script_dir/drt_common.tcl"
read_current_odb

# Replay antenna diodes captured from the first detailed route.
set ::DRV_DIODES [list]
source "$::env(DRV_DIODE_TCL)"
set block [ord::get_db_block]
foreach spec $::DRV_DIODES {
    set name [dict get $spec name]
    set master [dict get $spec master]
    set x [dict get $spec x]
    set y [dict get $spec y]
    set orient [dict get $spec orient]
    set status [dict get $spec status]
    set net_name [dict get $spec net]
    set diode_master ""
    foreach lib [[ord::get_db] getLibs] {
        set candidate [$lib findMaster $master]
        if {$candidate ne "" && $candidate ne "NULL"} {
            set diode_master $candidate
            break
        }
    }
    if {$diode_master eq "" || $diode_master eq "NULL"} {
        error "Diode master $master not found"
    }
    set inst [odb::dbInst_create $block $diode_master $name]
    $inst setLocation $x $y
    $inst setOrient $orient
    $inst setPlacementStatus $status
    set net [$block findNet $net_name]
    if {$net eq "" || $net eq "NULL"} {
        error "Antenna net $net_name not found in clean post-GRT database"
    }
    odb::dbITerm_connect [$inst findITerm DIODE] $net
    puts "REPLAYED_ANTENNA=$name/$master/$net_name"
}

set_propagated_clock [all_clocks]
set_dont_touch_objects
source "$::env(SCRIPTS_DIR)/openroad/common/set_rc.tcl"
source "$::env(SCRIPTS_DIR)/openroad/common/set_routing_layers.tcl"
source "$::env(SCRIPTS_DIR)/openroad/common/set_layer_adjustments.tcl"
set_macro_extension $::env(GRT_MACRO_EXTENSION)
global_route -congestion_iterations 50 -verbose -allow_congestion
read_spef "$::env(DRV_FIRST_SPEF)"
est::set_parasitics_src detailed_routing

# Keep the tighter PNR slew/cap constraints, but use the actual signoff fanout
# limit for this detailed-parasitics pass.  With the PNR-only fanout=8
# overconstraint, repair_design splits an already buffered net and then tries
# to repair the new, not-yet-globally-routed subnet in the same pass.  In this
# OpenROAD version that can mix loads from different dbNets and abort with
# ODB-1200.  Fanout=10 is the signoff constraint, not a signoff relaxation.
set signoff_sdc_path [file normalize "$script_dir/../src/signoff.sdc"]
set signoff_sdc_file [open $signoff_sdc_path r]
set signoff_sdc_text [read $signoff_sdc_file]
close $signoff_sdc_file
if {![regexp -line {^set_max_fanout\s+([0-9.]+)\s+\[current_design\]} \
        $signoff_sdc_text -> signoff_max_fanout]} {
    error "Cannot read signoff max_fanout from $signoff_sdc_path"
}
set repair_max_fanout [expr {$signoff_max_fanout - 0.5}]
puts "DRV_DETAILED_REPAIR_FANOUT=$repair_max_fanout SIGNOFF_FANOUT=$signoff_max_fanout PNR_OVERCONSTRAINT=$::env(MAX_FANOUT_CONSTRAINT)"
set_max_fanout $repair_max_fanout [current_design]
repair_design -verbose -max_wire_length 0 -slew_margin 20 -cap_margin 20
set_max_fanout $::env(MAX_FANOUT_CONSTRAINT) [current_design]

# repair_design skips clock nets; split the root and then repair its child nets.
set clk_root [get_nets clknet_0_clk]
if {[llength $clk_root] != 1} {
    error "Expected exactly one clknet_0_clk net"
}
rsz::repair_net_cmd $clk_root 0 20 20
source "$::env(SCRIPTS_DIR)/openroad/common/dpl.tcl"
unset_dont_touch_objects
# repair_design may split existing nets and create new buffers.  Rebuild the
# complete global-routing guides from the repaired database instead of ending
# a stale incremental transaction that does not contain the new topology.
global_route -congestion_iterations 50 -verbose -allow_congestion

estimate_parasitics -global_routing
set root_loads [get_pins -of_objects [get_nets clknet_0_clk] -filter "direction == input"]
foreach load_pin $root_loads {
    set load_cell [get_cells -of_objects $load_pin]
    set load_output [get_pins -of_objects $load_cell -filter "direction == output"]
    set child_net [get_nets -of_objects $load_output]
    puts "CLOCK_CHILD_REPAIR=[get_full_name $child_net]"
    rsz::repair_net_cmd $child_net 0 20 20
}
source "$::env(SCRIPTS_DIR)/openroad/common/dpl.tcl"
unset_dont_touch_objects
global_route -congestion_iterations 50 -verbose -allow_congestion

# Targeted repair from the final-routed DRV report.  These pins all belong to
# the slow-corner transition chain measured in the previous identical-topology
# experiment.  Missing names are reported instead of being silently ignored;
# the final signoff still decides whether the repair is complete.
estimate_parasitics -global_routing
set drv_target_pins [list \
    _4085_/B1 fanout142/A fanout140/A _3850_/Y \
    wire645/A fanout99/A load_slew646/X _6640_/Q]
set drv_target_nets [dict create]
foreach pin_name $drv_target_pins {
    if {[catch {get_pins $pin_name} pin_obj] || [llength $pin_obj] != 1} {
        puts "DRV_TARGET_PIN_MISSING=$pin_name"
        continue
    }
    foreach net_obj [get_nets -of_objects $pin_obj] {
        dict set drv_target_nets [get_full_name $net_obj] $net_obj
    }
}
foreach net_name [dict keys $drv_target_nets] {
    puts "DRV_TARGET_REPAIR=$net_name"
    rsz::repair_net_cmd [dict get $drv_target_nets $net_name] 0 20 20
}
source "$::env(SCRIPTS_DIR)/openroad/common/dpl.tcl"
unset_dont_touch_objects
global_route -congestion_iterations 50 -verbose -allow_congestion
write_guide "$::env(STEP_DIR)/after_grt.guide"

setup_drt
run_drt_pass final_route

# Diagnostic-only DRV reports after final detailed routing.  The pinned
# OpenSTA version determines which report options are accepted, so failures
# here are exported to the log without hiding the normal signoff checkers.
if {[catch {
    set final_spef "$::env(STEP_DIR)/final_route.max.spef"
    set rcx_rules "$::env(PDK_ROOT)/$::env(PDK)/libs.tech/openlane/rules.openrcx.$::env(PDK).max.calibre"
    extract_parasitics -ext_model_file $rcx_rules -lef_res
    write_spef $final_spef
    read_spef $final_spef
    if {![regexp -line {^set_max_transition\s+([0-9.]+)\s+\[current_design\]} \
            $signoff_sdc_text -> signoff_max_transition]} {
        error "Cannot read signoff max_transition from $signoff_sdc_path"
    }
    if {![regexp -line {^set_max_capacitance\s+([0-9.]+)\s+\[current_design\]} \
            $signoff_sdc_text -> signoff_max_capacitance]} {
        error "Cannot read signoff max_capacitance from $signoff_sdc_path"
    }
    puts "DRV_DIAG_SIGNOFF_LIMITS=transition:$signoff_max_transition cap:$signoff_max_capacitance fanout:$signoff_max_fanout"
    set_max_transition $signoff_max_transition [current_design]
    set_max_capacitance $signoff_max_capacitance [current_design]
    set_max_fanout $signoff_max_fanout [current_design]
} diagnostic_error]} {
    puts "DRV_DIAG_PARASITICS_ERROR=$diagnostic_error"
} else {
    foreach diag_command [list \
        {report_check_types -max_slew -max_fanout -violators} \
        {report_constraint -all_violators -verbose}] {
        puts "DRV_DIAG_COMMAND=$diag_command"
        if {[catch {eval $diag_command} report_error]} {
            puts "DRV_DIAG_REPORT_ERROR=$report_error"
        } else {
            puts "DRV_DIAG_REPORT_COMPLETE=$diag_command"
        }
    }
}
set_max_transition $::env(MAX_TRANSITION_CONSTRAINT) [current_design]
set_max_capacitance $::env(MAX_CAPACITANCE_CONSTRAINT) [current_design]
set_max_fanout $::env(MAX_FANOUT_CONSTRAINT) [current_design]
write_views
