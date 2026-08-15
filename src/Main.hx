package;

import valoric.*;

/**
 * Valoric — A Lisp with RISC-assembly primitives.
 *
 * Build: haxe -cp src -main Main --interp
 *        haxe -cpp bin/cpp -cp src -main Main
 *        haxe -js bin/valoric.js -cp src -main Main
 */
class Main {
	static function main() {
		var rawArgs = Sys.args();
		// Filter out Haxe compiler flags — only keep user args
		// When running via --interp, Sys.args() returns the compiler flags
		var userArgs = [];
		var i = 0;
		while (i < rawArgs.length) {
			switch (rawArgs[i]) {
				case "-cp" | "--classpath":
					i += 2; // skip flag + value
				case "-main" | "--main":
					i += 2; // skip flag + value
					case "--interp" | "--js" | "--cpp" | "--neko" | "--python" | "--lua":
					i++; // skip flag only
				case "--":
					// end-of-flags marker: everything after is user args
					userArgs = userArgs.concat(rawArgs.slice(i + 1));
					i = rawArgs.length;
				case s:
					userArgs.push(s);
					i++;
			}
		}
		var args = userArgs;
		var filename = null;
		var repl = false;
		var trace = false;
		var optimize = true;
		var showHelp = false;

		var i = 0;
		while (i < args.length) {
			switch (args[i]) {
				case "--file" | "-f":
					i++; filename = args[i];
				case "--repl" | "-r":
					repl = true;
				case "--trace" | "-t":
					trace = true;
				case "--no-opt":
					optimize = false;
				case "--help" | "-h":
					showHelp = true;
				case s if (s.charAt(0) != "-"):
					filename = s;
				default:
			}
			i++;
		}

		if (showHelp) {
			printHelp();
			return;
		}

		if (repl) {
			runREPL(trace, optimize);
		} else if (filename != null) {
			runFile(filename, trace, optimize);
		} else {
			// Default: run demo then drop into demo
			runDemo(trace, optimize);
		}
	}

	static function printHelp(): Void {
		Sys.println("Valoric — Lisp with RISC primitives");
		Sys.println("");
		Sys.println("Usage: valoric [options] [file]");
		Sys.println("");
		Sys.println("Options:");
		Sys.println("  -f, --file FILE    Run a .val file");
		Sys.println("  -r, --repl         Start interactive REPL");
		Sys.println("  -t, --trace        Trace bytecode execution");
		Sys.println("      --no-opt       Disable optimizer");
		Sys.println("  -h, --help         Show this help");
		Sys.println("");
		Sys.println("Examples:");
		Sys.println("  valoric --repl");
		Sys.println("  valoric test/fibonacci.val");
		Sys.println("  valoric -t --file test/sort.val");
	}

	// ─── Run a file ─────────────────────────────────────────────

	static function runFile(filename: String, trace: Bool, optimize: Bool): Void {
		Sys.println('Loading: $filename');
		var source = sys.io.File.getContent(filename);
		executeSource(source, trace, optimize);
	}

	// ─── Execute source code ────────────────────────────────────

	static function executeSource(source: String, trace: Bool, optimize: Bool): Null<Value> {
		try {
			// 1. Lex
			var lexer = new Lexer(source);
			var tokens = lexer.tokenize();

			// 2. Parse
			var parser = new Parser(tokens);
			var ast = parser.parseAll();

			// 3. Compile to RISC bytecode
			var compiler = new Compiler();
			var code = compiler.compileProgram(ast);

			// 4. Optimize (the "missed improvements" pass)
			var optimizer = new Optimizer(trace);
			if (optimize) {
				code.bytecode = optimizer.optimize(code.bytecode);
			}

			if (trace) {
				Sys.println("\n── Bytecode ──");
				dumpBytecode(code);
				if (optimize) {
					Sys.println("");
					Sys.print(optimizer.report());
				}
			}

			// 5. Execute on VM
			var vm = new VM();
			vm.trace = trace;
			var start = Sys.time();
			var result = vm.execute(code);
			var elapsed = Sys.time() - start;

			if (trace) {
				Sys.println('\n── Result ──');
				Sys.println('Value: ${ValueUtils.toString(result)}');
				Sys.println('Instructions: ${vm.instrCount}');
				Sys.println('Max stack: ${vm.maxStack}');
				Sys.println('Time: ${Math.round(elapsed * 1000)}ms');
			} else {
				if (result != VVoid && result != VNil) {
					Sys.println(ValueUtils.toString(result));
				}
			}

			return result;
		} catch (e: Dynamic) {
			Sys.stderr().writeString('Error: $e\n');
			return null;
		}
	}

