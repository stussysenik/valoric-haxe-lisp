# Valoric — Lisp-Native Rewrite Plan

## Goal

**Rewrite Valoric in Lisp syntax and operate in a Lisp development environment to dramatically accelerate development.**

## Why

Valoric is *already conceptually a Lisp* — S-expressions, cons cells, lambdas, symbolic compilation. But the current implementation is written in Haxe, which means:

- Every S-expression the compiler processes has to be parsed from text into Haxe data structures
- Pattern matching on AST nodes is verbose (classes + switch statements)
- The "code is data" property is lost — Valoric source code is just strings to the Haxe runtime
- Macros and metaprogramming (the #1 reason to use Lisp) are impossible in the host language

By rewriting in Lisp (Common Lisp / SBCL target), we get:

1. **Homoiconicity** — Valoric source code is *literally* Lisp data. The compiler is just a function that transforms lists. No parser needed beyond `read`.
2. **Macros** — The compiler itself becomes macro-extensible. New Valoric forms (pattern matching, async, etc.) are just `defmacro`.
3. **REPL-driven development** — Compile and test Valoric programs interactively, one expression at a time. No build step.
4. **Faster iteration** — A language designed for symbolic computation implementing a symbolic language. The impedance mismatch drops to zero.
5. **Self-hosting path** — Eventually Valoric can compile itself, which is the ultimate Lisp tradition (as every serious Lisp has done).

## Direction

### Phase 1: Core in Lisp
- Port the VM, opcodes, and runtime to Common Lisp
- Valoric source is read via `read` — no separate lexer/parser phase
- Compiler is a set of `defmethod` dispatch on AST node type
- All 65 RISC opcodes preserved
- REPL works out of the box

### Phase 2: Macros & Extensibility
- Compiler becomes macro-aware
- `define-macro` in Valoric itself
- Standard library written as Valoric macros (when, unless, cond, etc.)

### Phase 3: Self-hosting
- Rewrite the Valoric compiler *in Valoric*
- Bootstrapping via the Lisp-hosted compiler
- VM can be incrementally rewritten in Valoric itself

## Immediate Next Steps

1. Set up SBCL + Quickload project structure
2. Port `Op.hx` → `op.lisp` (opcode definitions as CLOS classes or structs)
3. Port `V.hx` → `value.lisp` (value type hierarchy)
4. Port `VM.hx` → `vm.lisp` (the core execution loop)
5. Write the compiler as list-transforming functions
6. Build the REPL

## Target Environment

- **SBCL** (Steel Bank Common Lisp) — native code, fast, mature
- **Emacs + SLIME** or **VSCode + Alive** for development
- **ASDF** for build system
- **FiveAM** for testing

---

*The machine is simple. Code is data. Speed is real.*
