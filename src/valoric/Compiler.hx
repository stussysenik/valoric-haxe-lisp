package valoric;

/**
 * Compiler: transforms high-level Lisp Expr into flat RISC bytecode.
 *
 * Passes:
 *   1. Macro expansion
 *   2. Desugar -> CExpr (intermediate)
 *   3. Compile CExpr -> Op list (RISC primitives)
 *   4. Peephole patterns (lightweight)
 *
 * The output is a list of Op that the VM executes directly.
 */
class Compiler {
	var constants: Array<Value>;
	var constantMap: Map<String, Int>;
	var macros: Map<String, Expr>;
	var globals: Map<String, Int>;
	var nextGlobal: Int;

	public function new() {
		this.constants = [];
		this.constantMap = new Map();
		this.macros = new Map();
		this.globals = new Map();
		// Reserve first N globals for builtins (indices 0..N-1)
		this.nextGlobal = Builtins.names.length;
	}

	// ─── Constant pool ──────────────────────────────────────────

	function addConstant(v: Value): Int {
		var key = ValueUtils.toString(v);
		if (constantMap.exists(key)) {
			return constantMap.get(key);
		}
		var idx = constants.length;
		constants.push(v);
		constantMap.set(key, idx);
		return idx;
	}

	function addString(s: String): Int {
		return addConstant(VString(s));
	}

	function addInt(v: Float): Int {
		return addConstant(VNum(v));
	}

	// ─── Top-level compile ──────────────────────────────────────

	public function compileProgram(exprs: Array<Expr>): Code {
		var ops = [];

		// Pass 0: collect macro definitions
		for (e in exprs) {
			switch (e) {
				case EList([EAtom(AIdent("defmacro")), EAtom(AIdent(name)), params, body]):
					macros.set(name, EList([EAtom(AIdent("lambda")), params, body]));
				default:
			}
		}

		// Pass 1: register all top-level defs in globals map
		// (so lambdas can reference globals defined later in the file)
		for (e in exprs) {
			switch (e) {
				case EList([EAtom(AIdent("def")), EAtom(AIdent(name)), _]):
					globalIndex(name);
				default:
			}
		}

		// Pass 2: compile each expression, dropping intermediate results
		var compiledCount = 0;
		var nonMacroCount = 0;
		for (e in exprs) {
			switch (e) {
				case EList([EAtom(AIdent("defmacro")), _, _, _]):
				default: nonMacroCount++;
			}
		}
		for (e in exprs) {
			switch (e) {
				case EList([EAtom(AIdent("defmacro")), _, _, _]):
					continue;
				default:
			}
			compileExpr(e, ops, [], 0);
			compiledCount++;
			if (compiledCount < nonMacroCount) ops.push(DROP);
		}

		ops.push(HALT);

		return new Code("main", [], 0, ops, constants, 64);
	}

	// ─── Expression compilation ─────────────────────────────────

	function compileExpr(e: Expr, ops: Array<Op>, locals: Array<String>, depth: Int): Void {
		switch (e) {
			// ── Literals ──
			case EAtom(AInt(v)):
				ops.push(PUSH_CONST(addInt(v)));

			case EAtom(AFloat(v)):
				ops.push(PUSH_CONST(addConstant(VNum(v))));

			case EAtom(AString(s)):
				ops.push(PUSH_CONST(addString(s)));

			case EAtom(ABool(b)):
				ops.push(PUSH_CONST(addConstant(VBool(b == "true"))));

			case EAtom(ANil):
				ops.push(PUSH_CONST(addConstant(VNil)));

			case EAtom(AIdent(name)):
				compileVarRef(name, ops, locals);

			case EQuote(inner):
				compileQuote(inner, ops);

			case EList([]):
				ops.push(PUSH_CONST(addConstant(VNil)));

			case EList(items):
				compileListExpr(items, ops, locals, depth);
		}
	}

	function compileQuote(e: Expr, ops: Array<Op>): Void {
		var v = exprToValue(e);
		ops.push(PUSH_CONST(addConstant(v)));
	}

	function exprToValue(e: Expr): Value {
		return switch (e) {
			case EAtom(AInt(v)): VNum(v);
			case EAtom(AFloat(v)): VNum(v);
			case EAtom(AString(s)): VString(s);
			case EAtom(ABool(b)): VBool(b == "true");
			case EAtom(ANil): VNil;
			case EAtom(AIdent(s)): VSymbol(s);
			case EList(items):
				if (items.length == 0) {
					VNil;
				} else {
					var vals = items.map(exprToValue);
					VList(vals);
				}
			case EQuote(inner): VSymbol("quote"); // shouldn't happen
		}
	}

