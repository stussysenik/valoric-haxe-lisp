# valoric-haxe-lisp

Haxe compiles S-expressions into 65 RISC opcodes for a stack VM.

**Reviewed 2026-11-27** · 2026-08-15 → 2026-08-20 · 7 commits

- **What it is** — Lexer, parser, compiler, peephole optimizer, VM, and LSP in one Haxe tree
- **Focus** — Gives generated code a small, inspectable instruction set
- **Learning outcome** — Write Lisp, run it interpreted or native, and trace the emitted bytecode
- **Innovation** — Peephole rewrites such as `CALL, RET` → `TAIL_CALL` remove redundant work before execution
- **Build** — 5 days, 7 commits

## Screenshots / evidence

`haxe -cp src --run Main --help`, run 2026-11-27 (compiler warnings omitted):

```
Valoric — Lisp with RISC primitives

Usage: valoric [options] [file]

Options:
  -f, --file FILE    Run a .val file
  -h, --help         Show this help
```

## Run

```bash
make interp
make native
make js
./bin/valoric --repl
./bin/valoric --file test/fibonacci.val
./bin/valoric --trace --file test/sort.val
neko bin/valoric.n test/arithmetic.val
```
