# scripts/test_program_edge.tcl -- offline test of program_edge.tcl in a plain tclsh (no Vivado, no hw_server, no JTAG).
# Each case runs the real script in its own child interpreter with stubbed Vivado hw commands, stubbed exit and puts,
# and small fake .bit files in a temporary folder. Checked per case: exit code, result line, how often the device was
# programmed, which file was used, and that no flash command was called.
#   tclsh scripts/test_program_edge.tcl
# Last line: ALL PASS (n) or "k FAILED of n". Exit code 0 only if all pass.
set script [file normalize [file join [file dirname [info script]] program_edge.tcl]]
set tmpbase [expr {[info exists env(TEMP)] ? $env(TEMP) : "/tmp"}]
set tmp [file normalize [file join $tmpbase test_program_edge_[pid]]]
file mkdir $tmp

# ---- fake bitstreams
proc field {key text} { return [binary format a1Sa* $key [expr {[string length $text] + 1}] "$text\0"] }
proc make_bit {name part {cut 0}} {
    set data [string repeat "\xAA" 64]
    set h [binary format SH18S 9 0ff00ff00ff00ff000 1]
    append h [field a "edge_phase5;UserID=0XFFFFFFFF"] [field b $part] [field c 2026/12/27] [field d 12:00:00]
    append h [binary format a1I e [string length $data]]
    if {$cut} { set data [string range $data 0 9] }
    set path [file join $::tmp $name]
    set f [open $path wb]
    puts -nonewline $f $h$data
    close $f
    return $path
}
set good   [make_bit good.bit 7a50tftg256]
set b35    [make_bit basys3.bit 7a35tcpg236]
set b50csg [make_bit other_package.bit 7a50tcsg324]
set cut    [make_bit cut.bit 7a50tftg256 1]
set junk   [file join $tmp junk.bit]
set f [open $junk wb]; puts -nonewline $f "this is not a bitstream"; close $f
set txt    [file join $tmp notes.txt]
set f [open $txt wb]; puts -nonewline $f "text"; close $f

# ---- stubs, evaluated in every child interpreter
set stubs {
    set out ""; set opened ""; set programmed 0; set used ""; set flash 0; set jtag 0; set exit_code none
    rename puts {}
    proc puts {args} { append ::out [lindex $args end] "\n" }
    rename exit {}
    proc exit {{code 0}} { set ::exit_code $code; return -code error "stub exit $code" }
    proc open_hw_manager {args} { incr ::jtag }
    proc close_hw_manager {args} {}
    proc connect_hw_server {args} { incr ::jtag }
    proc disconnect_hw_server {args} {}
    proc get_hw_targets {args} { return [dict keys $::S(targets)] }
    proc open_hw_target {t} {
        if {$t in $::S(locked)} { error "target is in use by another client" }
        if {$::opened ne ""} { error "$::opened is still open" }
        set ::opened $t
    }
    proc close_hw_target {args} { set ::opened "" }
    proc devices {} { return [expr {$::opened eq "" ? {} : [dict get $::S(targets) $::opened]}] }
    proc get_hw_devices {args} { return [dict keys [devices]] }
    proc current_hw_device {d} {}
    proc refresh_hw_device {args} {}
    proc list_property {d} {
        return [list PART REGISTER.CONFIG_STATUS.BIT04_END_OF_STARTUP_(EOS)_STATUS REGISTER.CONFIG_STATUS.BIT14_DONE_PIN]
    }
    proc get_property {p d} {
        switch -glob -- $p {
            PART             { return [dict get [devices] $d] }
            *END_OF_STARTUP* { return [expr {$::programmed ? $::S(eos) : 0}] }
            *DONE_PIN        { return [expr {$::programmed ? $::S(done) : 0}] }
        }
        error "no property $p"
    }
    proc set_property {p v d} { if {$p eq "PROGRAM.FILE"} { set ::used $v } }
    proc program_hw_devices {args} {
        incr ::programmed
        if {$::S(progerr)} { error "Labtools 27-3165: End of startup status: LOW" }
    }
    foreach c {create_hw_cfgmem program_hw_cfgmem write_cfgmem boot_hw_device} { proc $c {args} { incr ::flash } }
}

set n 0
set nfail 0
proc report {ok name detail} {
    incr ::n
    if {!$ok} { incr ::nfail }
    puts "[expr {$ok ? {PASS} : {FAIL}}]  [format %-26s $name] $detail"
}

