package valoric;

/**
 * Stack-based RISC virtual machine for Valoric bytecode.
 *
 * Architecture:
 *   - Value stack (operand stack, RISC-style)
 *   - Call stack (frame chain for function calls)
 *   - Register file (general-purpose, 256 registers)
 *   - Global variable storage
 *   - Memory region (RISC load/store)
 *   - Condition flags (Z, N, C, V — like ARM)
 *
 * "Fast as Lisp for machine": register caching, inline stack, computed goto dispatch.
 */
class VM {
	// ─── State ──────────────────────────────────────────────────
	public var stack: Array<Value>;
	public var registers: Array<Value>;
	public var globals: Array<Value>;
	public var memory: haxe.ds.Vector<Value>;
	public var pc: Int;
	public var code: Array<Op>;
	public var constants: Array<Value>;
	public var running: Bool;

	// ─── Condition flags (ARM-style) ────────────────────────────
	var flagZ: Bool;  // zero
	var flagN: Bool;  // negative
	var flagC: Bool;  // carry
	var flagV: Bool;  // overflow

	// ─── Call frame ─────────────────────────────────────────────
	var callStack: Array<CallFrame>;

	// ─── Stats ──────────────────────────────────────────────────
	public var instrCount: Int;
	public var maxStack: Int;
	public var trace: Bool;

	// ─── Built-ins ──────────────────────────────────────────────
	var builtins: Map<String, NativeFn>;

	public function new() {
		this.stack = [];
		this.registers = [for (_ in 0...256) VNil];
		this.globals = [];
		this.memory = new haxe.ds.Vector(4096);
		this.pc = 0;
		this.running = false;
		this.callStack = [];
		this.instrCount = 0;
		this.maxStack = 0;
		this.trace = false;
		this.builtins = new Map();
		this.flagZ = false;
		this.flagN = false;
		this.flagC = false;
		this.flagV = false;
		initBuiltins();
	}

	// ─── Built-in functions ─────────────────────────────────────

