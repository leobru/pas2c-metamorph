# Preserve Multiword Assignment Results

## Summary

- Fix `base.cc` and `work.p2c` so an assignment of a multiword value remains
  usable as an expression.  Plain struct copying works, but the assignment
  loses its result after emitting that copy.
- Cover chained assignments (`a = b = c`, `*pa = *pb = *pc`) and consumers of
  the result such as `(a = b).field`.
- The current host compiler segfaults on these forms; the work compiler emits
  the inner copy but uses a bogus value or address for the enclosing expression.

## Implementation

- In the multiword `genCopy` path:
  - Compute the destination in I12 and source in I14 as currently.
  - Save the destination address on the stack before `genOneOp` commits the
    copy instruction list and clears `insnList`.
  - Emit the existing multiword copy loop unchanged.
  - Reuse the saved lhs `insnList` object as an `ilLVAL` result for the copied
    destination, avoiding another heap allocation.
  - Give that result deferred instructions which pop the saved address with
    `WTC SP` and materialize it through the existing `setAddrTo(14)` path.
- Make `genCopy` settle the assignment-result metadata itself:
  - Single-word assignments remain `ilRVAL` with ACC as their result.
  - Multiword assignments return an addressable `ilLVAL` carrying the assigned
    type and destination address.
- Simplify the `opfASSN` caller to call `genCopy` and return.  Remove the
  `insnList == NULL` bailout and the shared metadata overwrite, which cannot
  describe both the single-word ACC result and the multiword address result.
- Keep `base.cc` and `work.p2c` structurally equivalent for self-host fixpoint
  stability.

## Tests

- Extend `tests/36_chain_assign.p2c` with:
  - Direct chained assignment of five-word structs.
  - Chained assignment through three struct pointers.
  - Field selection from a multiword assignment result.
  - Distinct values in every field, verifying both destinations receive all
    words and the enclosing expression reads the assigned destination.
- Re-run the existing `chain.c` reproducer through both the host and work
  compilers, requiring clean compilation and correct values rather than a host
  segfault or a bogus work-compiler result.
- Verify:
  - focused `runhotest.sh` and `runworktest.sh` coverage
  - `make base`
  - `make work.o`
  - `make test`
  - `./runtests.sh -work`
  - `make check`

## Assumptions

- Scope remains limited to `base.cc`, `work.p2c`, and the main tests.
- The fix applies to every assignable multiword value; structs and pointers to
  structs are the regression targets.  Arrays remain non-assignable.
- A small push/pop cost for multiword assignments is acceptable to preserve
  correct chaining and computed-lvalue behavior.
