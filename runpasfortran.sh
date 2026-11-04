#!/bin/sh
# Parallel to ./runfortran.sh, with the callees compiled by Dubna's own
# resident *PASCAL (the historical compiler, '(24.12.79)') instead of this
# project's P2C -- a control confirming the interop mechanism itself, not
# just this project's use of it. No stack-leakage probe here: that check is
# P2C-specific (flib.p2c's FADDR/DEPTH), not duplicated in Pascal.
#
# PROGRAM NOPROGRAM(OUTPUT); (*=E+*) is the historical mechanism this
# project's own retired /*=e+*/ was modeled on: '(*=E+*)' turns on entry
# mode, and unlike FORTRAN mode (AGENTS.md's '/*=f+*/', which switches
# itself off after the one declaration it applies to) it stays on -- FADD
# and FADDV both get flag 22 and, unconditionally in this mechanism, P/NN
# from the one '(*=E+*)'. NOPROGRAM is also the compiler's own synthetic
# name for a Pascal module with no proper main entry, exactly what
# flib.p2c's own PASCOM run already produces for the P2C side -- named to
# match on purpose.
#
# Same two things matter here as in runfortran.sh: VAR parameters (Pascal's
# own by-reference, matching what FORTRAN always passes) and REAL rather
# than INTEGER (BESM-6's one representation shared by every language
# processor on this machine).
#
# FADD (a PROCEDURE, result through a VAR parameter) comes back right.
# FADDV (a FUNCTION, result the normal Pascal way) comes back 0, matching
# flib.p2c's identical finding, and documented: Pirin, Pascal-Monitor
# Language and its Usage (v2.0, 1980), line 380 of pascal-monitor.txt,
# scopes the FORTRAN-calls-Pascal interface as "calling Pascal procedures"
# -- every other mention in that manual pairs "procedures/functions"; this
# one line drops "functions".
#
# Needs no P2C build products at all -- *PASCAL and *FORTRAN are both
# resident. DUBNA file names are six characters, same reason as runsep.sh.
lib=pfadd

# 1. Compile the callees with the resident *PASCAL and catalogue them -- the
#    source goes inline in the deck, unlike this project's own ccom,
#    which is why there is no *file:/*call pashelp step here.
rm -f $lib.bin
cat << EOF > tmp$$
*NAME $lib
*disc:1/local
*file:$lib,67,w
*pascal
program noprogram(output);
(*=E+*)
procedure fadd(var a, b, c: real);
_(
  c := a + b
_);
function faddv(var a, b: real): real;
_(
  faddv := a + b
_);
_(
_).
*call tcatalog
*to perso:670000
*end file
EOF
( ulimit -t 10; exec dubna tmp$$ ) > runpasfortran.lib.lst 2>&1
if ! grep -q 'ДЛИHA LIBRARY' runpasfortran.lib.lst; then
    echo "$0: compiling the PASCAL callees failed"
    grep -A 2 '\*\*\*[1-9]' runpasfortran.lib.lst
    rm -f tmp$$
    exit 1
fi

# 2. Compile a genuine FORTRAN caller against it with Dubna's own resident
#    *FORTRAN, link, and run.
cat << EOF > tmp$$
*NAME pfmain
*disc:1/local
*file:$lib,45
*libra:45
*libra:22
*FORTRAN
      PROGRAM MAIN
      REAL A, B, C, C2
      A = 3.0
      B = 4.0
      CALL FADD(A, B, C)
      PRINT 100, C
      C2 = FADDV(A, B)
      PRINT 100, C2
  100 FORMAT(1X,F10.4)
      END
*execute
*end file
EOF
( ulimit -t 10; exec dubna tmp$$ ) > runpasfortran.lst 2>&1
rm -f tmp$$

values=$(sed -n '/\*EXECUTE/,$p' runpasfortran.lst | grep -E '^ *[0-9]+\.[0-9]+$' | tr -d ' ')
c=$(echo "$values"  | sed -n 1p)
c2=$(echo "$values" | sed -n 2p)

pass=true

if [ "$c" = "7.0000" ]; then
    printf '  FADD  (VAR parameter):   \033[1;32mPASS\033[22;39m  C=%s\n' "$c"
else
    printf '  FADD  (VAR parameter):   \033[1;31mFAIL\033[22;39m  expected 7.0000, got %s\n' "${c:-nothing}"
    pass=false
fi

if [ "$c2" = "0.0000" ]; then
    printf '  FADDV (function value):  \033[1;33mconfirmed limitation\033[22;39m  C2=0.0000, matching flib.p2c'"'"'s FADDV\n'
elif [ "$c2" = "7.0000" ]; then
    printf '  FADDV (function value):  \033[1;36mnow returns 7.0000\033[22;39m  -- P/NN'"'"'s function path may be fixed; update this script\n'
else
    printf '  FADDV (function value):  \033[1;31mFAIL\033[22;39m  expected 0.0000 or 7.0000, got %s\n' "${c2:-nothing}"
    pass=false
fi

if $pass; then
    printf 'FORTRAN interop, Dubna PASCAL callee: \033[1;32mPASS\033[22;39m\n'
    rm -f runpasfortran.lib.lst runpasfortran.lst
    exit 0
fi
printf 'FORTRAN interop, Dubna PASCAL callee: \033[1;31mFAIL\033[22;39m\n'
echo "  see runpasfortran.lst"
exit 1