	function compileListExpr(items: Array<Expr>, ops: Array<Op>, locals: Array<String>, depth: Int): Void {
		if (items.length == 0) {
			ops.push(PUSH_CONST(addConstant(VNil)));
			return;
		}

		var head = items[0];
		var args = items.slice(1);

		// Check for special forms
		switch (head) {
			case EAtom(AIdent("if")):
				compileIf(args, ops, locals, depth);
				return;

			case EAtom(AIdent("let")):
				compileLet(args, ops, locals, depth);
				return;

			case EAtom(AIdent("lambda")):
				compileLambda(args, ops, locals, depth);
				return;

			case EAtom(AIdent("def")):
				compileDef(args, ops, locals, depth);
				return;

			case EAtom(AIdent("set!")):
				compileSet(args, ops, locals, depth);
				return;

			case EAtom(AIdent("begin")):
				compileBegin(args, ops, locals, depth);
				return;

			case EAtom(AIdent("while")):
				compileWhile(args, ops, locals, depth);
				return;

			case EAtom(AIdent("quote")):
				if (args.length == 1) compileQuote(args[0], ops);
				return;

			case EAtom(AIdent("cons")):
				compileCons(args, ops, locals, depth);
				return;

			case EAtom(AIdent("car")):
				if (args.length == 1) {
					compileExpr(args[0], ops, locals, depth);
					ops.push(CAR);
				}
				return;

			case EAtom(AIdent("cdr")):
				if (args.length == 1) {
					compileExpr(args[0], ops, locals, depth);
					ops.push(CDR);
				}
				return;

			case EAtom(AIdent("list")):
				for (a in args) compileExpr(a, ops, locals, depth);
				ops.push(LIST(args.length));
				return;

			case EAtom(AIdent("and")):
				compileAnd(args, ops, locals, depth);
				return;

			case EAtom(AIdent("or")):
				compileOr(args, ops, locals, depth);
				return;

			case EAtom(AIdent("not")):
				if (args.length == 1) {
					compileExpr(args[0], ops, locals, depth);
					// not: convert to bool, negate
					var falseIdx = addConstant(VBool(false));
					ops.push(PUSH_CONST(falseIdx));
					ops.push(CMP);
					var jne = ops.length;
					ops.push(JNE(0)); // placeholder
					ops.push(PUSH_CONST(addConstant(VBool(true))));
					var jmp = ops.length;
					ops.push(JMP(0)); // placeholder
					var alt = ops.length;
					ops[jne] = JNE(alt);
					ops.push(PUSH_CONST(addConstant(VBool(false))));
					var done = ops.length;
					ops[jmp] = JMP(done);
				}
				return;

			case EAtom(AIdent(name)) if (macros.exists(name)):
				// Macro expansion — just inline for now
				var expanded = expandMacro(macros.get(name), args);
				compileExpr(expanded, ops, locals, depth);
				return;

			default:
				// Function application
				compileApply(head, args, ops, locals, depth);
		}
	}

	// ─── Special form compilers ─────────────────────────────────

	function compileIf(args: Array<Expr>, ops: Array<Op>, locals: Array<String>, depth: Int): Void {
		// (if cond then else?)
		if (args.length < 2) throw "if requires at least 2 args";

		compileExpr(args[0], ops, locals, depth);
		var jzPos = ops.length;
		ops.push(JZ(0)); // placeholder: jump to alt if falsy

		compileExpr(args[1], ops, locals, depth);

		if (args.length >= 3) {
			var jmpPos = ops.length;
			ops.push(JMP(0)); // skip alt
			var altPos = ops.length;
			ops[jzPos] = JZ(altPos);
			compileExpr(args[2], ops, locals, depth);
			var endPos = ops.length;
			ops[jmpPos] = JMP(endPos);
		} else {
			var endPos = ops.length;
			ops[jzPos] = JZ(endPos);
		}
	}

