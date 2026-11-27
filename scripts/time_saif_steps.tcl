# scripts/time_saif_steps.tcl -- times the old SAIF pre-processing steps (power_stagec.tcl procs, read verbatim).
# usage: tclsh scripts/time_saif_steps.tcl <power_stagec.tcl> <saif> <r1|r2|div>
#    or: vivado -mode batch -nojournal -nolog -source scripts/time_saif_steps.tcl -tclargs scripts/power_stagec.tcl <saif> <r1|r2|div>
puts "TCLVER [info patchlevel]"
# The procs are taken verbatim from power_stagec.tcl (not retyped), so the timed code is the flow's code.
lassign $argv script f test
set fh [open $script r]; set src [read $fh]; close $fh
set L [split $src "\n"]
foreach p {saif_div saif_fix} {
    set i [lsearch -glob $L "proc $p *"]; set j [lsearch -exact -start $i $L "\}"]
    if {$i < 0 || $j < 0} { error "proc $p not found" }
    eval [join [lrange $L $i $j] "\n"]
}
# split saif_fix into its two regsub lines
set lines [lmap l [split [info body saif_fix] "\n"] { if {[string match *regsub* $l]} { string trim $l } else { continue } }]
if {[llength $lines] != 2} { error "expected 2 regsub lines in saif_fix" }
proc r1 {s} [lindex $lines 0]\nreturn\ \$s
proc r2 {s} [lindex $lines 1]\nreturn\ \$s
set fh [open $f r]; fconfigure $fh -translation binary; set s [read $fh]; close $fh
set n0 [string length $s]
switch $test {
    r1  { set t [time {set o [r1 $s]}] }
    r2  { set s [r1 $s]; set t [time {set o [r2 $s]}] }
    div { set t [time {set o [saif_div $s 20]}] }   ;# on the raw SAIF, so a slow r2 cannot hide in this test
}
puts [format "%-22s %8d bytes  %-3s %8.2f s" [file tail $f] $n0 $test [expr {[lindex $t 0] / 1e6}]]
