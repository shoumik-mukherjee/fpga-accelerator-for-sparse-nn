# scripts/program_board.tcl -- program the Basys 3 (xc7a35t_0) over JTAG with a bitstream. SRAM only: this script
# never creates a configuration-memory (QSPI flash) device and never writes the flash, so a power cycle brings back
# whatever is in flash.
# Usage (project root):
#   vivado -mode batch -nojournal -log board/out/program_board.log -source scripts/program_board.tcl [-tclargs <file.bit>]
# Default bitstream: board/out/stagec/basys3_stagec.bit.  Exit code 0 only if programming finished with
# End of startup = HIGH.  Every result line starts with PROGRAM_ so scripts/board_up.py can parse it.
set root [file normalize [file join [file dirname [info script]] ..]]
set bit  [expr {$argc > 0 ? [lindex $argv 0] : "board/out/stagec/basys3_stagec.bit"}]
if {[file pathtype $bit] ne "absolute"} { set bit [file join $root $bit] }
set bit [file normalize $bit]

proc fail {msg} { puts "PROGRAM_ERROR: $msg"; catch {close_hw_manager}; exit 1 }

if {[string tolower [file extension $bit]] ne ".bit"} { fail "not a .bit file: $bit" }
if {![file exists $bit]} { fail "bitstream not found: $bit" }
puts "PROGRAM_BIT: $bit"

open_hw_manager
if {[catch {connect_hw_server -url localhost:3121} e]} { fail "cannot start/connect hw_server on localhost:3121: $e" }

# any Basys 3: take the single Digilent JTAG target, whatever its serial number
set targets [get_hw_targets -quiet]
set digi [lsearch -all -inline $targets *Digilent*]
if {[llength $digi] == 0} { fail "no Digilent JTAG target found (is the Basys 3 plugged in and switched on?); targets seen: [expr {[llength $targets] ? $targets : {none}}]" }
if {[llength $digi] > 1} { fail "[llength $digi] Digilent JTAG targets found ($digi); connect only one board" }
set tgt [lindex $digi 0]
puts "PROGRAM_TARGET: $tgt"
current_hw_target $tgt
if {[catch {open_hw_target} e]} {
    fail "cannot open target $tgt: $e -- if the Vivado Hardware Manager GUI has it open, close the target there (or close Vivado) and rerun"
}

set devs [get_hw_devices -quiet xc7a35t*]
if {[llength $devs] == 0} { fail "no xc7a35t device on $tgt (found: [get_hw_devices -quiet])" }
set dev [lindex $devs 0]
puts "PROGRAM_DEVICE: $dev"
current_hw_device $dev
refresh_hw_device -update_hw_probes false $dev
set_property PROBES.FILE {} $dev
set_property FULL_PROBES.FILE {} $dev
if {[catch {set_property PROGRAM.FILE $bit $dev} e]} { fail "cannot use $bit: $e" }
if {[catch {program_hw_devices $dev} e]} { fail "program_hw_devices failed: $e" }
refresh_hw_device -update_hw_probes false $dev

# End of startup status from the device's config status register
set eos ""
foreach p [list_property $dev] {
    if {[string match -nocase "*END_OF_STARTUP*" $p]} { set eos [get_property $p $dev]; puts "PROGRAM_EOS_PROPERTY: $p = $eos" }
}
set done ""
catch { set done [get_property REGISTER.IR.BIT5_DONE $dev] }
puts "PROGRAM_DONE_PIN: $done"
if {$eos eq "1" || ($eos eq "" && $done eq "1")} {
    puts "PROGRAM_OK: End of startup status: HIGH ($dev, [file tail $bit])"
} else {
    fail "End of startup status not HIGH (EOS=$eos DONE=$done)"
}
close_hw_target
disconnect_hw_server
close_hw_manager
exit 0
