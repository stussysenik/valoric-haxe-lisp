# Contributing to Valoric

Valoric is a language for the age of AI-generated code. We want it to be:

- **Minimal** — every opcode earns its place
- **Fast** — the VM should be competitive with LuaJIT
- **AI-navigable** — an LLM should be able to read, write, and optimize Valoric bytecode
- **Useful** — real programs, real graphics, real memory control

## How to Contribute

### 1. Language Design

Propose new opcodes or language forms via GitHub Discussions. We want:

- Graphics/rendering primitives (framebuffer ops, pixel packing)
- Memory-mapped I/O for embedded/ GUI use
- SIMD-style vector operations
- Better closure/continuation support

### 2. Compiler & Optimizer

The compiler (`src/valoric/Compiler.hx`) lowers Lisp to RISC bytecode. The optimizer (`src/valoric/Optimizer.hx`) improves it. Ideas:

- Constant folding across basic blocks
- Register allocation (currently stack-only)
- Type inference for unboxed arithmetic
- Dead store elimination

### 3. VM Performance

The VM (`src/valoric/VM.hx`) is a simple stack machine. It could be:

- A register machine (less stack shuffling)
- A JIT (compile hot loops to native code)
- A threaded-code interpreter (computed goto)

### 4. Editor Support

The VSCode extension (`editors/vscode/`) needs:

- Bracket matching / rainbow parentheses
- Indentation rules
- Snippets for common forms
- Inline bytecode view (show compiled ops on hover)

### 5. Tests

Add programs to `test/` that exercise:

- Recursive functions
- List processing
- Arithmetic edge cases
- Memory operations

## Development Setup

```bash
# Install Haxe 4.3+
# https://haxe.org/download/

# Build & run
make interp                    # Fastest development loop
neko bin/valoric.n --repl      # REPL

# Build VSCode extension
cd editors/vscode
npm install
code .                         # F5 to launch extension host
```

## Code Style

- Tabs for indentation (Haxe convention)
- Comments explain *why*, not *what*
- Every PR needs a test case
- Bytecode changes require updating `Op.hx` + `OpEncoder.hx`

## License

By contributing, you agree your contributions will be licensed under MIT.
