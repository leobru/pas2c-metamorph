#!/bin/sh
# LOADGO against the data pool, checked end to end.
#
# heapb.p2c is compiled on its own; its extern-marked routine definition is an
# entry point of the object module, and it is catalogued as a library:
# LOADGO names one in a single word, six characters.  It has no MAIN, so it
# carries no level-1 code at all.  heapa.p2c allocates from the pool, LOADGOes
# HEAPB, and reports what the call left of its own heap state.
#
# What the transcript pins:
#   - the arguments LOADGO is given ahead of the name reach the loaded module
#     as its parameters, by reference: it reads the caller's variables and a
#     store it makes through one is there when the caller looks;
#   - the loaded module allocates out of the caller's pool and goes on where
#     the caller stopped: two words in, the caller's FREE has advanced by two;
#   - everything the caller allocated before the call still reads back, one
#     word and four words of it, and the loaded module's code is nowhere near
#     the pool: the CODE= lines say where each landed;
#   - the pool pointer stays the caller's to manage -- ROLLUP of a mark taken
#     before the call reclaims the words the loaded module took, and the next
#     allocation comes back out of them;
#   - a caller's global survives only because the loaded half declares no
#     module-level data.  Level-1 data is shared the way separately compiled
#     halves share it (see runsep.sh), so one that did would land on the
#     caller's at the same offset -- and a level-1 block longer than the one
#     already placed is refused outright, HEBEPHAЯ ДЛИHA P/1D.
#
# Needs work.bin (make work.o), ccom.bin and libc.bin.  DUBNA file names are
# six characters, which is why the caller's source is copied to tmpsrc.
lib=heapb
main=heapa

for f in work.bin ccom.bin libc.bin; do
    if [ ! -f $f ]; then echo "$0: $f is missing" >&2; exit 2; fi
done

# 1. Compile the loaded half and catalogue the module under its own name.
rm -f $lib.bin
rm -f hbsrc.bin
sed 's/{/<:/g;s/}/:>/g' < $lib.p2c > hbsrc.utxt
src_extent=$(./pashelp-source-extent.sh hbsrc.utxt)
cat << EOF > tmp$$
*NAME heapb
*disc:1/local
*file:ccom,42
*file:libc,43
*file:work,41
*file:hbsrc,44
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
( ulimit -t 10; exec dubna tmp$$ ) > runloadgo.lib.lst 2>&1
if ! grep -q 'ДЛИHA LIBRARY' runloadgo.lib.lst; then
    echo "$0: compiling $lib.p2c failed"
    grep -B 2 -A 2 '\*\*\*' runloadgo.lib.lst
    rm -f tmp$$
    exit 1
fi

# 2. Compile the caller against it and run the pair.  The disc image dubna
# built last time is keyed on the name, so a stale one would be compiled
# instead of the source prepared here.
rm -f tmpsrc.bin
sed 's/{/<:/g;s/}/:>/g' < $main.p2c > tmpsrc.utxt
src_extent=$(./pashelp-source-extent.sh tmpsrc.utxt)
cat << EOF > tmp$$
*NAME heapa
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
( ulimit -t 10; exec dubna tmp$$ ) > runloadgo.lst 2>&1
rm -f tmp$$ hbsrc.utxt tmpsrc.utxt

cat << 'EOF' > runloadgo.expected
 A ALLOC P+0 Q+1 B+2 NEXT+6
 A ARGS X=4242 Y=1717
 B ARGS X=4242 Y=1717
 B ALLOC P+0 Q+1 NEXT+2
 A BACK ARGS X=4242 Y=999
 A BACK FREE +2
 A BACK P=111 Q=222 B=1,2,3,4
 A BACK LOCAL KEPT
 A BACK GLOBAL KEPT
 A ROLLUP R+6 VALUE=333 P=111
EOF
# The pinned transcript is offsets and the caller's own constants, so it does
# not move when a module's size does.  The CODE= line carries the absolute
# addresses -- where the loader put each module, where its frame is, which
# variable the argument addresses, and what the pool handed out -- and is
# reported rather than compared, for the same reason.  They set the regions side by side: the program at the load origin,
# its pool just above the loaded image, the caller's frame above the pool, the
# module LOADGO brings in above that at the free mark, and that module's own
# frames above it again.  The pool is below everything the call touches.
listing=$(sed -n '/\*EXECUTE/,$p' runloadgo.lst)
echo "$listing" | grep '^ A \|^ B ' | grep -v ' CODE=' > runloadgo.actual
addresses=$(echo "$listing" | grep ' CODE=')

if cmp -s runloadgo.actual runloadgo.expected; then
    printf 'LOADGO and the pool: \033[1;32mPASS\033[22;39m\n'
    cat runloadgo.actual
    echo "$addresses"
    rm -f runloadgo.actual runloadgo.expected
    exit 0
fi
printf 'LOADGO and the pool: \033[1;31mFAIL\033[22;39m\n'
echo '  expected:'; sed 's/^/    /' runloadgo.expected
if [ -s runloadgo.actual ]; then
    echo '  got:'; sed 's/^/    /' runloadgo.actual
else
    echo '  got: no output'
fi
if [ -n "$addresses" ]; then
    echo '  where they landed:'; echo "$addresses" | sed 's/^/    /'
fi
# A module the loader could not place is what OTCYTCTBYET ("missing") and
# HEBEPHAЯ ДЛИHA ("wrong length") report; the full listing is in runloadgo.lst.
grep 'OTCYTCTBYET\|ДЛИHA' runloadgo.lst | sed 's/^/    /'
rm -f runloadgo.actual runloadgo.expected
exit 1
