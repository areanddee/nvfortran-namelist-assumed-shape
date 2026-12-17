# nvfortran: namelist READ from an assumed-shape internal file gets no record count

**Affected:** NVIDIA HPC SDK nvfortran 26.11-0 and 24.7-0 (the two versions
tested), x86-64 Linux (Ubuntu 22.04, AMD EPYC 7R32). Same result at `-O0` and
`-O2`, and with `-g`, `-Mbounds`, `-Mchkptr`, `-Msave` and `-acc`.

## Summary
For

```fortran
subroutine by_shape (f, ios)
    character (len = *), intent (in) :: f (:)     ! assumed shape
    integer, intent (out) :: ios
    read (f, nml = t_nml, iostat = ios)
end subroutine
```

the compiler calls `pgf90io_nmlr_intern_inita_i8` with a pointer to a stack
slot for the number of records (its 2nd argument), but **never stores
`size (f)` in that slot**. The runtime reads whatever the stack held. For an
explicit-shape dummy `f (n)` the compiler stores `n` there first, and the read
is correct.

## Effect
- If the stale value is large, the read works, which hides the defect.
- If it is 0, negative, or smaller than the record number of the group's
  closing `/`, the READ returns `iostat = -1` (end of file), with the group
  unread or partly read.
- The common FMS pattern `subroutine x_init (input_nml_file, ...)` with
  `character (len = *), intent (in) :: input_nml_file (:)` is exposed. FMS's
  `check_nml_error` treats a negative iostat as "group not present", so a
  model can **silently run with its namelist defaults**. Whether it does
  depends on the stack contents: we saw it intermittently on one machine, and
  every time under valgrind.

## Reproducer
- `nmlrec.F90` reads a 5-record internal file,
  `&t_nml / a = 1.5 / k = 7 / (blank) / /`, through two routines that differ
  only in the dummy's declaration: `by_shape (f)` with `f (:)`, and
  `by_size (f, n)` with `f (n)`.
- Before each call, `fill_stack.c` leaves a chosen value `v` on the stack
  where the reading routine's frame will lie: a deterministic stand-in for
  "whatever the stack held".
- `run.sh` builds and runs both with nvfortran at `-O0` and `-O2`, and with
  gfortran.

```
bash run.sh                   # nvfortran from PATH
bash run.sh /opt/nvidia/hpc_sdk/Linux_x86_64/26.11/compilers/bin/nvfortran
```

| stack value `v` | nvfortran 26.11 and 24.7, `-O0` and `-O2`: `f (:)` | `f (n)` | gfortran 11: both |
|---|---|---|---|
| 0 | `iostat -1`, nothing read (`a -1.0 k -1`) | `iostat 0`, `a 1.5 k 7` | `iostat 0`, `a 1.5 k 7` |
| 2 | `iostat -1`, only `a` read (`a 1.5 k -1`) | `iostat 0`, `a 1.5 k 7` | `iostat 0`, `a 1.5 k 7` |
| 100 | `iostat 0`, `a 1.5 k 7` | `iostat 0`, `a 1.5 k 7` | `iostat 0`, `a 1.5 k 7` |

Expected: `iostat 0, a 1.5, k 7` in every case. The full outputs are in
`nvfortran-26.11.txt` and `nvfortran-24.7.txt`.

## Disassembly
nvfortran 26.11-0, `-O2`, `objdump -d -r`; 24.7-0 gives the same code.

Explicit shape: `n` is loaded and stored in the slot, then the slot's address
is passed.
```
nmlrec_mod_by_size_:
  c9:  movslq (%rsi),%rax            ; n
  ...
  e4:  mov    %rax,0x8(%rsp)         ; store n in the slot
  eb:  call   pgf90io_src_info03a
  f0:  lea    0x8(%rsp),%rsi         ; 2nd argument: &slot
  ...
 105:  call   pgf90io_nmlr_intern_inita_i8
```

Assumed shape: the slot's address is passed and nothing is stored there. The
descriptor (4th argument of `by_shape`, in `%rcx`) is used only for the length
argument; its extent is never read.
```
nmlrec_mod_by_shape_:
  45:  sub    $0x10,%rsp
  ...
  63:  call   pgf90io_src_info03a
  68:  lea    0x8(%rsp),%rsi         ; 2nd argument: &slot, never written
  6d:  mov    $.rodata+0x8,%edx
  72:  mov    %r15,%rdi
  75:  mov    %r14,%rcx
  78:  mov    %rbx,%r8
  7d:  call   pgf90io_nmlr_intern_inita_i8
```

## Other evidence
- **gdb:** in a full application, breaking at `pgf90io_nmlr_intern_inita_i8`
  and setting `*(long *)$rsi` to 0 or 2 reproduces the failure; 5 or more
  removes it.
- **valgrind memcheck:** "Conditional jump or move depends on uninitialised
  value(s) … created by a stack allocation" in the reading routine, used in
  `_f90io_nml_read`.

## Workaround
Pass the array on to a routine with an explicit-shape dummy before the READ.
Where the source cannot change, supply the count at the runtime entry.

## Question
Does the new LLVM Flang-based nvfortran (26.11 beta) have the same defect?

## Licence
MIT (see `LICENSE`).