	function compileLet(args: Array<Expr>, ops: Array<Op>, locals: Array<String>, depth: Int): Void {
		// (let ((x val) ...) body)
		if (args.length < 2) throw "let requires bindings and body";

		var bindings = switch (args[0]) {
			case EList(binds): binds;
			default: throw "let bindings must be a list";
		};

		var newLocals = locals.slice(0);
		for (b in bindings) {
			switch (b) {
				case EList([EAtom(AIdent(name)), val]):
					compileExpr(val, ops, locals, depth);
					newLocals.push(name);
					ops.push(STACK_STORE(newLocals.length - 1));
				default:
					throw "Invalid let binding";
			}
		}

		// body (single expression or begin)
		switch (args[1]) {
			case EList(exprs):
				for (i in 0...exprs.length) {
					compileExpr(exprs[i], ops, newLocals, depth);
					if (i < exprs.length - 1) ops.push(DROP);
				}
			default:
				compileExpr(args[1], ops, newLocals, depth);
		}
	}

	function compileLambda(args: Array<Expr>, ops: Array<Op>, locals: Array<String>, depth: Int): Void {
		// (params... body1 body2 ...)
		if (args.length < 2) throw "lambda requires params and body";

		var params = switch (args[0]) {
			case EList(ps): ps.map(p -> switch (p) {
				case EAtom(AIdent(n)): n;
				default: throw "lambda param must be ident";
			});
			default: throw "lambda params must be a list";
		};

		// Build body expressions list
		var bodyExprs = args.slice(1);

		// Compile body as a sub-code
		var sub = compileSubCodeMulti("lambda", params, bodyExprs);
		var codeIdx = addConstant(VCode(sub));
		ops.push(PUSH_CONST(codeIdx));

		// Capture locals: push them as arguments to MAKE_CLOSURE
		for (i in 0...locals.length) {
			ops.push(STACK_LOCAL(i));
		}
		ops.push(LIST(locals.length)); // captured env as list
		ops.push(MAKE_CLOSURE); // VCode + captured list -> VClosure
	}

	function compileSubCodeMulti(name: String, params: Array<String>, bodyExprs: Array<Expr>): Code {
		var subCompiler = new Compiler();
		subCompiler.constants = this.constants;
		subCompiler.constantMap = this.constantMap;
		subCompiler.globals = this.globals;
		subCompiler.nextGlobal = this.nextGlobal;

		var ops = [];
		// Start with params as locals
		var locals = params.slice(0);

		// Process each body expression
		// (def name val) inside a body creates a local binding
		for (i in 0...bodyExprs.length) {
			var e = bodyExprs[i];
			// Check for local def
			switch (e) {
				case EList([EAtom(AIdent("def")), EAtom(AIdent(varName)), val]):
					subCompiler.compileExpr(val, ops, locals, 0);
					locals.push(varName);
					ops.push(STACK_STORE(locals.length - 1));
					ops.push(PUSH_CONST(addConstant(VNil))); // def returns nil
				default:
					subCompiler.compileExpr(e, ops, locals, 0);
			}
			if (i < bodyExprs.length - 1) ops.push(DROP);
		}
		ops.push(RET);

		return new Code(name, params, locals.length, ops, this.constants, 64);
	}

	function compileDef(args: Array<Expr>, ops: Array<Op>, locals: Array<String>, depth: Int): Void {
		// (def name val) — define global
		if (args.length != 2) throw "def requires name and value";
		var name = switch (args[0]) {
			case EAtom(AIdent(n)): n;
			default: throw "def name must be identifier";
		};
		compileExpr(args[1], ops, locals, depth);
		var gidx = globalIndex(name);
		ops.push(GLOBAL_STORE(gidx));
		ops.push(PUSH_CONST(addConstant(VNil)));
	}

	function compileSet(args: Array<Expr>, ops: Array<Op>, locals: Array<String>, depth: Int): Void {
		// (set! name val)
		if (args.length != 2) throw "set! requires name and value";
		var name = switch (args[0]) {
			case EAtom(AIdent(n)): n;
			default: throw "set! name must be identifier";
		};
		compileExpr(args[1], ops, locals, depth);
		compileVarAssign(name, ops, locals);
	}

	function compileBegin(args: Array<Expr>, ops: Array<Op>, locals: Array<String>, depth: Int): Void {
		for (i in 0...args.length) {
			compileExpr(args[i], ops, locals, depth);
			if (i < args.length - 1) ops.push(DROP);
		}
	}

