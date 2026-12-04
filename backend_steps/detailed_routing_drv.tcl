set script_dir [file dirname [info script]]
source "$::env(SCRIPTS_DIR)/openroad/common/io.tcl"
source "$::env(SCRIPTS_DIR)/openroad/common/resizer.tcl"
source "$script_dir/drt_common.tcl"
read_current_odb

# Record the clean post-GRT instances so antenna additions can be replayed.
set initial_instances [dict create]
set block [ord::get_db_block]
foreach inst [$block getInsts] {
    dict set initial_instances [$inst getName] 1
}

setup_drt
set_propagated_clock [all_clocks]
set_dont_touch_objects
source "$::env(SCRIPTS_DIR)/openroad/common/set_rc.tcl"
source "$::env(SCRIPTS_DIR)/openroad/common/set_routing_layers.tcl"
source "$::env(SCRIPTS_DIR)/openroad/common/set_layer_adjustments.tcl"
set_macro_extension $::env(GRT_MACRO_EXTENSION)
global_route -congestion_iterations 50 -verbose -allow_congestion
run_drt_pass first_route

# Extract the actual first-pass detailed-route parasitics.
define_process_corner -ext_model_index 0 CURRENT_CORNER
set first_spef "$::env(STEP_DIR)/first_route.max.spef"
set rcx_rules "$::env(PDK_ROOT)/$::env(PDK)/libs.tech/openlane/rules.openrcx.$::env(PDK).max.calibre"
extract_parasitics -ext_model_file $rcx_rules -lef_res
write_spef $first_spef

# Emit the antenna additions as data, without hard-coded names or locations.
set diode_tcl "$::env(STEP_DIR)/antenna_replay.tcl"
set diode_file [open $diode_tcl w]
set diode_count 0
foreach inst [$block getInsts] {
    set name [$inst getName]
    if {[dict exists $initial_instances $name]} {
        continue
    }
    set master [[$inst getMaster] getName]
    if {![string match "*__diode_*" $master]} {
        continue
    }
    set iterm [$inst findITerm DIODE]
    set net [$iterm getNet]
    if {$net eq "" || $net eq "NULL"} {
        error "New antenna instance $name has no connected DIODE net"
    }
    lassign [$inst getLocation] x y
    set spec [dict create \
        name $name master $master x $x y $y \
        orient [$inst getOrient] status [$inst getPlacementStatus] \
        net [$net getName]]
    puts $diode_file "lappend ::DRV_DIODES [list $spec]"
    incr diode_count
}
close $diode_file
puts "CAPTURED_ANTENNAS=$diode_count"

# A clean post-GRT process is required for a complete, consistent GRoute.
set ::env(DRV_FIRST_SPEF) $first_spef
set ::env(DRV_DIODE_TCL) $diode_tcl
set repair_script "$script_dir/detailed_routing_repair.tcl"
puts "DRV_REPAIR_PROCESS_START"
exec openroad -no_init -no_splash -exit $repair_script >@ stdout 2>@ stderr
puts "DRV_REPAIR_PROCESS_DONE"
