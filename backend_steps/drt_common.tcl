proc drt_run_pass {label i args} {
    set directory "$::env(STEP_DIR)/$label/drt-run-$i"
    file mkdir $directory
    set output_drc "-output_drc $directory/$::env(DESIGN_NAME).drc"
    log_cmd detailed_route {*}$args {*}$output_drc
    if {$::env(DRT_SAVE_SNAPSHOTS)} {
        foreach snapshot [glob -nocomplain $::env(STEP_DIR)/drt_iter*.odb] {
            file rename -force $snapshot $directory/[file tail $snapshot]
        }
    }
    foreach drc_file [glob -nocomplain $directory/*.drc] {
        file copy -force $drc_file $::env(STEP_DIR)/$label/[file tail $drc_file]
    }
    write_db $directory/$::env(DESIGN_NAME).odb
}

proc run_drt_pass {label} {
    set drc_report_iter_step_arg ""
    if {[info exists ::env(DRT_SAVE_DRC_REPORT_ITERS)]} {
        set drc_report_iter_step_arg "-drc_report_iter_step $::env(DRT_SAVE_DRC_REPORT_ITERS)"
    }
    set drt_args [list]
    lappend drt_args -droute_end_iter $::env(DRT_OPT_ITERS)
    lappend drt_args -or_seed 42
    lappend drt_args -verbose 1
    lappend drt_args {*}$drc_report_iter_step_arg

    puts "DRV_DRT_START=$label"
    set i 0
    drt_run_pass $label $i {*}$drt_args
    incr i

    if {![info exists ::env(DIODE_CELL)]} {
        puts "Skipping post-DRT antenna repair: DIODE_CELL not set"
    } elseif {$::env(DRT_ANTENNA_REPAIR_ITERS) != 0} {
        set diode_cell [lindex [split $::env(DIODE_CELL) "/"] 0]
        set arg_list [list]
        lappend arg_list $diode_cell
        lappend arg_list -ratio_margin $::env(GRT_ANTENNA_REPAIR_MARGIN)
        append_if_flag arg_list GRT_ALLOW_CONGESTION -allow_congestion
        append_if_flag arg_list DRT_ANTENNA_REPAIR_JUMPER_ONLY -jumper_only
        append_if_flag arg_list DRT_ANTENNA_REPAIR_DIODE_ONLY -diode_only

        while {$i <= $::env(DRT_ANTENNA_REPAIR_ITERS) && [log_cmd check_antennas]} {
            puts "DRV_ANTENNA_REPAIR=$label/$i"
            set diodes_inserted [log_cmd repair_antennas {*}$arg_list]
            if {$diodes_inserted || $::env(DRT_ANTENNA_REPAIR_JUMPER_ONLY)} {
                drt_run_pass $label $i {*}$drt_args
            } else {
                puts "No diodes inserted. Ending antenna repair iterations."
                break
            }
            incr i
        }
    }
    if {[log_cmd check_antennas]} {
        error "Antenna violations remain after $label"
    }
    file copy -force "$::env(STEP_DIR)/$label/$::env(DESIGN_NAME).drc" \
        "$::env(STEP_DIR)/$::env(DESIGN_NAME).drc"
    puts "DRV_DRT_DONE=$label"
}

proc setup_drt {} {
    if {[info exists ::env(NON_DEFAULT_RULES)]} {
        dict for {ndr_name values} $::env(NON_DEFAULT_RULES) {
            dict with values {
                if {$via eq "None"} {
                    create_ndr -name $ndr_name -width $width -spacing $spacing
                } else {
                    create_ndr -name $ndr_name -width $width -spacing $spacing -via $via
                }
            }
        }
    }
    if {[info exists ::env(DRT_ASSIGN_NDR)]} {
        dict for {net_regex ndr_name} $::env(DRT_ASSIGN_NDR) {
            if {$net_regex != {^$}} {
                set odb_nets [$::block getNets]
                foreach net $odb_nets {
                    set net_name [odb::dbNet_getName $net]
                    if {[regexp "$net_regex" $net_name full]} {
                        assign_ndr -ndr $ndr_name -net $net_name
                    }
                }
            }
        }
    }
    set_thread_count $::env(DRT_THREADS)
    if {$::env(DRT_SAVE_SNAPSHOTS)} {
        set_debug_level DRT snapshot 1
        detailed_route_debug -snapshot_dir "$::env(STEP_DIR)"
    }
}
