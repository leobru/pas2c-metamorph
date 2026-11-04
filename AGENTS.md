# Project Instructions

This repository is a self-hosting BESM-6 C/P2C compiler. Keep this file short:
it records workflow and invariants that are easy to violate and expensive to
rediscover. Put feature explanations beside the code or in `doc/`.

## Repository and Git

- Preserve unrelated tracked changes and untracked scratch/build files. Never
  clean the workspace unless explicitly asked.
- Use `rg` for searches and `apply_patch` for source and test edits.
- Write Git commit subjects in the past tense: `Fixed ...`, `Added ...`,
  `Replaced ...`.
- Identifiers are case-insensitive and effectively limited to eight
  characters. Make the first eight characters of new compiler identifiers
  unique.

## Compiler Layout

- `work.p2c` is the authoritative self-hosted compiler core. It is built as a
  library module and no longer contains `main`.
- `workmain.p2c` is the self-hosted driver. `wmain.o` and the library form the
  deployable `work.bin`.
- `base.cc` is the host-native mirror and bootstrap root. Mirror semantic
  compiler changes in `work.p2c` and `base.cc`; mirror driver/startup changes
  in `workmain.p2c` and the corresponding part of `base.cc`.
- `make check` is a two-module fixpoint: emulator-built `self-work.o` and
  `self-wmain.o` must match host-built `work.o` and `wmain.o` respectively.
- The runtime lives in `libc/`; diagnostic text for the work compiler lives in
  `build-ccom.dub`.

## Build and Verification

Use the narrowest relevant checks first, then the full gates:

```sh
make base
make work.o
make check
make test
./runtests.sh -work
git diff --check
```

- `runhotest.sh tests/NN_name.p2c` uses the host compiler.
- `runworktest.sh tests/NN_name.p2c` uses the emulator-hosted compiler.
- `make test` runs the host suite; `./runtests.sh -work` runs the work suite.
- Also run `runsep.sh` for separate-compilation changes and `runloadgo.sh` for
  loader/data-pool changes.
- Do not raise CPU limits to hide status 137. The runners treat a CPU cap as
  an infinite loop, including for negative tests.

### Test sidecars

- `.expected` is program output after `*EXECUTE` or `*CALL PASCOMPL`.
- `.diagnostics` makes a negative test strict: every nonempty line must occur
  in a real compiler diagnostic. Prefer it over a bare `.should_fail`.
- `.should_fail` alone is weak: it accepts any nonzero failure and does not
  pin the intended diagnostic.
- `.ntr` pins normalization-mode transitions in the generated object.
- Add regressions to both host and work paths; a host crash and a work
  miscompile can be two manifestations of the same bug.

## Parser and Symbol Invariants

- P2C is C-shaped: type-first declarations, C declarators and operators, plus
  sets and nested routines. A source file contains declarations; `main` is the
  program entry. A module without `main` is a library.
- Reserved words include the built-in type names and `const`, `typedef`,
  `enum`, `__packed`, `struct`, `union`, `static`, `if`, `else`, `switch`,
  `case`, `default`, `while`, `do`, `for`, `goto`, `break`, `continue`,
  `return`, `extern`, and `in`. `register`, `assembler`, and `fortran` are
  recognized by spelling in their special contexts, not globally reserved.
- The expression and declarator parsers are siblings inside `programme`.
  Declaration-time expressions must call `expression()` directly; do not
  re-enter `statement()`.
- `expression()` consumes the first token unless `readNext == false`. A caller
  already positioned on the first expression token must clear `readNext`.
  Missing-keyword recovery must do the same or it swallows the first operand.
- Error recovery must consume something. Leaving `statement()` on an
  unhandled token makes `defineRoutine`'s statement loop spin forever.
- `parseLiteral` parses but does not consume its literal token.
- `constExpr` evaluates through the normal expression parser and
  `takeConstFromExpr`; the latter accepts only a folded one-word `GETENUM`.
- Constants and enum literals are `ENUMID` records. Their value occupies the
  enum `value`/routine-variant `high` storage.

### Lookup modes

`inSymbol()` resets `lookupMode` to `lookup2` after each token:

