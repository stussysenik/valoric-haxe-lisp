package valoric;

/** Value formatting for display / debug. */
class ValueUtils {
	public static function toString(v: Value): String {
		return switch (v) {
			case VNum(n):
				if (n == Math.floor(n) && Math.isFinite(n) && n >= -1e15 && n <= 1e15) {
					Std.string(Math.floor(n));
				} else {
					var s = Std.string(n);
					if (s.indexOf('.') < 0) s += '.0';
					s;
				}
			case VBool(b): b ? "true" : "false";
			case VString(s): '"$s"';
			case VNil: "nil";
			case VPair(car, cdr): '(${pairToString(car, cdr)})';
			case VList(items):
				var parts = items.map(toString);
				'(${parts.join(" ")})';
			case VSymbol(s): s;
			case VCode(code): "#<code:${code.name}>";
			case VClosure(code, _, _): "#<closure:${code.name}>";
			case VNative(_, n, _): "#<native:${n}>";
			case VVoid: "#<void>";
		}
	}

	static function pairToString(car: Value, cdr: Value): String {
		var carStr = toString(car);
		return switch (cdr) {
			case VNil: carStr;
			case VPair(c2, d2): '$carStr ${pairToString(c2, d2)}';
			case VList(items):
				var tail = items.map(toString).join(" ");
				'$carStr . $tail';
			default: '$carStr . ${toString(cdr)}';
		}
	}

	public static function typeName(v: Value): String {
		return switch (v) {
			case VNum(n):
				if (n == Math.floor(n) && Math.isFinite(n)) "int" else "float";
			case VBool(_): "bool";
			case VString(_): "string";
			case VNil: "nil";
			case VPair(_, _): "pair";
			case VList(_): "list";
			case VSymbol(_): "symbol";
			case VCode(_): "code";
			case VClosure(_, _, _): "closure";
			case VNative(_, _, _): "native";
			case VVoid: "void";
		}
	}

	public static function isTruthy(v: Value): Bool {
		return switch (v) {
			case VBool(false): false;
			case VNil: false;
			default: true;
		}
	}

	public static function equal(a: Value, b: Value): Bool {
		return switch ([a, b]) {
			case [VNum(a), VNum(b)]: a == b;
			case [VBool(a), VBool(b)]: a == b;
			case [VString(a), VString(b)]: a == b;
			case [VNil, VNil]: true;
			case [VPair(a1, d1), VPair(a2, d2)]: equal(a1, a2) && equal(d1, d2);
			case [VList(a), VList(b)]:
				if (a.length != b.length) return false;
				for (i in 0...a.length) {
					if (!equal(a[i], b[i])) return false;
				}
				true;
			case [VSymbol(a), VSymbol(b)]: a == b;
			default: false;
		}
	}

	public static function toFloat(v: Value): Float {
		return switch (v) {
			case VNum(n): n;
			case VString(s): Std.parseFloat(s);
			case VBool(b): b ? 1.0 : 0.0;
			default: 0.0;
		}
	}
}
