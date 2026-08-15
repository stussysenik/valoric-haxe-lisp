package valoric;

/**
 * Wrapper for native (built-in) functions.
 * Stores the function pointer, name, and arity.
 */
class NativeFn {
	public var fn: (args: Array<Value>) -> Value;
	public var name: String;
	public var arity: Int;  // -1 = variadic

	public function new(fn: (args: Array<Value>) -> Value, name: String, arity: Int) {
		this.fn = fn;
		this.name = name;
		this.arity = arity;
	}

	public function call(args: Array<Value>): Value {
		return fn(args);
	}
}
