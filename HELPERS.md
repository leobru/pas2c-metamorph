# Standard Procedures, Functions, and Runtime Helpers

`work.p2c` numbers standard procedures and functions independently from the
runtime helpers in `helperNames`.  This document records the places where a
standard procedure, function or operator selects a helper number.

Helper numbers are decimal indexes into `helperNames[1..32]`, mirrored in
`base.cc`. Slot 0 is reserved. `getHelperProc(n)` interns the external symbol
on first use and returns a `VJM` through M13. Some callers change the opcode
or link register. Slots 9 and 21 are read directly from `helperNames`.

## Standard procedures

`mainProgram.regSysProc` registers them from `sysProcNum` 0, so a procedure
number is the order of registration.  `BESM` is the only one.

| Procedure number | Procedure | Helper number | Helper name | Selected by |
| ---: | --- | ---: | --- | --- |
| 0 | `BESM` | - | - | emits its constant argument as an instruction |

`mainProgram` predeclares `printf` as an ordinary variadic assembler routine.
The following library routines are available through explicit `assembler`
declarations.

| module | declaration | historical routine |
| --- | --- | --- |
| `libc/free.madlen` | `void free(void *, int)` | `P/DS` (`paslib/p_ds.asm`) |
| `libc/halt.madlen` | `void halt()` | `P/HT` (`paslib/p_ht.asm`) |
| `libc/pck.madlen` | `int pck(int *)` | `P/PA` (`paslib/p_pa.dtran`) |
| `libc/unpck.madlen` | `void unpck(int, int *)` | `P/UN` (`paslib/p_un.dtran`) |
| `libc/packt.madlen` | `void packt(void *, void *, int)` | `P/CK` (`paslib/p_ck.dtran`) |
| `libc/unpackt.madlen` | `void unpackt(void *, void *, int)` | `P/KC` (`paslib/p_kc.dtran`) |
| `libc/putchar.madlen` | `void putchar(char)` | `C/CW`, `C/WOLN` |
| `libc/zalloc.madlen` | `void *zalloc(int words)` | Calls `C/NW` and clears the allocated words |

`printf` reaches its writers by external name. `putln()` reaches the `PUTLN`
entry in `libc/c_woln.madlen`, which selects standard output and enters
`C/WL`. `putchar` uses `C/CW` for ordinary characters and `C/WOLN` for a
newline.

`pck`/`unpck` take the word address of six eight-bit characters, one character
to a word, the first of them in the most significant byte of the packed word.
`packt`/`unpackt` move a counted run of six-bit characters, eight to a packed
word, between two word addresses. The width is fixed in the module, where
`P/CK` and `P/KC` want it as `64 - 6` in M10 and the slots per word in M9.
See `tests/111_pck.p2c`, `tests/112_unpck.p2c`, `tests/113_packt.p2c`, and
`work.p2c`'s use of `unpackt` for diagnostic text.

### `PRINTF`

`printf` is predeclared as `void printf(char *, ...) assembler;`. The variadic
arguments are pushed in source order, followed by the format. ACC carries a
pointer to the first variadic word. `libc/printf.madlen` walks from that
pointer up to the format slot. The same module exports `FPRINTF`, which
also takes a destination before the format and can be declared as
`void fprintf(void *, char *, ...) assembler;`. The runtime interprets the
format and matches uppercase conversion letters after Dubna uppercases the
source.

| Conversion | Runtime routine | Default width |
| --- | --- | --- |
| `%D` | `C/WI` | 0, the shortest field the value fits |
| `%O` | `C/WO` | none: the digits the value needs, the width a minimum, blanks on the left |
| `%0NO` | `C/WO` | the same, `C/WO` filling the field with zeros instead of blanks |
| `%C` | `C/WC` with a width, `C/CW` without | |
| `%A` | `C/A6` with a width, `C/6A` without | the six characters of one word (M10 = 6) |
| `%E` | `C/WR` (M14=0) | Scientific, width 14 and precision 4 |
| `%F` | `C/WR` (M14=1) | Fixed-point, width 14 and precision 4 |
| `%S` | `STRLEN`, `C/SP`, `C/PUTS` | Natural width. An explicit width pads on the left. |
| `%T` | `C/WXD` | Eight characters. An explicit width pads on the left. |
| `%%` | -- | |
| `%*` | takes the width from the next actual | |
| `L`, `H` | -- | length modifiers: every actual is one word, so they are accepted and ignored |