	// ─── REPL ───────────────────────────────────────────────────

	static function runREPL(trace: Bool, optimize: Bool): Void {
		Sys.println("╔══════════════════════════════════════╗");
		Sys.println("║  Valoric Lisp — RISC Bytecode VM     ║");
		Sys.println("║  :help for commands, :quit to exit   ║");
		Sys.println("╚══════════════════════════════════════╝");
		Sys.println("");

		var history = [];

		while (true) {
			Sys.stdout().writeString("λ> ");
			var line = Sys.stdin().readLine();

			if (line == null || line == ":quit" || line == ":q") {
				Sys.println("Goodbye!");
				break;
			}

			if (line == ":help") {
				Sys.println("Commands:");
				Sys.println("  :help    Show this help");
				Sys.println("  :trace   Toggle execution trace");
				Sys.println("  :opt     Toggle optimizer");
				Sys.println("  :quit    Exit REPL");
				Sys.println("");
				Sys.println("Syntax:");
				Sys.println("  (def f (lambda (x) (+ x 1)))");
				Sys.println("  (if (< x 10) (f x) x)");
				Sys.println("  (let ((a 1) (b 2)) (+ a b))");
				continue;
			}

			if (line == ":trace") {
				trace = !trace;
				Sys.println('Trace: ${trace ? "on" : "off"}');
				continue;
			}

			if (line == ":opt") {
				optimize = !optimize;
				Sys.println('Optimize: ${optimize ? "on" : "off"}');
				continue;
			}

			if (StringTools.trim(line) == "") continue;

			executeSource(line, trace, optimize);
			Sys.println("");
		}
	}

	// ─── Demo ───────────────────────────────────────────────────

	static function runDemo(trace: Bool, optimize: Bool): Void {
		Sys.println("═══ Valoric Demo ═══\n");

		var demos = [
			["Basic arithmetic", "(+ 1 2)"],
			["Nested arithmetic", "(* (+ 1 2) (- 10 3))"],
			["Let binding", "(let ((x 10) (y 20)) (+ x y))"],
			["Lambda application", "((lambda (x) (* x x)) 7)"],
			["Factorial",
				"(def fact (lambda (n)
					(if (<= n 1)
						1
						(* n (fact (- n 1))))))
				 (fact 10)"]
		];

		for (demo in demos) {
			Sys.println('── ${demo[0]} ──');
			Sys.println('Code: ${demo[1]}');
			executeSource(demo[1], false, optimize);
			Sys.println("");
		}

		if (optimize) {
			Sys.println("═══ Optimizer Demo ═══\n");
			// Show what the optimizer finds
			var optimizer = new Optimizer(false);
			var testCode = [
				Op.PUSH_CONST(0),  // 10
				Op.PUSH_CONST(1),  // 20
				Op.ADD,             // => 30 (fold)
				Op.PUSH_CONST(2),  // 0
				Op.ADD,             // +0 => identity (strength reduce)
				Op.DUP,
				Op.DROP,            // dup+drop => nothing (peephole)
				Op.PUSH_CONST(3),  // 1
				Op.MUL,             // *1 => identity (strength reduce)
				Op.NOP,             // nop => removed
				Op.DROP,            // dead: result unused
				Op.HALT
			];
			Sys.println("Before optimization: " + testCode.length + " ops");
			var opt = optimizer.optimize(testCode);
			Sys.println("After optimization:  " + opt.length + " ops");
			Sys.print(optimizer.report());
		}
	}

	// ─── Bytecode dump ──────────────────────────────────────────

	static function dumpBytecode(code: Code): Void {
		var ops = code.bytecode;
		Sys.println("Constants: " + code.constants.map(ValueUtils.toString).join(", "));
		Sys.println("Code (${ops.length} ops):");

		var i = 0;
		for (op in ops) {
			var encoded = OpEncoder.encode(op);
			var hex = encoded.map(e -> StringTools.hex(e, 4)).join(" ");
			Sys.println('  ${StringTools.lpad(Std.string(i), " ", 4)} | $op  [$hex]');
			i++;
		}
	}
}