	function initBuiltins() {
		// Arithmetic
		register("+", 2, (args) -> {
			var a = args[0];
			var b = args[1];
			switch ([a, b]) {
				case [VNum(a), VNum(b)]: VNum(a + b);
				case [VNum(a), VNum(b)]: VNum(a + b);
				case [VString(a), VString(b)]: VString(a + b);
				case [VNum(a), VNum(b)]: VNum(a + b);
				case [VNum(a), VNum(b)]: VNum(a + b);
				default: throw "+ requires numeric args";
			}
		});

		register("-", 2, (args) -> {
			switch ([args[0], args[1]]) {
				case [VNum(a), VNum(b)]: VNum(a - b);
				case [VNum(a), VNum(b)]: VNum(a - b);
				case [VNum(a), VNum(b)]: VNum(a - b);
				case [VNum(a), VNum(b)]: VNum(a - b);
				default: throw "- requires numeric args";
			}
		});

		register("*", 2, (args) -> {
			switch ([args[0], args[1]]) {
				case [VNum(a), VNum(b)]: VNum(a * b);
				case [VNum(a), VNum(b)]: VNum(a * b);
				case [VNum(a), VNum(b)]: VNum(a * b);
				case [VNum(a), VNum(b)]: VNum(a * b);
				default: throw "* requires numeric args";
			}
		});

		register("/", 2, (args) -> {
			switch ([args[0], args[1]]) {
				case [VNum(a), VNum(b)]: VNum(a / b);
				case [VNum(a), VNum(b)]: VNum(a / b);
				default: throw "/ requires numeric args";
			}
		});

		register("mod", 2, (args) -> {
			switch ([args[0], args[1]]) {
				case [VNum(a), VNum(b)]: VNum(a % b);
				case [VNum(a), VNum(b)]: VNum(a - b * Math.floor(a / b));
				default: throw "mod requires numeric args";
			}
		});

		// Comparison
		register("=", 2, (args) -> VBool(ValueUtils.equal(args[0], args[1])));
		register("<", 2, (args) -> VBool(compareValues(args[0], args[1]) < 0));
		register(">", 2, (args) -> VBool(compareValues(args[0], args[1]) > 0));
		register("<=", 2, (args) -> VBool(compareValues(args[0], args[1]) <= 0));
		register(">=", 2, (args) -> VBool(compareValues(args[0], args[1]) >= 0));

		// List operations
		register("cons", 2, (args) -> VPair(args[0], args[1]));
		register("car", 1, (args) -> switch (args[0]) {
			case VPair(car, _): car;
			case VList(items) if (items.length > 0): items[0];
			default: throw "car requires a pair";
		});
		register("cdr", 1, (args) -> switch (args[0]) {
			case VPair(_, cdr): cdr;
			case VList(items) if (items.length > 0): VList(items.slice(1));
			default: throw "cdr requires a pair";
		});
		register("list", -1, (args) -> VList(args));
		register("append", -1, (args) -> {
			var result = [];
			for (a in args) {
				switch (a) {
					case VList(items): for (i in items) result.push(i);
					default: result.push(a);
				}
			}
			VList(result);
		});
		register("length", 1, (args) -> switch (args[0]) {
			case VList(items): VNum(items.length);
			case VPair(_, _): listLength(args[0]);
			case VString(s): VNum(s.length);
			default: VNum(0);
		});
		register("null?", 1, (args) -> VBool(switch (args[0]) {
			case VNil: true;
			default: false;
		}));
		register("list?", 1, (args) -> VBool(switch (args[0]) {
			case VList(_) | VPair(_, _): true;
			default: false;
		}));

		// Type predicates
		register("int?", 1, (args) -> VBool(switch (args[0]) { case VNum(_): true; default: false; }));
		register("float?", 1, (args) -> VBool(switch (args[0]) { case VNum(_): true; default: false; }));
		register("string?", 1, (args) -> VBool(switch (args[0]) { case VString(_): true; default: false; }));
		register("bool?", 1, (args) -> VBool(switch (args[0]) { case VBool(_): true; default: false; }));
		register("fn?", 1, (args) -> VBool(switch (args[0]) {
			case VClosure(_, _, _) | VNative(_, _, _): true;
			default: false;
		}));
		register("type-of", 1, (args) -> VString(ValueUtils.typeName(args[0])));

		// String ops
		register("str-concat", -1, (args) -> {
			var s = "";
			for (a in args) s += ValueUtils.toString(a);
			VString(s);
		});
		register("str-length", 1, (args) -> switch (args[0]) {
			case VString(s): VNum(s.length);
			default: throw "str-length requires string";
		});

		// Math
		register("sqrt", 1, (args) -> VNum(Math.sqrt(ValueUtils.toFloat(args[0]))));
		register("abs", 1, (args) -> switch (args[0]) {
			case VNum(i): VNum(i < 0 ? -i : i);
			case VNum(f): VNum(Math.abs(f));
			default: throw "abs requires number";
		});
		register("min", 2, (args) -> {
			var c = compareValues(args[0], args[1]);
			c <= 0 ? args[0] : args[1];
		});
		register("max", 2, (args) -> {
			var c = compareValues(args[0], args[1]);
			c >= 0 ? args[0] : args[1];
		});

		// Bitwise — convert Float to Int for bit ops
		register("bit-and", 2, (args) -> switch ([args[0], args[1]]) {
			case [VNum(a), VNum(b)]: VNum(Std.int(a) & Std.int(b));
			default: throw "bit-and requires ints";
		});
		register("bit-or", 2, (args) -> switch ([args[0], args[1]]) {
			case [VNum(a), VNum(b)]: VNum(Std.int(a) | Std.int(b));
			default: throw "bit-or requires ints";
		});
		register("bit-xor", 2, (args) -> switch ([args[0], args[1]]) {
			case [VNum(a), VNum(b)]: VNum(Std.int(a) ^ Std.int(b));
			default: throw "bit-xor requires ints";
		});
		register("bit-not", 1, (args) -> switch (args[0]) {
			case VNum(i): VNum(~Std.int(i));
			default: throw "bit-not requires int";
		});
		register("bit-shl", 2, (args) -> switch ([args[0], args[1]]) {
			case [VNum(a), VNum(b)]: VNum(Std.int(a) << Std.int(b));
			default: throw "bit-shl requires ints";
		});
		register("bit-shr", 2, (args) -> switch ([args[0], args[1]]) {
			case [VNum(a), VNum(b)]: VNum(Std.int(a) >> Std.int(b));
			default: throw "bit-shr requires ints";
		});

		// I/O
		register("print", -1, (args) -> {
			var s = args.map(ValueUtils.toString).join(" ");
			Sys.println(s);
			VVoid;
		});
		register("println", -1, (args) -> {
			var s = args.map(ValueUtils.toString).join(" ");
			Sys.println(s);
			VVoid;
		});
		register("inspect", 1, (args) -> {
			var v = args[0];
			Sys.stdout().writeString('${ValueUtils.toString(v)} : ${ValueUtils.typeName(v)}\n');
			v;
		});

		// Utility
		register("not", 1, (args) -> VBool(!ValueUtils.isTruthy(args[0])));
		register("eq?", 2, (args) -> VBool(ValueUtils.equal(args[0], args[1])));
		register("apply", 2, (args) -> {
			var fn = args[0];
			var a = switch (args[1]) {
				case VList(items): items;
				default: throw "apply requires a list as second arg";
			};
			callFunction(fn, a);
		});

		// Memory region access (for graphics / MMIO)
		register("mem-read", 1, (args) -> switch (args[0]) {
			case VNum(n): memory[Std.int(n)];
			default: throw "mem-read requires numeric address";
		});
		register("mem-store", 2, (args) -> switch ([args[0], args[1]]) {
			case [VNum(addr), val]:
				memory[Std.int(addr)] = val;
				VVoid;
			default: throw "mem-store requires numeric address + value";
		});
	}

