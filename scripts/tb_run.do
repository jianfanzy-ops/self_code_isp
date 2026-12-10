#==============================================================================
# tb_run.do : collect the sources automatically, compile, simulate
#
#   - every *.sv / *.v below the source roots that declares a design unit
#     (module, package, interface, program, primitive) is compiled; new RTL files
#     only have to be put below ../isp_color_bench, this script is not changed for them
#   - files that declare a package are found by their content and compiled FIRST,
#     wherever they are and whatever they are called (import needs the package
#     to be in the library already, this is the only real order dependency)
#   - files without a design unit are headers (define_isp.sv, isp_config.sv ...):
#     NOT compiled, only reached by `include; so are every file in a directory named
#     "include" and every file matching EXCLUDE_FILES
#   - every directory below the source roots is an include directory, so
#     `include "x.sv", `include "./include/x.sv" and `include "./../x.sv" all resolve
#   - the testbench: ../tb/<TB_TOP>.sv, TB_TOP from local_paths.do; without it the
#     only ../tb/*.sv is used
#   - the generated list is written to compile_auto.f (look there when a file is missing)
#   - a source that declares module glbl (../tb/tb_rtl/glbl.v, needed by the Xilinx
#     unisims such as DSP48E2) is loaded as a second top beside the testbench
#   - cases: TB_CASES (local_paths.do) lists the cases of ../tb/tb_case/ to run, each with
#     its own vsim arguments; compiled once, then one simulation per case, a summary at
#     the end; images of a case go to ../pic/out/<case>/. Without TB_CASES: one run, no case
#
# This script is not changed:
#   - image, frame count, handshake mode and the DUT are set in the testbench (../tb/)
#   - machine dependent paths and the testbench top are in local_paths.do (copy of local_paths_example.do)
#   - simulation libraries are in sim_libs.do                             (copy of sim_libs_example.do)
#==============================================================================

#------------------------------------------------------------------------------
# settings
#------------------------------------------------------------------------------
set SRC_ROOTS     {../isp_color_bench ../tb/tb_rtl ../tb/tb_case}
# the scripts are always in scripts/ beside tb/ and pic/.
# The directory of this .do file is the current directory: Questa must be started
# there (run_img_sim.bat does it). "info script" is not used on purpose, inside
# "vsim -do" it returns a directory of the Questa installation.
set DO_DIR        .
if {![file exists [file join $DO_DIR tb_run.do]]} {
    error "run this script from its own directory (cd there first, or use run_img_sim.bat). Current directory: [pwd]"
}
set TB_DIR        [file join $DO_DIR .. tb]
set OUT_DIR       [file join $DO_DIR .. pic out]
set DEFINES       {SIMULATION}

# directories whose files are headers (never compiled as a source)
set HEADER_DIRS   {include}
# file name patterns that must not be compiled, even when they declare a design unit
set EXCLUDE_FILES {}

#------------------------------------------------------------------------------
# NOT set here, so this script is the same for everybody:
#
#   local_paths.do (copy of local_paths_example.do, not handed on)
#       QUESTA_BIN  : folder of vsim.exe, only read by run_img_sim.bat
#       TB_TOP      : testbench top to simulate, file ../tb/<TB_TOP>.sv
#       TB_CASES    : cases to run, one per line: {<case> <vsim arguments of this case>}
#   sim_libs.do    (copy of sim_libs_example.do, not handed on)
#       SIM_LIBS    : precompiled simulation libraries the DUT needs (vendor IP, primitives),
#                     a library name (searched in SIM_LIB_DIR) or the full path of a library
#       SIM_LIB_DIR : folder that holds the libraries given by name;
#                     when not set there, the environment variable SIM_LIB_DIR is used
# Both files are optional: without TB_TOP the only ../tb/*.sv is used, without
# sim_libs.do no library is added.
#------------------------------------------------------------------------------
set TB_TOP      {}
set TB_CASES    {}
set SIM_LIBS    {}
set SIM_LIB_DIR {}

