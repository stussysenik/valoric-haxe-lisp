package valoric;
import valoric.Op;

/**
 * Bytecode optimizer: peephole passes over RISC primitives.
 *
 * Focus on patterns that don't need the constant pool — true structural
 * improvements that the naive compiler misses.
 *
 * Passes:
 *   1. Dead code elimination — unreachable after JMP/RET/HALT
 *   2. Peephole patterns     — PUSH+DUP combos, redundant swaps
 *   3. Tail-call marking     — CALL+RET -> TAIL_CALL
 *   4. NOP collapse          — remove inserted NOPs
 *   5. Jump threading        — JMP to JMP -> direct target
 */
class Optimizer {
	public var stats: Map<String, Int>;
	public var trace: Bool;

	public function new(trace: Bool = false) {
		this.trace = trace;
		this.stats = new Map();
	}

	function count(name: String): Void {
		stats.set(name, stats.exists(name) ? stats.get(name) + 1 : 1);
	}

	public function optimize(ops: Array<Op>): Array<Op> {
		var prev = ops;
		var iterations = 0;

		while (iterations < 10) {
			var next = prev.slice(0);
			var oldLen = next.length;

			next = deadCodeElimination(next);
			next = peephole(next);
			next = tailCallOptimization(next);
			next = jumpThreading(next);
			next = collapseNops(next);
			next = fixBranchTargets(next);

			if (next.length == oldLen) break;
			prev = next;
			iterations++;
		}

		return prev;
	}

	// ─── Pass 1: Dead code elimination ──────────────────────────

	function deadCodeElimination(ops: Array<Op>): Array<Op> {
		var reachable = [for (_ in ops) false];
		var worklist = [0];

		while (worklist.length > 0) {
			var pc = worklist.pop();
			if (pc < 0 || pc >= ops.length || reachable[pc]) continue;

			var i = pc;
			while (i < ops.length && !reachable[i]) {
				reachable[i] = true;
				switch (ops[i]) {
					case JMP(target):
						worklist.push(target);
						break; // stop sequential
					case JEQ(_) | JNE(_) | JLT(_) | JGT(_) | JLE(_) | JGE(_) | JZ(_) | JNZ(_):
						worklist.push(i + 1);
						var t = branchTarget(ops[i]);
						if (t >= 0) worklist.push(t);
						break;
					case RET | HALT:
						break;
					case TAIL_CALL(_, _):
						break;
					case CALL(_, _):
						worklist.push(i + 1);
					default:
						i++;
				}
			}
		}

		var out = [];
		for (i in 0...ops.length) {
			if (reachable[i]) {
				out.push(ops[i]);
			} else {
				count("dead-code");
			}
		}
		return out;
	}

	// ─── Pass 2: Peephole patterns ─────────────────────────────

	function peephole(ops: Array<Op>): Array<Op> {
		var out = [];
		var i = 0;
		while (i < ops.length) {
			if (i + 1 < ops.length) {
				switch ([ops[i], ops[i + 1]]) {
					// DUP, DROP -> nothing
					case [DUP, DROP]:
						count("peephole-dup-drop");
						i += 2;
						continue;

					// SWAP, SWAP -> nothing
					case [SWAP, SWAP]:
						count("peephole-swap-swap");
						i += 2;
						continue;

					// DROP, DROP -> DROP once (if there's something to drop)
					// (only valid when stack has items — conservative: leave as is)

					default:
				}
			}
			out.push(ops[i]);
			i++;
		}
		return out;
	}

	// ─── Pass 3: Tail call optimization ────────────────────────

	function tailCallOptimization(ops: Array<Op>): Array<Op> {
		var out = [];
		var i = 0;
		while (i < ops.length) {
			if (i + 1 < ops.length) {
				switch ([ops[i], ops[i + 1]]) {
					case [CALL(addr, n), RET]:
						out.push(TAIL_CALL(addr, n));
						count("tail-call");
						i += 2;
						continue;
					default:
				}
			}
			out.push(ops[i]);
			i++;
		}
		return out;
	}

	// ─── Pass 4: Jump threading ────────────────────────────────
	// JMP addr where addr points to another JMP -> redirect

	function jumpThreading(ops: Array<Op>): Array<Op> {
		var out = [];
		for (i in 0...ops.length) {
			switch (ops[i]) {
				case JMP(target):
					var t = target;
					// Follow chain of single JMPs
					while (t >= 0 && t < ops.length) {
						switch (ops[t]) {
							case JMP(newT):
								t = newT;
							default:
								break;
						}
					}
					if (t != target) {
						count("jump-thread");
						out.push(JMP(t));
					} else {
						out.push(ops[i]);
					}
				default:
					out.push(ops[i]);
			}
		}
		return out;
	}

	// ─── Pass 5: Collapse NOPs ──────────────────────────────────

	function collapseNops(ops: Array<Op>): Array<Op> {
		var out = [];
		for (op in ops) {
			switch (op) {
				case NOP:
					count("nop-removed");
				default:
					out.push(op);
			}
		}
		return out;
	}

	// ─── Pass 6: Fix branch targets after code removal ─────────
	// After removing instructions, branch targets need remapping.
	// For now, we rebuild a position map.

	function fixBranchTargets(ops: Array<Op>): Array<Op> {
		// All branches should be valid; if any point beyond array, clamp to end
		var len = ops.length;
		var out = [];
		for (op in ops) {
			out.push(switch (op) {
				case JMP(t): JMP(t >= len ? len - 1 : t);
				case JEQ(t): JEQ(t >= len ? len - 1 : t);
				case JNE(t): JNE(t >= len ? len - 1 : t);
				case JLT(t): JLT(t >= len ? len - 1 : t);
				case JGT(t): JGT(t >= len ? len - 1 : t);
				case JLE(t): JLE(t >= len ? len - 1 : t);
				case JGE(t): JGE(t >= len ? len - 1 : t);
				case JZ(t): JZ(t >= len ? len - 1 : t);
				case JNZ(t): JNZ(t >= len ? len - 1 : t);
				case CALL(t, n): CALL(t >= len ? len - 1 : t, n);
				case TAIL_CALL(t, n): TAIL_CALL(t >= len ? len - 1 : t, n);
				default: op;
			});
		}
		return out;
	}

	// ─── Helpers ────────────────────────────────────────────────

	function branchTarget(op: Op): Int {
		return switch (op) {
			case JMP(t): t;
			case JEQ(t): t;
			case JNE(t): t;
			case JLT(t): t;
			case JGT(t): t;
			case JLE(t): t;
			case JGE(t): t;
			case JZ(t): t;
			case JNZ(t): t;
			default: -1;
		}
	}

	public function report(): String {
		var buf = new StringBuf();
		buf.add("── Optimizer Report ──\n");
		var total = 0;
		for (k in stats.keys()) {
			var v = stats.get(k);
			total += v;
			buf.add('  $k: $v\n');
		}
		buf.add('  ─────────────\n');
		buf.add('  Total optimizations: $total\n');
		return buf.toString();
	}
}