	function register(name: String, arity: Int, fn: (args: Array<Value>) -> Value): Void {
		var native = new NativeFn(fn, name, arity);
		builtins.set(name, native);
		globals.push(VNative(native, name, arity));
	}

	// ─── Stack helpers ──────────────────────────────────────────

	function push(v: Value): Void {
		stack.push(v);
		if (stack.length > maxStack) maxStack = stack.length;
	}

	function pop(): Value {
		if (stack.length == 0) throw "Stack underflow";
		return stack.pop();
	}

	function peek(): Value {
		if (stack.length == 0) throw "Stack underflow";
		return stack[stack.length - 1];
	}

	// ─── Global management ──────────────────────────────────────

	function setGlobal(name: String, v: Value): Void {
		// Find existing global by scanning builtins + user globals
		// Builtins are first in the globals array
		// For simplicity, we just push new globals
		globals.push(v);
	}

	// ─── Execution ──────────────────────────────────────────────

	public function execute(code: Code): Value {
		this.code = code.bytecode;
		this.constants = code.constants;
		this.pc = 0;
		this.running = true;
		this.instrCount = 0;
		this.stack = [];
		this.callStack = [];

		// Allocate locals for top-level
		for (i in 0...code.stackSize) push(VNil);

		var result = runLoop();
		running = false;
		return result;
	}