foreach f {local_paths.do sim_libs.do} {
    set p [file join $DO_DIR $f]
    if {[file exists $p]} {
        puts "settings from: $p"
        source $p
    }
}
if {$SIM_LIB_DIR eq "" && [info exists env(SIM_LIB_DIR)]} { set SIM_LIB_DIR $env(SIM_LIB_DIR) }

# testbench top: TB_TOP, or the only testbench in ../tb/
set tb_all {}
foreach f [lsort [glob -nocomplain -types f -directory $TB_DIR *.sv]] {
    lappend tb_all [file rootname [file tail $f]]
}
if {$TB_TOP eq ""} {
    if {[llength $tb_all] == 1} {
        set TB_TOP [lindex $tb_all 0]
    } else {
        error "TB_TOP is not set and ../tb/ has [llength $tb_all] testbenches: $tb_all\n\
Copy local_paths_example.do to local_paths.do and set TB_TOP to one of them."
    }
}
set TB_FILES [list [file join $TB_DIR $TB_TOP.sv]]
puts "testbench top: $TB_TOP"

# every library: a path (contains /, missing ones are skipped below), or a name below SIM_LIB_DIR
set lib_dirs {}
foreach l $SIM_LIBS {
    if {[string first / $l] >= 0 || [file isdirectory $l]} {
        lappend lib_dirs $l
    } elseif {$SIM_LIB_DIR eq "" || ![file isdirectory $SIM_LIB_DIR]} {
        error "simulation library '$l' is given by name, but SIM_LIB_DIR is not set or not found: '$SIM_LIB_DIR'.\n\
Set SIM_LIB_DIR in sim_libs.do (copy of sim_libs_example.do), or the environment variable SIM_LIB_DIR."
    } else {
        lappend lib_dirs [file join $SIM_LIB_DIR $l]
    }
}

#------------------------------------------------------------------------------
# helpers
#------------------------------------------------------------------------------
proc is_excluded_file {f} {
    global EXCLUDE_FILES
    foreach p $EXCLUDE_FILES {
        if {[string match $p [file tail $f]]} { return 1 }
    }
    return 0
}

proc read_file {f} {
    set fd [open $f r]
    fconfigure $fd -encoding binary
    set txt [read $fd]
    close $fd
    return $txt
}

# 1: the file declares a package (a line starting with "package <name>")
proc has_package {txt} {
    return [regexp -line {^\s*package\s+\w+} $txt]
}

# 1: the file declares a design unit; a file without one is a header
proc has_design_unit {txt} {
    return [regexp -line {^\s*(module|macromodule|package|interface|program|primitive)\s+\w+} $txt]
}

# walk one directory tree: packages go to pkg_list, other sources to src_list,
# headers to hdr_list, every directory goes to inc_list
proc collect {dir pkg_name src_name hdr_name inc_name} {
    global HEADER_DIRS
    upvar $pkg_name pkg_list
    upvar $src_name src_list
    upvar $hdr_name hdr_list
    upvar $inc_name inc_list

    lappend inc_list $dir
    set is_header_dir [expr {[lsearch -exact $HEADER_DIRS [file tail $dir]] >= 0}]
    foreach f [lsort [glob -nocomplain -types f -directory $dir *.sv *.v]] {
        set txt [read_file $f]
        if {$is_header_dir || [is_excluded_file $f] || ![has_design_unit $txt]} {
            lappend hdr_list $f
        } elseif {[has_package $txt]} {
            lappend pkg_list $f
        } else {
            lappend src_list $f
        }
    }
    foreach d [lsort [glob -nocomplain -types d -directory $dir *]] {
        collect $d pkg_list src_list hdr_list inc_list
    }
}