`%O` reaches C's behaviour by counting the digits first -- bit 1 is set so
that zero has a digit and a higher bit is untouched, `ANX` gives the position
of the highest set bit, `51 - n` is the bit count rounded up to a multiple of
three, and one multiply by `E48 | ceil(2**40 / 3)` divides it, the way
`STRLEN` divides by six -- and handing that count to `C/WO` as its width,
`C/SP` padding out to the requested one.  The fill flag hands `C/WO` the
requested width instead, since its own field is zero-filled; a width below
the digit count is still the digit count, so neither form truncates.  The
compiler's own listing offsets and every octal word dump in `tests/` ask for
the fill.  Sixteen digits are a whole 48-bit word, so a seventeenth column is
a blank, not a digit -- the one place `%0NO` and C part company.  Ignoring `L`
and `H` is what lets `work.p2c` and `base.cc` carry the same format string
where base.cc needs `%ld` for its `int64_t`; `tests/52_printf_octal` pins
both.

`C/PUTS` is the `PUTS` module entered one word in, past the instruction that
names `*OUTPUT*`; the width-taking routines share `C/SP`, the plain-integer
port of `P/SP`, for their left padding.

The destination is the 30-word FILE record in M12: `*OUTPUT*`, which `PRINTF`
names itself, or the pointer `FPRINTF` takes as the argument before the format.
Everything reached from there leaves M12 alone -- `STRLEN` bases its constants
on M11 for exactly that reason -- so the register is set once, on entry.

Each entry pops what was pushed for it, one word for `PRINTF` and two for
`FPRINTF`, the caller dropping the tail with its own `UTM` after the call.
`FPRINTF` writes the format over the destination's slot and drops one word,
arriving at `PRINTF`'s own frame, so a single epilogue serves both.

An enum has no conversion of its own, so a name is passed as a name: a cast to
a word of eight six-bit characters -- `typedef int:6 name8[8] __packed`, or any
other spelling of that shape -- answers the enumerator's name rather than its
ordinal.  `TONAME` requests the table with `dumpEnumNames` and reads the entry
the ordinal selects, `KATI`/`KUTC` putting the ordinal in the address modifier
and an `XTA` based on M8, the constant-pool register, reading the table at its
offset.  That word is what `%T` writes through `C/WXD`, and what `C/WX` -- the
one runtime writer with no conversion -- would have selected from the same
table.  What tells such an enum apart is
`start != -1` in its type record, the same test `checkElement` makes, so every
other scalar -- the predefined ones and the narrow ones `mkIntScl` interns --
carries `start = -1` in **both** compilers.

## Standard functions

The public numbers run from 0 through 5. Slot 6 is internal.

| Function number | Function | Implementation |
| ---: | --- | --- |
| 0 | `ABS` | Inline instruction; an integer argument switches to internal slot 6, `ABSI` |
| 1 | `SIZEOF` | Evaluated at compile time |
| 2 | `OFFSETOF` | Evaluated at compile time |
| 3 | `MALLOC` | Helper 13, `C/NW`, on both the constant- and runtime-size paths |
| 4 | `CARD` | Inline instruction |
| 5 | `MINEL` | Inline macro sequence |
| 6 | internal `ABSI` | Inline instruction; not registered by name |

Real-to-integer conversion carries no function number.  It is the unary
operator `TOINT`, which `genFullExpr` lowers to a call of helper 15, `C/TR`
(`libc/c_tr.madlen`).  `TRUNC` and `ROUND` are not standard functions; both
names are ordinary identifiers and rounding belongs in a library routine.

## Numbered runtime helpers