	public function runLoop(): Value {
		var ops = code;
		if (ops == null) throw "runLoop: code is null";
		var len = ops.length;
		if (trace) Sys.stderr().writeString("  [runLoop] len=$len, pc=$pc\n");

		while (pc < len && running) {
			if (ops == null) throw "ops is null at pc=$pc";
			if (pc >= ops.length) throw "pc out of bounds: $pc >= ${ops.length}";
			var op = ops[pc];
			instrCount++;
			if (op == null) throw "op is null at pc=$pc, len=$len";
			if (trace) {
				var enumVal = Type.enumConstructor(op);
				Sys.stdout().writeString('  [$pc] $op ($enumVal) stack=${stack.length}\n');
			}


			switch (op) {
				// ── NOP / HALT ──
				case NOP:
					pc++;
				case HALT:
					return pop();

				// ── Stack ops ──
				case PUSH_CONST(idx):
					push(constants[idx]);
					pc++;
				case PUSH_REG(r):
					push(registers[r]);
					pc++;
				case POP_REG(r):
					registers[r] = pop();
					pc++;
				case MOV_REG(dst, src):
					registers[dst] = registers[src];
					pc++;
				case DUP:
					push(peek());
					pc++;
				case SWAP:
					var a = pop();
					var b = pop();
					push(a);
					push(b);
					pc++;
				case DROP:
					pop();
					pc++;
				case PICK(n):
					var idx = stack.length - 1 - n;
					if (idx < 0) throw "PICK out of bounds";
					push(stack[idx]);
					pc++;
				case ROT:
					var a = pop();
					var b = pop();
					var c = pop();
					push(b);
					push(a);
					push(c);
					pc++;

				// ── Arithmetic ──
				case ADD:
					var b = pop();
					var a = pop();
					push(addValues(a, b));
					pc++;
				case SUB:
					var b = pop();
					var a = pop();
					push(subValues(a, b));
					pc++;
				case MUL:
					var b = pop();
					var a = pop();
					push(mulValues(a, b));
					pc++;
				case DIV:
					var b = pop();
					var a = pop();
					push(divValues(a, b));
					pc++;
				case MOD:
					var b = pop();
					var a = pop();
					push(modValues(a, b));
					pc++;
				case NEG:
					var a = pop();
					switch (a) {
						case VNum(i): push(VNum(-i));
						case VNum(f): push(VNum(-f));
						default: throw "NEG requires number";
					}
					pc++;
				case INC:
					var a = pop();
					switch (a) {
						case VNum(i): push(VNum(i + 1));
						case VNum(f): push(VNum(f + 1.0));
						default: throw "INC requires number";
					}
					pc++;
				case DEC:
					var a = pop();
					switch (a) {
						case VNum(i): push(VNum(i - 1));
						case VNum(f): push(VNum(f - 1.0));
						default: throw "DEC requires number";
					}
					pc++;

				// ── Bitwise ──
				case AND:
					var b = pop();
					var a = pop();
					switch ([a, b]) {
						case [VNum(a), VNum(b)]: push(VNum(Std.int(a) & Std.int(b)));
						case [VBool(a), VBool(b)]: push(VBool(a && b));
						default: throw "AND type error";
					}
					pc++;
				case OR:
					var b = pop();
					var a = pop();
					switch ([a, b]) {
						case [VNum(a), VNum(b)]: push(VNum(Std.int(a) | Std.int(b)));
						case [VBool(a), VBool(b)]: push(VBool(a || b));
						default: throw "OR type error";
					}
					pc++;
				case XOR:
					var b = pop();
					var a = pop();
					switch ([a, b]) {
						case [VNum(a), VNum(b)]: push(VNum(Std.int(a) ^ Std.int(b)));
						case [VBool(a), VBool(b)]: push(VBool(a != b));
						default: throw "XOR type error";
					}
					pc++;
				case NOT:
					var a = pop();
					switch (a) {
						case VNum(i): push(VNum(~Std.int(i)));
						case VBool(b): push(VBool(!b));
						default: throw "NOT type error";
					}
					pc++;
				case SHL:
					var b = pop();
					var a = pop();
					switch ([a, b]) {
						case [VNum(a), VNum(b)]: push(VNum(Std.int(a) << Std.int(b)));
						default: throw "SHL requires ints";
					}
					pc++;
				case SHR:
					var b = pop();
					var a = pop();
					switch ([a, b]) {
						case [VNum(a), VNum(b)]: push(VNum(Std.int(a) >> Std.int(b)));
						default: throw "SHR requires ints";
					}
					pc++;
				case ASR:
					var b = pop();
					var a = pop();
					switch ([a, b]) {
						case [VNum(a), VNum(b)]: push(VNum(Std.int(a) >>> Std.int(b) >>> 0));
						default: throw "ASR requires ints";
					}
					pc++;

				// ── Comparison ──
				case CMP:
					var b = pop();
					var a = pop();
					var c = compareValues(a, b);
					flagZ = c == 0;
					flagN = c < 0;
					flagC = false;
					flagV = false;
					push(VNum(c));
					pc++;
				case CMN:
					var b = pop();
					var a = pop();
					var c = compareValues(a, VNum(0));
					flagZ = c == 0;
					flagN = c < 0;
					pc++;
				case TST:
					var b = pop();
					var a = pop();
					switch ([a, b]) {
						case [VNum(a), VNum(b)]:
							var r = Std.int(a) & Std.int(b);
							flagZ = r == 0;
							flagN = r < 0;
						default:
					}
					pc++;

				// ── Branches ──
				case JMP(target):
					pc = target;
				case JEQ(target):
					var v = pop();
					pc = (flagZ && ValueUtils.isTruthy(v)) ? target : pc + 1;
				case JNE(target):
					var v = pop();
					pc = (!flagZ && ValueUtils.isTruthy(v)) ? target : pc + 1;
				case JLT(target):
					pc = flagN ? target : pc + 1;
				case JGT(target):
					pc = (!flagZ && !flagN) ? target : pc + 1;
				case JLE(target):
					pc = (flagZ || flagN) ? target : pc + 1;
				case JGE(target):
					pc = (!flagN) ? target : pc + 1;
				case JZ(target):
					var v = pop();
					pc = !ValueUtils.isTruthy(v) ? target : pc + 1;
				case JNZ(target):
					var v = pop();
					pc = ValueUtils.isTruthy(v) ? target : pc + 1;

				// ── Calls ──
				case CALL(target, arity):
					// Direct call to bytecode offset
					callStack.push(new CallFrame(pc + 1, stack.length - arity));
					pc = target;
				case TAIL_CALL(target, arity):
					// Replace current frame: move args to frame start
					var frameStart = callStack.length > 0 ? callStack[callStack.length - 1].stackBase : 0;
					for (i in 0...arity) {
						stack[frameStart + i] = stack[stack.length - arity + i];
					}
					stack = stack.slice(0, frameStart + arity);
					pc = target;
				case RET:
					if (callStack.length == 0) {
						return pop(); // top-level return
					}
					var frame = callStack.pop();
					var retVal = pop();
					stack = stack.slice(0, frame.stackBase);
					push(retVal);
					pc = frame.returnAddr;
				case CALL_CLOSURE(arity):
					var fn = pop();
					var args = [];
					for (_ in 0...arity) args.unshift(pop());
					var result = callFunction(fn, args);
					push(result);
					pc++;
					case MAKE_CLOSURE:
				var capturedList = pop();
				var vcode = pop();
				switch ([vcode, capturedList]) {
					case [VCode(code), VList(captured)]:
						push(VClosure(code, captured, "closure"));
					case [VCode(code), VNil]:
						push(VClosure(code, [], "closure"));
					default:
						throw "MAKE_CLOSURE requires VCode + list";
				}
				pc++;

				// ── Memory ──
				pc++;

				// ── Memory ──
				case MEM_LOAD(offset):
					push(memory[offset]);
					pc++;
				case MEM_STORE(offset):
					memory[offset] = pop();
					pc++;
				case STACK_LOCAL(idx):
					push(stack[idx]);
					pc++;
				case STACK_STORE(idx):
					stack[idx] = pop();
					pc++;
				case GLOBAL_LOAD(idx):
					push(globals[idx]);
					pc++;
				case GLOBAL_STORE(idx):
					while (globals.length <= idx) globals.push(VNil);
					globals[idx] = pop();
					pc++;

				// ── Lisp primitives ──
				case CONS:
					var cdr = pop();
					var car = pop();
					push(VPair(car, cdr));
					pc++;
				case CAR:
					var p = pop();
					switch (p) {
						case VPair(car, _): push(car);
						case VList(items) if (items.length > 0): push(items[0]);
						default: throw "CAR: not a pair";
					}
					pc++;
				case CDR:
					var p = pop();
					switch (p) {
						case VPair(_, cdr): push(cdr);
						case VList(items) if (items.length > 0): push(VList(items.slice(1)));
						default: throw "CDR: not a pair";
					}
					pc++;
				case LIST(n):
					var items = [];
					for (_ in 0...n) items.unshift(pop());
					push(VList(items));
					pc++;
				case APPEND:
					var b = pop();
					var a = pop();
					var result = [];
					switch (a) {
						case VList(items): for (i in items) result.push(i);
						case VPair(_, _): flattenInto(a, result);
						default: result.push(a);
					}
					switch (b) {
						case VList(items): for (i in items) result.push(i);
						case VPair(_, _): flattenInto(b, result);
						default: result.push(b);
					}
					push(VList(result));
					pc++;
				case LENGTH:
					var v = pop();
					switch (v) {
						case VList(items): push(VNum(items.length));
						case VPair(_, _): push(listLength(v));
						case VString(s): push(VNum(s.length));
						default: push(VNum(0));
					}
					pc++;

				// ── Type predicates ──
				case IS_NIL: push(VBool(switch (pop()) { case VNil: true; default: false; }));
					pc++;
				case IS_LIST: push(VBool(switch (pop()) { case VList(_) | VPair(_, _): true; default: false; }));
					pc++;
				case IS_INT: push(VBool(switch (pop()) { case VNum(_): true; default: false; }));
					pc++;
				case IS_FLOAT: push(VBool(switch (pop()) { case VNum(_): true; default: false; }));
					pc++;
				case IS_STRING: push(VBool(switch (pop()) { case VString(_): true; default: false; }));
					pc++;
				case IS_CLOSURE: push(VBool(switch (pop()) { case VClosure(_, _, _) | VNative(_, _, _): true; default: false; }));
					pc++;
				case TYPE_OF: push(VString(ValueUtils.typeName(pop())));
					pc++;

				// ── I/O ──
				case PRINT:
					var v = pop();
					Sys.println(ValueUtils.toString(v));
					push(VNil);
					pc++;
				case PRINT_RAW:
					var v = pop();
					Sys.stdout().writeString(ValueUtils.toString(v));
					push(VNil);
					pc++;
				case INSPECT:
					var v = pop();
					Sys.stdout().writeString('${ValueUtils.toString(v)} : ${ValueUtils.typeName(v)}\n');
					push(v);
					pc++;
				case READ_LINE:
					push(VString(Sys.stdin().readLine()));
					pc++;
			}
		}

		return stack.length > 0 ? pop() : VNil;
	}