	function compileWhile(args: Array<Expr>, ops: Array<Op>, locals: Array<String>, depth: Int): Void {
		// (while cond body...)
		if (args.length < 2) throw "while requires condition and body";
		var loopStart = ops.length;
		compileExpr(args[0], ops, locals, depth);
		var jzPos = ops.length;
		ops.push(JZ(0));

		for (i in 1...args.length) {
			compileExpr(args[i], ops, locals, depth);
			ops.push(DROP);
		}

		ops.push(JMP(loopStart));
		var endPos = ops.length;
		ops[jzPos] = JZ(endPos);
		ops.push(PUSH_CONST(addConstant(VNil)));
	}

	function compileCons(args: Array<Expr>, ops: Array<Op>, locals: Array<String>, depth: Int): Void {
		if (args.length != 2) throw "cons requires 2 args";
		compileExpr(args[0], ops, locals, depth);
		compileExpr(args[1], ops, locals, depth);
		ops.push(CONS);
	}

	function compileAnd(args: Array<Expr>, ops: Array<Op>, locals: Array<String>, depth: Int): Void {
		// Short-circuit and
		if (args.length == 0) {
			ops.push(PUSH_CONST(addConstant(VBool(true))));
			return;
		}
		var endJumps = [];
		for (i in 0...args.length) {
			compileExpr(args[i], ops, locals, depth);
			if (i < args.length - 1) {
				var jz = ops.length;
				ops.push(JZ(0));
				endJumps.push(jz);
				ops.push(DROP);
			}
		}
		var end = ops.length;
		for (j in endJumps) {
			ops[j] = JZ(end);
		}
	}

	function compileOr(args: Array<Expr>, ops: Array<Op>, locals: Array<String>, depth: Int): Void {
		if (args.length == 0) {
			ops.push(PUSH_CONST(addConstant(VBool(false))));
			return;
		}
		var endJumps = [];
		for (i in 0...args.length) {
			compileExpr(args[i], ops, locals, depth);
			if (i < args.length - 1) {
				var jnz = ops.length;
				ops.push(JNZ(0));
				endJumps.push(jnz);
				ops.push(DROP);
			}
		}
		var end = ops.length;
		for (j in endJumps) {
			ops[j] = JNZ(end);
		}
	}

	// ─── Function application ───────────────────────────────────

	function compileApply(func: Expr, args: Array<Expr>, ops: Array<Op>, locals: Array<String>, depth: Int): Void {
		// Push args (right-to-left for stack order)
		for (arg in args) {
			compileExpr(arg, ops, locals, depth);
		}
		compileExpr(func, ops, locals, depth);
		ops.push(CALL_CLOSURE(args.length));
	}

	// ─── Variable handling ──────────────────────────────────────

	function compileVarRef(name: String, ops: Array<Op>, locals: Array<String>): Void {
		var idx = locals.indexOf(name);
		if (idx >= 0) {
			ops.push(STACK_LOCAL(idx));
		} else if (Builtins.isBuiltin(name)) {
			ops.push(GLOBAL_LOAD(Builtins.index(name)));
		} else if (globals.exists(name)) {
			ops.push(GLOBAL_LOAD(globals.get(name)));
		} else {
			throw "Undefined variable: " + name;
		}
	}

	function compileVarAssign(name: String, ops: Array<Op>, locals: Array<String>): Void {
		var idx = locals.indexOf(name);
		if (idx >= 0) {
			ops.push(STACK_STORE(idx));
		} else if (globals.exists(name)) {
			ops.push(GLOBAL_STORE(globals.get(name)));
		} else {
			throw "Undefined variable: " + name;
		}
	}

	function globalIndex(name: String): Int {
		if (!globals.exists(name)) {
			globals.set(name, nextGlobal++);
		}
		return globals.get(name);
	}

	// ─── Macro expansion (simplified) ───────────────────────────

	function expandMacro(template: Expr, args: Array<Expr>): Expr {
		// Simple substitution — replace param names with actual args
		// In a real implementation this would use a proper hygienic expander
		return substituteParams(template, args);
	}

	function substituteParams(e: Expr, args: Array<Expr>): Expr {
		return switch (e) {
			case EAtom(AIdent(n)):
				var idx = args.length > 0 ? findParamIdx(n) : -1;
				if (idx >= 0 && idx < args.length) args[idx] else e;
			case EAtom(_):
				e; // don't substitute inside other atoms
			case EList(items):
				EList(items.map(i -> substituteParams(i, args)));
			case EQuote(inner):
				e; // don't substitute inside quotes
		}
	}

	function findParamIdx(name: String): Int {
		// Placeholder — real macro system tracks param names
		return -1;
	}
}
