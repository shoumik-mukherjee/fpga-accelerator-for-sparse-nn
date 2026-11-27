# scripts/check_saif_prep.tcl -- proves scripts/saif_prep.py == the old Tcl saif_fix + saif_div, byte for byte.
# Runs in a plain tclsh (no Vivado):
#   tclsh scripts/check_saif_prep.tcl <python.exe> <mode> [sdf|zd|all]
# For every SAIF of build/power_stagec/sim_m<mode>_{sdf,zd10,zd05}: reference = saif_fix, then saif_div by the
# flow's factor (sdf, zd10: 20; zd05: 1), with the two procs taken verbatim from scripts/power_stagec.tcl
# (the old code, kept there unchanged); candidate = saif_prep.py. Prints one line per file and a final PASS/FAIL count.
lassign $argv py mode which
if {$which eq ""} { set which all }
set root [file normalize [file dirname [info script]]/..]
cd $root
set fh [open scripts/power_stagec.tcl r]; set src [read $fh]; close $fh
set L [split $src "\n"]
foreach p {saif_div saif_fix} {
    set i [lsearch -glob $L "proc $p *"]; set j [lsearch -exact -start $i $L "\}"]
    if {$i < 0 || $j < 0} { error "proc $p not found in scripts/power_stagec.tcl" }
    set def($p) [join [lrange $L $i $j] "\n"]
    eval $def($p)
}
puts "reference: procs saif_fix + saif_div from scripts/power_stagec.tcl (kept unchanged there), tclsh [info patchlevel]"
foreach p {saif_fix saif_div} { puts "---- $p (verbatim) ----\n$def($p)" }
puts "candidate: scripts/saif_prep.py, [exec $py -I -c {import sys; print('python', sys.version.split()[0])}]"
proc slurp {f} { set fh [open $f r]; fconfigure $fh -translation binary; set s [read $fh]; close $fh; return $s }
set runs {}
if {$which in {sdf all}} { lappend runs sdf 20 }
if {$which in {zd all}}  { lappend runs zd10 20 zd05 1 }
set tmp [file join $root build power_stagec check_saif_prep.tmp]
set npass 0; set nfail 0
foreach {run f} $runs {
    foreach raw [lsort -dictionary [glob build/power_stagec/sim_m${mode}_$run/*.saif]] {
        set s [saif_fix [slurp $raw]]
        if {$f != 1} { set s [saif_div $s $f] }
        exec $py -I scripts/saif_prep.py $raw $tmp $f
        set c [slurp $tmp]
        if {$s eq $c} { incr npass; set r IDENTICAL } else {
            incr nfail; set r DIFFERENT
            for {set k 0} {$k < [string length $s] && [string index $s $k] eq [string index $c $k]} {incr k} {}
            append r " (first difference at byte $k)"
        }
        puts [format "%-40s /%-2d %8d -> %8d bytes  %s" $raw $f [file size $raw] [string length $c] $r]
    }
}
file delete $tmp
puts "RESULT: [expr {$npass + $nfail}] files, $npass byte-identical, $nfail different -> [expr {$nfail == 0 ? {PASS} : {FAIL}}]"