- `lookDef`: current-scope definitions; sets `isDefined` and does not promote
  typedef names to `TYPESY`.
- `lookUse`: ordinary lookup across scopes; promotes typedef names.
- `lookField`: field lookup by spelling and owning record type.

Set both globals when a mode must survive more than one token, and restore
both afterward. Set definition mode before `parseTypeRef`, because that call
reads the declarator name. `markTypeSym` performs the scope-independent typedef
promotion needed after definition-mode reads.

### Declarators and routines

- `parseDclAt` owns declarator precedence. Pass stack base 0 for an outer
  declarator and the current `declOpCount` for a nested type name/signature.
  Never initialize parser scratch from its incoming global value.
- A routine declarator is a name with only pointer operators followed by a
  parameter list. Parenthesized or array declarators remain variables.
- Routine headers always include parentheses. A definition that completes a
  declaration restates the full header; result and parameter types must match
  exactly.
- Parameters live permanently in the routine's `sigrec` chain. Transient
  `identrec` formals are created after the scope mark and removed before arena
  rollback. Array parameters become pointers to their elements.
- A formal name is optional. `()` is the only empty parameter list; `f(void)`
  is one parameter in this language.
- `...` must be last and must follow a named parameter. Variadic actuals are
  one word each and are evaluated before mandatory actuals.
- Function pointers use ordinary C declarators and postfix calls. Nested
  routines cannot be used as function-pointer values because an indirect call
  cannot establish their display.
- Routine nesting stops at level 4. M2-M5 are display/saved registers; M6 is
  reserved for the module's private static block.

## Type and Value Semantics

- `int`, `short`, and `long` use the signed integer type. `unsigned` has its
  own scalar type because it selects low-half multiplication; a `U` literal
  suffix produces that type. Other scalar compatibility remains permissive.
- There is no predefined null pointer. Source commonly declares:

  ```c
  typedef void *anyptr;
  const NULL = (anyptr)0;
  ```

- Casts use C spelling, `(TypeName)value`, and apply to one unary expression.
  Pure retypes require equal word sizes. `int`/`float` casts perform numeric
  conversion through `castArith`.
- `sizeof` is measured in BESM-6 words; `sizeof(void) == 1`.
  `offsetof(TypeName, field)` returns a word offset, including the containing
  word for a packed field.
- Pointer arithmetic steps in pointee units. It is invalid for `void *` and
  pointers to routines. `char *` is different: it is a byte index into flat
  memory, six bytes per word.
- Unary `&` preserves the lvalue type. `&a` points to an array; array-to-pointer
  decay occurs only in value contexts that require it.
- Arrays are zero-based, never assignable, and decay to their first element in
  assignment-to-pointer, arithmetic, comparison, dereference, argument, and
  pointer-return contexts. Array parameters are pointers.
- A missing array extent is legal only for an initializer-sized array or an
  array parameter.
- Single quotes produce a character or packed word tag. Double quotes produce
  packed character arrays and include the terminating NUL in their type.
- Every array type is interned. Every arena rollback must go through
  `myrollup`, which unlinks interned records above the mark before `rollup`.

## Records, Initializers, and Storage

- `struct` and `union` share `kindStruct`; union fields overlap and size is the
  maximum member size. Inline anonymous records promote their fields. Named
  nested union fields and a C tag namespace remain TODOs.
- `__packed struct` allocates fields from the high end; `__packed __lsb struct`
  allocates from bit 0. A C-style `field:width` makes the containing record
  packed.
- Globals and explicit statics may have load-time initializers. Initializers
  contain absolute words only; relocatable addresses are rejected.
- A string initializes a character array as contents, not a pointer. An
  omitted array extent is inferred from the words emitted by the initializer.
- Plain globals use the M1 data area. Named `extern` data uses a loader-merged
  external block. Explicit `static` data uses the zero-filled private `CSTA`
  common based by M6, with lexical scope retained in the symbol record.
- Static variables are legal at file or routine declaration scope, support
  constant initializers, and persist for the module lifetime. Static routine
  declarations and declarations after statements are rejected.
- Entry routines set module-wide M6/M8 bases. Marking an entry definition
  `fortran` is currently disabled in both parsers; keep `runfortran.sh`'s
  expectations aligned if it is restored.

