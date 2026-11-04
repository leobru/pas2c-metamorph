#!/bin/sh
# Separate compilation, checked end to end.
#
# seplib.p2c is compiled on its own; its extern-marked routine definitions are
# entry points of the object module, and it is catalogued as a library.
# sepmain.p2c declares those routines extern, is compiled against it and run.
#
# A plain module-level variable in both halves is extern: module data takes its
# slot in the one frame all modules address, so a non-extern global in a
# separately compiled module lands on whatever the other module declared at
# the same offset.  An extern one becomes a named block the loader merges.
#
# A static is the other way round: it lives in the module's own private common,
# which the loader does not merge with another module's block of the same name.
# Both halves declare 'owner' and the OWNER line shows each reading its own.
#
# Needs work.bin (make work.o), ccom.bin and libc.bin.  DUBNA file names are
# six characters, which is why the sources are copied to sepsrc/tmpsrc.
lib=seplib
main=sepmain

for f in work.bin ccom.bin libc.bin; do
    if [ ! -f $f ]; then echo "$0: $f is missing" >&2; exit 2; fi
done

prep () {   # source -> utxt the compiler reads
    # Drop the disc image dubna built last time: it is keyed on the name, so a
    # stale one from another script's run is what would be compiled instead.
    rm -f "${2%.utxt}.bin"
    sed 's/{/<:/g;s/}/:>/g' < "$1" > "$2"
}

# 1. Compile the library half and catalogue the module, entry points and all.
prep $lib.p2c sepsrc.utxt
src_extent=$(./pashelp-source-extent.sh sepsrc.utxt)
rm -f $lib.bin
cat << EOF > tmp$$
*NAME seplib
*disc:1/local
*file:ccom,42
*file:libc,43
*file:work,41
*file:sepsrc,44
*file:$lib,67,w
*libra:42
*libra:43
*libra:41
*libra:22
*call pashelp
P 2 0 ${src_extent}B .
*call ccom
*copy:20,270000,670000
*table:exclude(pascontr)
*exclude
*call tcatalog
*to perso:670000
*end file
EOF
( ulimit -t 10; exec dubna tmp$$ ) > runsep.lib.lst 2>&1
if ! grep -q 'ДЛИHA LIBRARY' runsep.lib.lst; then
    echo "$0: compiling $lib.p2c failed"
    grep -A 2 '\*\*\*[1-9]' runsep.lib.lst
    rm -f tmp$$
    exit 1
fi

# 2. Compile the main half against it and run the pair.
prep $main.p2c tmpsrc.utxt
src_extent=$(./pashelp-source-extent.sh tmpsrc.utxt)
cat << EOF > tmp$$
*NAME sepmain
*disc:1/local
*file:ccom,42
*file:libc,43
*file:work,41
*file:tmpsrc,44
*file:$lib,45
*libra:42
*perso:43,cont
*libra:41
*libra:45
*libra:22
*call pashelp
P 2 0 ${src_extent}B .
*call ccom
*copy:0,000000,000000
*no load list
*execute
*end file
EOF
( ulimit -t 10; exec dubna tmp$$ ) > runsep.lst 2>&1
rm -f tmp$$ sepsrc.utxt tmpsrc.utxt

cat << 'EOF' > runsep.expected
 SUM  =10
 CALLS=4
 OWNER=222 111
EOF
sed -n '/\*EXECUTE/,$p' runsep.lst | grep '^ SUM\|^ CALLS\|^ OWNER' > runsep.actual

if cmp -s runsep.actual runsep.expected; then
    printf 'separate compilation: \033[1;32mPASS\033[22;39m\n'
    cat runsep.actual
    rm -f runsep.actual runsep.expected
    exit 0
fi
printf 'separate compilation: \033[1;31mFAIL\033[22;39m\n'
echo '  expected:'; sed 's/^/    /' runsep.expected
if [ -s runsep.actual ]; then
    echo '  got:'; sed 's/^/    /' runsep.actual
else
    echo '  got: no output'
fi
# An entry the library did not export is what OTCYTCTBYET ("missing") reports,
# which is what the whole test turns on; the full listing is in runsep.lst.
grep 'OTCYTCTBYET' runsep.lst | sed 's/^/    /'
rm -f runsep.actual runsep.expected
exit 1
