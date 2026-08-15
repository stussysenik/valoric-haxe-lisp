package valoric;

/** Runtime value types in the Valoric VM. */
enum V {
	VNum(v: Float);
	VBool(b: Bool);
	VString(s: String);
	VNil;
	VPair(car: Value, cdr: Value);
	VList(items: Array<Value>);
	VSymbol(s: String);
	VClosure(code: Code, captured: Array<Value>, name: String);
	VNative(fn: NativeFn, name: String, arity: Int);
	VVoid;
}