## Expression and Codegen Invariants

- Builder globals follow one convention: `arg1Type` is the left operand and
  `arg2Type` the right. Mixed-type and pointer rules depend on the order.
- A branch condition accepts kinds through `kindPtr`; it is not restricted to
  `boolType` or `intType`. Packed scalar fields are valid conditions.
- Branches read omega. The load emitted for a condition can be semantically
  required even when ACC already holds the same value. Preserve `mdNoElide`
  and use `omegaIsZeroTest` for statement branches and short-circuit operands.
- `RMWASSIGN` must stay outside the `GETELT..ALNUM` load-result operator range.
  `NOTOP` and `COMMAOP` wrappers must not hide the underlying condition.
- `&&` and `||` validate each operand as a condition; they do not require the
  two operand types to match.
- `insnltyp.st` is meaningful for every list, including `ilRVAL`:
  `stWORD`, `stSLICE`, or `stPACKED`. Initialize it on every new list and reset
  it to `stWORD` after loading. `f(x).packedfield` depends on this.
- `addrmd`, `payload`, and `disp` jointly describe an `ilLVAL` address. Do not
  rewrite one without preserving the others. `setAddrTo` is the normalizer.
- Dereferencing a right-aligned pointer field needs no shift or mask: `WTC`
  and `ATI` use the low address bits. `genDeref` clears the slice state in that
  case.
- Multiword assignment currently copies correctly only when its result is not
  reused. Chaining (`a = b = c`) and `(a = b).field` remain broken; see
  `TODO.md` and `TODO_multiword.md`.
- A mixed `intvar += realexpr` is also a known limitation; use
  `intvar = intvar + realexpr`. The reverse direction works.

### Internal indexing and allocation

- Compiler scratch arrays indexed by counts are zero-based: `declOps`, label
  tables, ranges, constant pools, and similar arrays store then increment and
  scan `[0, count)`. `indexreg`, `helperMap`, `helperNames`, `objBuffer`, and
  `insnBuf` are intentionally one-based.
- Do not restyle the sorted FCST and symbol-table searches into one another.
  Their bounds and equality tests differ.
- `MAXFORMALS` is 16. The source comment above it contains the design for
  lifting the bound; no current test reaches it.

## Calls and ABI

- M13 is the call link, M14 a work/argument register, and M15 the stack pointer.
  M2-M6 are callee-saved for generated calls; assembler externals must preserve
  them manually.
- A multiword struct argument occupies one signature slot per word. Small
  structs are pushed word by word; values at or above `loopArgSz` use
  `C/LNGPAR`. The formal type, not the actual expression, chooses by-value
  width versus address passing.
- `register TYPE *p = expr;` is allowed only at the start of a statement block
  and only for pointers to structs. It pins the pointee base in an index
  register and uses spill/reload machinery when registers run out.
- `printf` is a predeclared variadic assembler routine; every variadic actual
  is one word. `%s` expects a NUL-terminated packed character array and `%a`
  prints one six-character word.
- Files are 30-word FCB objects operated on by libc routines. Consult
  `FILE.md` before changing file layout or packed-file behavior.
- Consult `Besm6_Instruction_Set.md` for instruction semantics rather than
  inferring them from mnemonics.

## Diagnostics

- `error(N)` indexes the diagnostic table. `requiredSymErr(sym)` uses
  `sym + 88`; adding or reordering a `Symbol` renumbers token diagnostics.
- Keep the runtime `PASMITXT` table in `build-ccom.dub` and the host
  `pasmitxt()` table in `base.cc` synchronized.
- Preserve `printErrMsg`'s remapping and prefix/suffix behavior. Errors 17 and
  20 deliberately depend on it.
- After changing symbols or diagnostics, run focused negative tests through
  both `runhotest.sh` and `runworktest.sh`; the host table alone cannot verify
  the runtime table.

## Known Work

- `TODO.md` is the concise authoritative list of unfinished language/compiler
  work.
- `TODO_multiword.md` describes the confirmed multiword-assignment-result bug
  and its intended fix.
- `FILE.md` records unresolved packed multiword file behavior and FCB questions.
