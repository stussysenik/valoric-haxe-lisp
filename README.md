# Valoric

**A Lisp with RISC-assembly primitives — as fast as Lisp for the machine, as rich as ARM assembly.**

Valoric is a generative multi-paradigm programming language built from first principles: minimal Lisp S-expressions that compile to a dense RISC-style bytecode, executed by a stack-based VM with ARM-inspired condition flags.

> **Why?** Because AI agents need a language they can reason about, generate, and optimize. Code is data. The machine is simple. Speed is real.

## Quick Start

```bash
# Build
make interp        # Interpreted (fastest development loop)
make native        # C++ native binary (fastest execution)
make js            # JavaScript (browser/Node)

# Run
./bin/valoric --repl                      # Interactive REPL
./bin/valoric --file test/fibonacci.val    # Run a file
./bin/valoric --trace --file test/sort.val # Trace bytecode + optimizer

# Or with neko (pre-built)
neko bin/valoric.n test/arithmetic.val
```

## Language

```lisp
;; Everything is an S-expression
(+ 1 2)                          ; => 3

;; Functions are lambdas
(def square (lambda (x) (* x x)))
(square 7)                       ; => 49

;; Recursion with accumulator
(def fact
  (lambda (n)
    (if (<= n 1)
        1
        (* n (fact (- n 1))))))
(fact 10)                        ; => 3628800

;; Lists and cons cells
(cons 1 (cons 2 (cons 3 nil)))   ; => (1 2 3)
(car (list 10 20 30))            ; => 10

;; Let bindings
(let ((x 10) (y 20))
  (+ x (* y 2)))                 ; => 50
```

## Architecture

```
Source (.val)
    │
    ▼
┌──────────┐    ┌─────────┐    ┌──────────┐    ┌──────┐
│  Lexer   │───▶│  Parser │───▶│ Compiler │───▶│Optimizer│
│ (tokens) │    │  (AST)  │    │ (RISC ops)│    │(peephole)│
└──────────┘    └─────────┘    └──────────┘    └──────┘
                                    │
                                    ▼
                              ┌──────────┐
                              │   VM     │
                              │ (stack + │
                              │ registers│
                              │ + flags) │
                              └──────────┘
```

### RISC Opcodes (65 primitives)

The compiler lowers Lisp forms into these primitives — as expressive as ARM assembly:

- **Stack**: `PUSH_CONST`, `DUP`, `SWAP`, `DROP`, `ROT`, `PICK`
- **Arithmetic**: `ADD`, `SUB`, `MUL`, `DIV`, `MOD`, `NEG`, `INC`, `DEC`
- **Logic**: `AND`, `OR`, `XOR`, `NOT`, `SHL`, `SHR`, `ASR`
- **Comparison**: `CMP`, `CMN`, `TST` (set condition flags)
- **Branches**: `JMP`, `JEQ`, `JNE`, `JLT`, `JGT`, `JZ`, `JNZ` (flag-based)
- **Calls**: `CALL`, `TAIL_CALL`, `CALL_CLOSURE` (proper tail recursion)
- **Memory**: `MEM_LOAD`, `STORE`, `STACK_LOCAL`, `GLOBAL_LOAD/STORE`
- **Lisp**: `CONS`, `CAR`, `CDR`, `LIST`, `APPEND`, `LENGTH`
- **I/O**: `PRINT`, `INSPECT`, `READ_LINE`

### Optimizer Passes

The peephole optimizer finds "missed improvements" the naive compiler emits:

1. **Dead code elimination** — unreachable after `JMP`/`RET`/`HALT`
2. **Peephole patterns** — `DUP, DROP → nil`, `SWAP, SWAP → nil`
3. **Tail-call optimization** — `CALL, RET → TAIL_CALL`
4. **Jump threading** — `JMP addr` where `addr` points to another `JMP`
5. **NOP collapse** — remove inserted `NOP` instructions

## VSCode Extension

```bash
cd editors/vscode
npm install
# Press F5 to launch Extension Development Highlight
```

Features:
- Syntax highlighting (`.val`, `.vrc`, `.valoric`)
- Error diagnostics (lexer/parser errors underlined)
- Hover documentation for all builtins
- Auto-completion (builtins + keywords)
- Run file command (`Ctrl+Shift+R`)
- Integrated REPL terminal

## LSP Server

The Language Server Protocol implementation provides IDE features:

```bash
# Build the LSP server
haxe -cp src -main valoric.lsp.Main -js editors/vscode/out/lsp-server.js -D js-es=6
```

## GUI, Rendering & Graphics Memory

Valoric is designed for systems programming where you need:

- **Direct memory control** — `MEM_LOAD`/`MEM_STORE` for framebuffer access
- **Bitwise operations** — `bit-and`, `bit-or`, `bit-xor`, `bit-shl/shr` for pixel manipulation
- **Fast inner loops** — tail-call optimization for render loops
- **Cons cell memory model** — predictable allocation, no GC pauses

The bytecode is dense enough to be JIT-compiled to native code for real-time rendering.

## Project Structure

```
valoric-haxe-lisp/
├── src/
│   ├── Main.hx              # Entry point (CLI + REPL)
│   └── valoric/
│       ├── Lexer.hx         # Tokenizer
│       ├── Parser.hx        # S-expression parser
│       ├── Compiler.hx      # AST → RISC bytecode
│       ├── Optimizer.hx     # Peephole optimization
│       ├── VM.hx            # Stack-based VM
│       ├── Op.hx            # 65 RISC opcodes
│       ├── V.hx             # Value types
│       ├── Code.hx          # Compiled function object
│       ├── NativeFn.hx      # Builtin function wrapper
│       ├── Builtins.hx      # Shared builtin registry
│       ├── ValueUtils.hx    # Display + equality
│       └── lsp/
│           ├── LSP.hx       # Language Server Protocol
│           └── Main.hx      # LSP entry point
├── editors/vscode/          # VSCode extension
├── test/                    # Example programs
├── bin/                     # Build output + caffeinate scripts
├── build.hxml               # Haxe build config
└── Makefile                 # Build shortcuts
```

## License

MIT — see [LICENSE](LICENSE)
