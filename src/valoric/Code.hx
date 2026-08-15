package valoric;

/**
 * Code object — a compiled function body.
 * A Code holds the flat RISC bytecode, constant pool, and metadata.
 */
class Code {
	public var name: String;
	public var params: Array<String>;
	public var locals: Int;
	public var bytecode: Array<Op>;
	public var constants: Array<Value>;
	public var stackSize: Int;

	public function new(name: String, params: Array<String>, locals: Int, bytecode: Array<Op>, constants: Array<Value>, stackSize: Int) {
		this.name = name;
		this.params = params;
		this.locals = locals;
		this.bytecode = bytecode;
		this.constants = constants;
		this.stackSize = stackSize;
	}
}