| Slot | Name | Selection |
| ---: | --- | --- |
| 1–4 | `C/1` … `C/4` | Entry at lexical levels 1–4. The prologue calls through M14. |
| 5 | `C/5` | Reserved entry slot. Routine nesting stops at level 4. |
| 6 | `C/MD` | Integer remainder when code generation calls a helper. |
| 7 | `C/MI` | Signed multiplication fixup through `mcMULTI`. |
| 8 | `C/DI` | Integer division when code generation calls a helper. |
| 9 | `P/1D` | Runtime constants and state. `mainProgram` reads the name directly to build the symbol at octal `074003`. |
| 10 | `C/GD` | Heap initialization in the program prologue. |
| 11 | `C/E` | Routine epilogue and explicit `return`. |
| 12 | `C/EF` | Level-1 program epilogue. |
| 13 | `C/NW` | `malloc`. A constant size goes straight to M14. `mcMALLOC` moves a computed size from ACC to M14. |
| 14 | `C/RR` | General dynamic packed load. |
| 15 | `C/TR` | `TOINT`, truncation toward zero. |
| 16–17 | `FOPEN`, `FCLOSE` | Compiler-generated file setup and cleanup. |
| 18 | `C/IT` | Final transfer in the program cleanup sequence. |
| 19 | `C/LNGPAR` | Stream a by-value struct argument of at least four words onto the stack. |
| 20 | `C/LDAR` | Dynamic packed load of a scalar or LSB-ordered record, except the specialized byte path. |
| 21 | `C/00C` | Name template used by `packedTab` to select a width table for M11. |
| 22 | `C/STAR` | General dynamic packed store. |
| 23–24 | `P/EQ`, `P/GE` | Multiword equality and ordering. |
| 25–26 | — | Reserved former Fortran bridge slots. |
| 27 | `P/NN` | Legacy Fortran entry prologue. The parser currently rejects Fortran entry definitions. |
| 28–29 | `C/SHL`, `C/SHR` | Shifts with a runtime count. Constant counts use `ASN`. |
| 30 | `C/ARGV` | Assemble the program's `argc`/`argv` arguments. |
| 31–32 | `C/LDB`, `C/STB` | Dynamic load and store of simple 8-bit elements, including `char *` and packed `char` arrays. |

Fortran calls restore integer mode with `NTR 7`. The `f+` option still marks
the next Fortran declaration for all-by-reference arguments.

Constant integer divisors can lower to shifts, masks or reciprocal
multiplication. Unsigned products and word-to-byte address scaling use the
low product directly. Address formation uses index instructions. An indirect
call uses `WTC` and `VJM`.

### Packed data and byte pointers

`genGetElt` prepares the dynamic packed index in ACC and the word base in M14.
`prepLoad` and `prepStore` select the helper. `packedTab` loads M11 at the
general helper call site. Constant indices use a word displacement and bit
slice computed during compilation.

`char *` is a linear byte index into six bytes per word. Dereferencing it
uses a packed array view with word base zero. `C/LDB` and `C/STB` carry their
own constants. They multiply by the reciprocal of six for the word offset
and derive the bit shift from the product fraction. They use M13 for the
return and clobber M10, M11 and M14. `C/STB` consumes one stacked value and
leaves the updated word in ACC, matching `C/STAR`.

`C/08` remains available for the general packed ABI. The handwritten
`PRINTF` and `STRTOL` routines still use it with `C/LDAR` to read bytes.

## Routine frames and the display

Frame words 0–2 hold the caller's frame, return link and static link. Words
3–7 save M2–M6. Parameters start at word 8 for a procedure or word 9 for a
function, with word 8 reserved for the function result. M7 addresses the
current frame, M8 the module's constants, and M15 the stack top. M2–M5 serve
as the nested display and saved registers. M6 bases the module's static block.

`C/2` through `C/4` save M2–M6 before installing the display for the new
frame. `C/E` in `libc/06-cef.madlen` restores them and preserves ACC.
Assembler routines must preserve the callee-saved registers they use.
Eligible empty nested routines return directly through M13.

`setjmp` saves six words. The first packs M7 and the return address, and the
remaining five hold M2–M6. `longjmp` restores them when bypassing the ordinary
epilogues. See `tests/58_longjmp_regs.p2c`.

## Source locations

- `mainProgram` and `regSysProc` register the built-ins and predeclare `printf`.
- `standProc` emits `BESM`, and `genFullExpr` lowers built-in functions.
- `genEntry` generates calls. `parseDecls(2)` and `defineRoutine` emit
  prologues and epilogues.
- `workmain.p2c` contains the self-hosted driver. The compiler core and its
  helper numbering live in `work.p2c` and are mirrored in `base.cc`.