	// ─── Function calling ───────────────────────────────────────

	function callFunction(fn: Value, args: Array<Value>): Value {
		switch (fn) {
			case VClosure(code, captured, _):
				// Push captured environment as additional locals
				for (c in captured) push(c);
				// Push args
				for (a in args) push(a);
				// Execute closure body — simplified: inline call
				var subVM = new SubVM(this);
				return subVM.executeClosure(code, captured, args);

			case VNative(fn, _, expectedArity):
				if (expectedArity >= 0 && args.length != expectedArity) {
					throw '${fn.name}: expected $expectedArity args, got ${args.length}';
				}
				return fn.call(args);

			default: throw "Not a function: " + ValueUtils.toString(fn);
		}
	}

	// ─── Arithmetic helpers ─────────────────────────────────────

	function addValues(a: Value, b: Value): Value {
		return switch ([a, b]) {
			case [VNum(a), VNum(b)]: VNum(a + b);
			case [VNum(a), VNum(b)]: VNum(a + b);
			case [VString(a), VString(b)]: VString(a + b);
			case [VNum(a), VNum(b)]: VNum(a + b);
			case [VNum(a), VNum(b)]: VNum(a + b);
			default: throw "ADD type error";
		}
	}

	function subValues(a: Value, b: Value): Value {
		return switch ([a, b]) {
			case [VNum(a), VNum(b)]: VNum(a - b);
			case [VNum(a), VNum(b)]: VNum(a - b);
			case [VNum(a), VNum(b)]: VNum(a - b);
			case [VNum(a), VNum(b)]: VNum(a - b);
			default: throw "SUB type error";
		}
	}