#------------------------------------------------------------------------------
# collect
#------------------------------------------------------------------------------
set pkg_list {}
set src_list {}
set hdr_list {}
set inc_list {}
foreach root $SRC_ROOTS {
    if {![file isdirectory $root]} {
        error "source root not found: $root"
    }
    collect $root pkg_list src_list hdr_list inc_list
}
foreach f $TB_FILES {
    if {![file exists $f]} {
        error "testbench file not found: $f (testbenches in ../tb/: $tb_all)"
    }
    lappend src_list $f
    lappend inc_list [file dirname $f]
}
# glbl of the Xilinx unisims: a second top when a source declares it
set glbl_top {}
foreach f $src_list {
    if {[regexp -line {^\s*module\s+glbl\y} [read_file $f]]} {
        set glbl_top work.glbl
        puts "glbl found, loaded as a second top: $f"
    }
}
# packages first
set src_list [concat $pkg_list $src_list]
foreach f $pkg_list { puts "package file, compiled first: $f" }
foreach f $hdr_list { puts "header, not compiled: $f" }

# two files with the same name usually mean the same module twice: the later one
# silently replaces the earlier one in the library, so only warn here
array unset seen
foreach f $src_list {
    set t [file tail $f]
    if {[info exists seen($t)]} {
        puts "WARNING: same file name twice: $seen($t)  and  $f"
    } else {
        set seen($t) $f
    }
}

# write the file list
set fd [open compile_auto.f w]
foreach d [lsort -unique $inc_list] { puts $fd "+incdir+$d" }
foreach m $DEFINES                  { puts $fd "+define+$m" }
foreach f $src_list                 { puts $fd $f }
close $fd
puts "compile_auto.f: [llength $pkg_list] package files, [llength $src_list] files in total, [llength $hdr_list] headers, [llength [lsort -unique $inc_list]] include directories"

#------------------------------------------------------------------------------
# compile
#------------------------------------------------------------------------------
quit -sim
catch {.main clear}

if {[file exists work]} {
    file delete -force work
}
vlib work
vmap work work

# -sfcu: every file is its own compilation unit, nothing leaks from one file to
#        the next, so the result does not depend on the compile order
# -suppress 13314: "Defaulting port kind to var rather than wire", hides the real messages
vlog -sv -sfcu -suppress 13314 -work work -f compile_auto.f

#------------------------------------------------------------------------------
# simulate
#------------------------------------------------------------------------------
# output folder of the saved frames (the testbench writes ../pic/out/dut_out_f<n>.bmp)
file mkdir $OUT_DIR

set vsim_cmd [list vsim -L work]

# simulation libraries: map the logical name (= folder name), then search it
foreach d $lib_dirs {
    set l [file tail $d]
    if {[file isdirectory $d]} {
        vmap $l $d
        lappend vsim_cmd -L $l
    } else {
        puts "WARNING: simulation library not found, skipped: $d"
    }
}

# -onfinish stop: $finish / $fatal stop the run, so the next case still starts
lappend vsim_cmd -voptargs=+acc -onfinish stop

if {[llength $TB_CASES] == 0} {
    eval [concat $vsim_cmd work.$TB_TOP $glbl_top]
    run -all
} else {
    # one simulation per case, the result is read from the testbench variables
    set summary {}
    foreach c $TB_CASES {
        set name [lindex $c 0]
        set args [lrange $c 1 end]
        set out  [file join $OUT_DIR $name]
        file mkdir $out
        puts "==== case $name: $args"
        quit -sim
        if {[catch {eval [concat $vsim_cmd [list -GTB_CASE=$name +OUT_DIR=$out] $args work.$TB_TOP $glbl_top]} msg]} {
            lappend summary [list $name "LOAD_FAIL"]
            continue
        }
        run -all
        # unsigned: a 1-bit variable read as decimal is -1
        set done [examine -radix unsigned /$TB_TOP/test_complete]
        set pass [examine -radix unsigned /$TB_TOP/case_pass]
        set errs [examine -radix unsigned /$TB_TOP/case_err]
        if {$done != 1} {
            set res "FAIL (did not finish)"
        } elseif {$pass == 1} {
            set res "PASS"
        } else {
            set res "FAIL ($errs errors)"
        }
        lappend summary [list $name $res]
    }
    quit -sim
    puts "==== cases: [llength $TB_CASES]"
    foreach s $summary { puts [format "  %-16s %s" [lindex $s 0] [lindex $s 1]] }
}