# want_prog = expected number of program_hw_devices calls; opts override done / eos / progerr / locked
proc run_case {name targets bit want_code want_text want_prog {opts {}}} {
    set i [interp create]
    interp eval $i $::stubs
    interp eval $i [list array set S [list targets $targets locked {} done 1 eos 1 progerr 0]]
    interp eval $i [list array set S $opts]
    interp eval $i [list set argv [list $bit]]
    interp eval $i {set argc 1}
    catch {interp eval $i [list source $::script]} err
    foreach v {out exit_code programmed used flash jtag} { set $v [interp eval $i [list set $v]] }
    interp delete $i
    set last [lindex [split [string trimright $out "\n"] "\n"] end]
    set prefix [expr {$want_code == 0 ? "PROGRAM_OK: " : "PROGRAM_ERROR: "}]
    set ok [expr {$exit_code eq $want_code && [string first $prefix $last] == 0 && [string first $want_text $last] >= 0
                  && $programmed == $want_prog && $flash == 0 && ($want_prog == 0 || $used eq $bit)}]
    report $ok $name "exit=$exit_code programmed=$programmed flash=$flash | $last[expr {$exit_code eq {none} ? " | $err" : {}}]"
    return $jtag
}

set E  localhost:3121/xilinx_tcf/Xilinx/EDGE1
set E2 localhost:3121/xilinx_tcf/Xilinx/EDGE2
set B  localhost:3121/xilinx_tcf/Digilent/210183A6F355A
set edge  {xc7a50t_0 xc7a50t}
set basys {xc7a35t_0 xc7a35t}

run_case ok                  [list $E $edge]            $good 0 "DONE and End of startup HIGH" 1
run_case ok_empty_2nd_target [list $E $edge $E2 {}]     $good 0 "DONE and End of startup HIGH" 1
run_case none                {}                         $good 1 "no JTAG target found" 0
run_case cable_no_fpga       [list $E {}]               $good 1 "no FPGA was seen" 0
run_case one35t              [list $B $basys]           $good 1 "wrong board: expected an xc7a50t (EDGE Artix 7), found xc7a35t" 0
run_case two_edge            [list $E $edge $E2 $edge]  $good 1 "2 boards with an FPGA are connected" 0
run_case edge_and_basys      [list $E $edge $B $basys]  $good 1 "found: xc7a50t, xc7a35t" 0
run_case two_50t_one_chain   [list $E {xc7a50t_0 xc7a50t xc7a50t_1 xc7a50t}] $good 1 "2 xc7a50t devices" 0
run_case cannot_open         [list $E $edge]            $good 1 "cannot open target" 0 [list locked [list $E]]
run_case cannot_open_other   [list $E $edge $B $basys]  $good 0 "PROGRAM_OK" 1 [list locked [list $B]]
run_case basys_edge_locked   [list $E $edge $B $basys]  $good 1 "wrong board" 0 [list locked [list $E]]
run_case program_error       [list $E $edge]            $good 1 "programming failed" 1 {progerr 1}
run_case done_low            [list $E $edge]            $good 1 "DONE pin is not HIGH" 1 {done 0 eos 0}
run_case eos_low             [list $E $edge]            $good 1 "End of startup is not HIGH" 1 {eos 0}

# a bad file is refused before any JTAG access
foreach {name bit text} [list \
    bit_for_35t      $b35    "is for part 7a35tcpg236" \
    bit_other_package $b50csg "is for part 7a50tcsg324" \
    bit_cut_short    $cut    "file is cut short" \
    bit_junk         $junk   "not a valid Xilinx bitstream" \
    not_a_bit_file   $txt    "not a .bit file" \
    bit_missing      [file join $tmp missing.bit] "bitstream not found"] {
    set jtag [run_case $name [list $E $edge] $bit 1 $text 0]
    report [expr {$jtag == 0}] "$name: no JTAG" "hw commands called: $jtag"
}

# the script itself holds no flash command (comment lines left out)
set f [open $script r]; set src [read $f]; close $f
set bad {}
foreach l [split $src "\n"] {
    if {![regexp {^\s*#} $l] && [regexp -nocase {cfgmem|flash} $l]} { lappend bad $l }
}
report [expr {[llength $bad] == 0}] "no flash command in code" $bad

file delete -force $tmp
puts [expr {$nfail ? "$nfail FAILED of $n" : "ALL PASS ($n)"}]
exit [expr {$nfail ? 1 : 0}]