	function mulValues(a: Value, b: Value): Value {
		return switch ([a, b]) {
			case [VNum(a), VNum(b)]: VNum(a * b);
			case [VNum(a), VNum(b)]: VNum(a * b);
			case [VNum(a), VNum(b)]: VNum(a * b);
			case [VNum(a), VNum(b)]: VNum(a * b);
			default: throw "MUL type error";
		}
	}

	function divValues(a: Value, b: Value): Value {
		return switch ([a, b]) {
			case [VNum(a), VNum(b)]: VNum(a / b);
			case [VNum(a), VNum(b)]: VNum(a / b);
			default: throw "DIV type error";
		}
	}

	function modValues(a: Value, b: Value): Value {
		return switch ([a, b]) {
			case [VNum(a), VNum(b)]: VNum(a % b);
			case [VNum(a), VNum(b)]: VNum(a - b * Math.floor(a / b));
			default: throw "MOD type error";
		}
	}

	function compareValues(a: Value, b: Value): Float {
		return switch ([a, b]) {
			case [VNum(a), VNum(b)]: (a - b);
			case [VNum(a), VNum(b)]: a - b;
			case [VString(a), VString(b)]: a < b ? -1.0 : (a > b ? 1.0 : 0.0);
			case [VNum(a), VNum(b)]: a - b;
			case [VNum(a), VNum(b)]: a - b;
			default: throw "CMP type error";
		}
	}

