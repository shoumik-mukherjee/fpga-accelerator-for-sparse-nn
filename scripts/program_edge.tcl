# scripts/program_edge.tcl -- program the EDGE Artix 7 board (Invent Logics, xc7a50tftg256-1) over JTAG with a bitstream.
# SRAM only: this script never creates a configuration-memory device and never writes the flash, so the design is lost
# when the board is switched off and a power cycle brings back whatever is in flash.
# Usage (project root):
#   vivado -mode batch -nojournal -log board/out/program_edge.log -source scripts/program_edge.tcl [-tclargs <file.bit>]
# Default bitstream: board/out/phase5_edge/edge_phase5.bit.
# Rules:
#   - the part in the .bit header must be 7a50tftg256; this is checked before any JTAG access;
#   - every JTAG target is looked at; exactly one may hold devices, and exactly one device there must be an xc7a50t.
#     Any cable name is accepted (this board is not a Digilent one). Any other board is refused by its part name;
#   - after programming, the DONE pin and End of startup must both read 1.
# Exit code 0 only if all of that holds. Every result line starts with PROGRAM_ (scripts/board_up_edge.py parses them).
# It never waits for input. Offline test: tclsh scripts/test_program_edge.tcl
set root [file normalize [file join [file dirname [info script]] ..]]
set bit  [expr {$argc > 0 ? [lindex $argv 0] : "board/out/phase5_edge/edge_phase5.bit"}]
if {[file pathtype $bit] ne "absolute"} { set bit [file join $root $bit] }
set bit [file normalize $bit]

# never call this inside a catch
proc fail {msg} {
    puts "PROGRAM_ERROR: $msg"
    catch {close_hw_target}
    catch {disconnect_hw_server}
    catch {close_hw_manager}
    exit 1
}

# part field of a .bit file. Header: <len16> <len bytes> <0001>, then a/b/c/d = design/part/date/time, each
# <key> <len16> <text, NUL-terminated>, then e = <len32> and the configuration data.
proc bit_part {path} {
    set f [open $path rb]
    set h [read $f 4096]
    close $f
    if {[binary scan $h Su n] != 1} { error "file too short" }
    set p [expr {2 + $n + 2}]
    foreach key {a b c d} {
        if {[binary scan $h "@${p}a1Su" k len] != 2 || $k ne $key} { error "header field '$key' not found" }
        incr p 3
        set val($key) [string trimright [string range $h $p [expr {$p + $len - 1}]] "\0"]
        incr p $len
    }
    if {[binary scan $h "@${p}a1Iu" k len] != 2 || $k ne "e"} { error "header field 'e' not found" }
    if {[file size $path] - $p - 5 < $len} { error "file is cut short" }
    return $val(b)
}

# ---- the bitstream, before any JTAG access
if {[string tolower [file extension $bit]] ne ".bit"} { fail "not a .bit file: $bit" }
if {![file isfile $bit]} { fail "bitstream not found: $bit" }
if {[catch {bit_part $bit} part]} { fail "not a valid Xilinx bitstream: $bit ($part)" }
puts "PROGRAM_BIT: $bit"
puts "PROGRAM_BIT_PART: $part"
if {![regexp -nocase {^(xc)?7a50tftg256(-.*)?$} $part]} {
    fail "wrong bitstream: [file tail $bit] is for part $part, the EDGE Artix 7 needs 7a50tftg256"
}

# ---- look at every JTAG target
if {[catch {open_hw_manager} e]} { fail "cannot open the hardware manager: $e" }
if {[catch {connect_hw_server -url localhost:3121} e]} { fail "cannot start/connect hw_server on localhost:3121: $e" }
if {[catch {get_hw_targets -quiet} targets]} { set targets {} }
if {[llength $targets] == 0} {
    fail "no JTAG target found: check the power switch SW2 (USB), the USB cable in U9 and the Vivado cable drivers"
}

set boards {}
set found  {}
set locked {}
foreach t $targets {
    if {[catch {open_hw_target $t} e]} { puts "PROGRAM_NOTE: cannot open $t: $e"; lappend locked $t; continue }
    set devs [get_hw_devices -quiet]
    foreach d $devs { lappend found [get_property PART $d] }
    puts "PROGRAM_TARGET: $t devices: [expr {[llength $devs] ? $devs : {none}}]"
    if {[llength $devs] > 0} { lappend boards $t }
    catch {close_hw_target}
}
# A target that cannot be opened (a second USB channel, another cable) is skipped: only a chip that was opened and is an
# xc7a50t is ever programmed. If no board could be opened at all, the locked target is the reason.
if {[llength $locked] > 0 && [llength $boards] == 0} {
    fail "cannot open target [join $locked {, }]: connect only the EDGE board, and close the target in any Vivado Hardware Manager (or close Vivado), then rerun"
}
if {[llength $boards] == 0} { fail "a JTAG cable answered but no FPGA was seen on it: is the board switched on (SW2)?" }
if {[llength $boards] > 1} {
    fail "[llength $boards] boards with an FPGA are connected (found: [join $found {, }]): connect only the EDGE Artix 7"
}

# ---- the one board: it must hold exactly one xc7a50t
set tgt [lindex $boards 0]
if {[catch {open_hw_target $tgt} e]} { fail "cannot open target $tgt again: $e" }
set match {}
foreach d [get_hw_devices -quiet] {
    if {[string match -nocase "xc7a50t*" [get_property PART $d]]} { lappend match $d }
}
if {[llength $match] == 0} {
    fail "wrong board: expected an xc7a50t (EDGE Artix 7), found [join $found {, }] (an xc7a35t is the Basys 3)"
}
if {[llength $match] > 1} { fail "[llength $match] xc7a50t devices on $tgt: connect only one board" }
set dev [lindex $match 0]
puts "PROGRAM_DEVICE: $dev ([get_property PART $dev])"

# ---- program (SRAM) and check
if {[catch {
    current_hw_device $dev
    refresh_hw_device -update_hw_probes false $dev
    set_property PROBES.FILE {} $dev
    set_property FULL_PROBES.FILE {} $dev
    set_property PROGRAM.FILE $bit $dev
} e]} { fail "cannot use $bit on $dev: $e" }
if {[catch {program_hw_devices $dev} e]} { fail "programming failed: $e" }

set eos ""
set done ""
if {[catch {
    refresh_hw_device -update_hw_probes false $dev
    foreach p [list_property $dev] {
        if {[string match -nocase "*END_OF_STARTUP*" $p]} { set eos [get_property $p $dev] }
    }
    set done [get_property REGISTER.CONFIG_STATUS.BIT14_DONE_PIN $dev]
} e]} { fail "cannot read the status after programming: $e" }
puts "PROGRAM_DONE_PIN: $done"
puts "PROGRAM_EOS: $eos"
if {$done ne "1"} { fail "DONE pin is not HIGH after programming (DONE=$done EOS=$eos)" }
if {$eos ne "1"}  { fail "End of startup is not HIGH after programming (DONE=$done EOS=$eos)" }
puts "PROGRAM_OK: DONE and End of startup HIGH ($dev, [file tail $bit])"
catch {close_hw_target}
catch {disconnect_hw_server}
catch {close_hw_manager}
exit 0
