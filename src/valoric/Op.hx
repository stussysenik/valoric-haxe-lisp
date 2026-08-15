package valoric;

/**
 * RISC-style opcode set for the Valoric VM.
 *
 * Design philosophy: as expressive as ARM assembly, as fast as Lisp for the machine.
 * Everything reduces to these primitives. The compiler lowers Lisp forms into these.
 *
 * Encoding: each opcode is one word (32-bit), with optional 32-bit immediate.
 *   bits 0-7:  opcode class
 *   bits 8-31: payload (register index, address, or packed immediate)
 *
 * Condition flags (ARM-style condition codes) are set by CMP / ALU ops:
 *   EQ, NE, LT, GT, LE, GE, VS (overflow), VC, always
 */
enum Op {
	// ─── NOP / HALT ─────────────────────────────────────────────
	NOP;
	HALT;

	// ─── Stack machine ops (primary datapath) ───────────────────
	PUSH_CONST(idx: Int);
	PUSH_REG(r: Int);
	POP_REG(r: Int);
	MOV_REG(dst: Int, src: Int);
	DUP;
	SWAP;
	DROP;
	PICK(n: Int);
	ROT;

	// ─── Arithmetic (RISC datapath, sets flags) ─────────────────
	ADD;
	SUB;
	MUL;
	DIV;
	MOD;
	NEG;
	INC;
	DEC;

	// ─── Bitwise logic ──────────────────────────────────────────
	AND;
	OR;
	XOR;
	NOT;
	SHL;
	SHR;
	ASR;

	// ─── Comparison (set condition flags) ───────────────────────
	CMP;
	CMN;
	TST;

	// ─── Branches ───────────────────────────────────────────────
	JMP(addr: Int);
	JEQ(addr: Int);
	JNE(addr: Int);
	JLT(addr: Int);
	JGT(addr: Int);
	JLE(addr: Int);
	JGE(addr: Int);
	JZ(addr: Int);
	JNZ(addr: Int);

	// ─── Calls / returns ────────────────────────────────────────
	CALL(addr: Int, arity: Int);
	TAIL_CALL(addr: Int, arity: Int);
	RET;
	CALL_CLOSURE(arity: Int);
	MAKE_CLOSURE;                  // VCode + captured list -> VClosure

	// ─── Memory model (load/store, RISC style) ──────────────────
	MEM_LOAD(offset: Int);
	MEM_STORE(offset: Int);
	STACK_LOCAL(idx: Int);
	STACK_STORE(idx: Int);
	GLOBAL_LOAD(idx: Int);
	GLOBAL_STORE(idx: Int);

	// ─── Lisp primitives (cons cell operations) ─────────────────
	CONS;
	CAR;
	CDR;
	LIST(n: Int);
	APPEND;
	LENGTH;

	// ─── Type predicates / conversion ───────────────────────────
	IS_NIL;
	IS_LIST;
	IS_INT;
	IS_FLOAT;
	IS_STRING;
	IS_CLOSURE;
	TYPE_OF;

	// ─── I/O ────────────────────────────────────────────────────
	PRINT;
	PRINT_RAW;
	INSPECT;
	READ_LINE;
}


