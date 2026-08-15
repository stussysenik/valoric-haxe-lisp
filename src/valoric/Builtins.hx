package valoric;

/**
 * Shared builtin registry — compiler and VM agree on indices.
 * This is the contract between the compiler's GLOBAL_LOAD/STORE
 * and the VM's globals array.
 *
 * Order matters: builtins are registered in this exact order
 * at VM startup, and the compiler emits GLOBAL_LOAD(n) where
 * n is the index in this list.
 */
class Builtins {
	/** List of all builtin function names in registration order. */
	public static final names = [
		"+", "-", "*", "/", "mod",
		"=", "<", ">", "<=", ">=",
		"cons", "car", "cdr", "list", "append", "length",
		"null?", "list?",
		"int?", "float?", "string?", "bool?", "fn?",
		"type-of",
		"str-concat", "str-length",
		"sqrt", "abs", "min", "max",
		"bit-and", "bit-or", "bit-xor", "bit-not", "bit-shl", "bit-shr",
		"print", "println", "inspect",
		"not", "eq?", "apply"
	];

	/** Map from name -> global index */
	public static var indices: Map<String, Int> = initIndices();

	static function initIndices(): Map<String, Int> {
		var m = new Map<String, Int>();
		for (i in 0...names.length) {
			m.set(names[i], i);
		}
		return m;
	}

	/** True if the name is a builtin function. */
	public static function isBuiltin(name: String): Bool {
		return indices.exists(name);
	}

	/** Get the global index for a builtin, or -1. */
	public static function index(name: String): Int {
		return indices.exists(name) ? indices.get(name) : -1;
	}
}
