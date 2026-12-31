# Conventions

The game is hand-written ARM64 assembly for macOS. `src/` holds only `.s`, `.inc` and one Metal shader file. No C, Objective-C, Swift or Rust, no compiler output (`-S`), no disassembly. Read `reference/horizon` (the Rust original, commit 20fba7c) for behaviour, then write the assembly yourself.

`src/inc/contract.inc` owns struct layouts and ids, `src/inc/macros.inc` the macros, `docs/API.md` every exported signature. Do not change those files or another module's files. If the contract is wrong or lacks something, work around it and say so in your report.

## Darwin ARM64 rules
- `;` starts a comment. `%%` separates statements on one line. Immediates take `#`.
- Exported and libc symbols start with `_`. Functions in dylibs: plain `bl _name`. Data in dylibs: `GOT x0, _name`.
- Never touch x18. Keep sp 16-byte aligned at every call.
- Callee-saved: x19-x28, x29, x30, low 64 bits of v8-v15. Everything else dies at a call, x0-x17 and v0-v7, v16-v31, including calls to libc and `MSG`.
- Variadic arguments (`printf`, `snprintf`, `open`'s mode) all go on the stack, 8 bytes each, after the named ones.
- 32-bit arguments: the upper half of the register is undefined. Extend (`sxtw`, `uxtw`) before using one as an index.
- By value: CGRect/MTLClearColor in d0-d3, CGSize/CGPoint in d0-d1. By pointer: any struct over 16 bytes that is not all floats (MTLRegion, MTLViewport is 6 doubles so also by pointer). MTLSize (3 x u64) by pointer.
- `b.cond`/`cbz` reach 1 MB, `tbz` 32 KB. Numeric local labels (`1:`, `1b`, `1f`) or `L`-prefixed ones.
- `cmp`/`add` immediates are 12 bits (optionally shifted by 12). Use MOV32/MOV64 for others. Field offsets over 4095*size need an `add` first (CH_LIGHT is 99904).
- fcmp with NaN: `b.lt` is true for unordered, `b.mi` is false. `b.gt`/`b.ge` are false for unordered.

## Macros
`FN _name` starts an exported function. `ENTER bytes` / `LEAVE` save and restore everything callee-saved and give `bytes` of locals at `[sp]`. Use bare leaf code where speed matters. `ADR x0, label`, `GOT x0, _sym`, `CSTR x0, "text"`, `MOV32`, `MOV64`. Objective-C: receiver in x0, args from x2, `MSG "selector:"`; class objects `CLS x0, NSString`.

## Exactness
Code marked **exact** in API.md must return the same bits as Horizon. Never use `fmadd`, `fmsub` or `fmla` there unless the Rust says `mul_add`. Keep the order of additions. Do f32 work in s registers and f64 work in d registers, and convert where the Rust casts. Compare bits in tests, not epsilons.

## Threads
Chunk generation, lighting, meshing and saving run on worker threads. Those functions must be reentrant: scratch memory on the stack (threads have 1 MB) or from malloc, no mutable globals after init.

## Tests
One `test/t_<module>.s` per module with `.include "test.inc"` and `_main`. Call the code under test with `CKCALL _fn`, which also checks callee-saved registers and sp. `CHECK "what", xN` records x0 as pass/fail with an index. Load fixtures with `_t_fixture`. End with `CSTR x0, "module"`, `bl _t_done`, and return its w0. `test/t_rt.s` is an example. Run `tools/t.sh <module> <dependencies...>`.
Expected values come from the fixtures, from the Rust source or from arithmetic you can do by hand, never from the code under test. Cover edges: negative coordinates, chunk borders, world top and bottom, empty input.

## House rules
- Comment what a block of code does and why, not what each instruction does. Give each function a one-line header with its arguments.
- No commits, no `git` writes, no cargo, no installs, no subagents. Small assembles and single-module tests are fine.
- Do not open windows. Rendering tests are offscreen.
- Never copy Mojang assets, text or code into the repo, `test/`, `docs/` or any file outside `build/`. The game reads textures, font and sounds at run time from the player's own install and keeps them in memory only. Tests that need them read the local install and print SKIP when it is missing. PNGs made for checking go to `build/`.
- Never open the Minecraft launcher's own account files (`launcher_msa_credentials.bin`, `launcher_accounts*.json`) or anyone else's saved tokens. No test talks to Microsoft, Xbox or Minecraft servers.
- Assembler symbols: `LOCAL_INSTALL` (interim personal build, `make local`: a Minecraft install whose client jar has the official SHA-1 stands in for sign-in; not for distribution), `HARNESS` (test build: no ownership gate, refuses to run without `--offscreen`) and `TEST_ENDPOINTS` (sign-in servers replaced by a local mock). The normal build defines none of them, and nothing at run time (flag, variable, file) may stand in for them. Use `.ifdef`.

## Fallbacks with .weak_definition
Apple's linker takes the first label of a section as a strong one, whatever `.weak_definition` says. If the real function joins the build later, linking fails with "duplicate symbol". Put `.p2align 2` and one `.long 0` in front of the first weak label of a section. Give a section of your own an alignment: without it the code can start at an odd address.

## Lists of names
A list of names separated by `\0` must not be in `__TEXT,__cstring`: the linker takes that section apart at every NUL and may move or merge the pieces. Walking the list then works in a module test and fails in the game. Put it into `__TEXT,__const`.

## Disk
The disk is nearly full. Turn pictures you keep into PNG (`uv run --no-project --with pillow python3 …`) and delete the BMP. Delete your own test worlds, build copies and old result folders as soon as the result is written down.

- **Memory rule**: one large process at a time per agent. At most three games side by side. On Dec 29 several comparisons at once filled swap, and swap filled the disk. Read big worlds chunk by chunk, and quit lldb when you are done.
## Keep the tree linking

Before you leave a changed file in `src/`, run `sh tools/linkall.sh`: it assembles every module, links, and takes about four seconds. An "undefined symbol" there stops everybody. A call to something that is still in a waiting patch belongs into that patch, or goes through a function pointer or a weak stub. Scripts that replace text must check that the place occurs exactly once.
A module that is in MODS must link with the shared tree at every moment. Develop larger changes in your private copy and move the file to `src/` when it is done, together with the patch for what it needs elsewhere.

## Numeric labels and patches

`b.eq 46f` goes to the *nearest* `46:`. A patch that puts a second `46:` in between silently sends an untouched
branch elsewhere; that broke trading once. Before you hand in a patch for an existing function, compare the folder
before and after: `python3 tools/labelcheck.py OLD_SRC NEW_SRC` must say `0 redirected`.

## Disk

The queue starts nothing below 2 GB free on the Mac (since 2026-12-29). A test script deletes its own `.bmp` pictures and worlds when it has passed; pictures worth keeping are kept as PNG (`sips -s format png`). Never raise or bypass the queue's minimum.