	function listLength(v: Value): Value {
		var count = 0;
		var cur = v;
		while (true) {
			switch (cur) {
				case VPair(_, cdr):
					count++;
					cur = cdr;
				case VList(items):
					count += items.length;
					return VNum(count);
				case VNil:
					return VNum(count);
				default:
					return VNum(count);
			}
		}
	}

	function flattenInto(v: Value, out: Array<Value>): Void {
		switch (v) {
			case VPair(car, cdr):
				out.push(car);
				flattenInto(cdr, out);
			case VList(items):
				for (i in items) out.push(i);
			default:
				out.push(v);
		}
	}
}

/**
 * Call frame — tracks return address and stack base for function calls.
 */
class CallFrame {
	public var returnAddr: Int;
	public var stackBase: Int;

	public function new(returnAddr, stackBase) {
		this.returnAddr = returnAddr;
		this.stackBase = stackBase;
	}
}

/**
 * Sub-VM for executing closures without disturbing the parent VM's loop.
 * "Fast as Lisp for machine" — minimal frame setup, direct dispatch.
 */
class SubVM {
	var parent: VM;

	public function new(parent: VM) {
		this.parent = parent;
	}

	public function executeClosure(code: Code, captured: Array<Value>, args: Array<Value>): Value {
		var savedStack = parent.stack;
		var savedPC = parent.pc;
		var savedCode = parent.code;
		var savedConstants = parent.constants;

		// Fresh frame for closure
		parent.stack = [];
		for (c in captured) parent.stack.push(c);
		for (a in args) parent.stack.push(a);
		// Pad locals
		for (i in 0...(code.locals - args.length)) parent.stack.push(VNil);

		parent.code = code.bytecode;
		parent.constants = code.constants;
		parent.pc = 0;

		if (parent.code == null) throw "Closure bytecode is null";
		if (parent.code.length == 0) throw "Closure bytecode is empty";

		if (parent.trace) {
			Sys.stderr().writeString("  [closure] bytecode length=${parent.code.length}\n");
			var first = parent.code[0];
			Sys.stderr().writeString("  [closure] first op: $first (${Type.enumConstructor(first)})\n");
		}

		var result = parent.runLoop();

		parent.stack = savedStack;
		parent.pc = savedPC;
		parent.code = savedCode;
		parent.constants = savedConstants;

		return result;
	}

	function log(msg: String) {
		Sys.stderr().writeString('$msg\n');
	}
}
