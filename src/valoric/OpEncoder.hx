package valoric;

/**
 * Encode an opcode into a compact binary representation.
 */
class OpEncoder {
	public static function encode(op: Op): Array<Int> {
		switch (op) {
			case NOP: return [0x00];
			case HALT: return [0x01];
			case PUSH_CONST(idx): return [0x10, idx];
			case PUSH_REG(r): return [0x11, r];
			case POP_REG(r): return [0x12, r];
			case MOV_REG(d, s): return [0x13, d | (s << 8)];
			case DUP: return [0x14];
			case SWAP: return [0x15];
			case DROP: return [0x16];
			case PICK(n): return [0x17, n];
			case ROT: return [0x18];
			case ADD: return [0x20];
			case SUB: return [0x21];
			case MUL: return [0x22];
			case DIV: return [0x23];
			case MOD: return [0x24];
			case NEG: return [0x25];
			case INC: return [0x26];
			case DEC: return [0x27];
			case AND: return [0x28];
			case OR: return [0x29];
			case XOR: return [0x2A];
			case NOT: return [0x2B];
			case SHL: return [0x2C];
			case SHR: return [0x2D];
			case ASR: return [0x2E];
			case CMP: return [0x30];
			case CMN: return [0x31];
			case TST: return [0x32];
			case JMP(a): return [0x40, a];
			case JEQ(a): return [0x41, a];
			case JNE(a): return [0x42, a];
			case JLT(a): return [0x43, a];
			case JGT(a): return [0x44, a];
			case JLE(a): return [0x45, a];
			case JGE(a): return [0x46, a];
			case JZ(a): return [0x47, a];
			case JNZ(a): return [0x48, a];
			case CALL(a, n): return [0x50, a, n];
			case TAIL_CALL(a, n): return [0x51, a, n];
			case RET: return [0x52];
			case CALL_CLOSURE(n): return [0x53, n];
		case MAKE_CLOSURE: return [0x54];
			case MEM_LOAD(o): return [0x60, o];
			case MEM_STORE(o): return [0x61, o];
			case STACK_LOCAL(i): return [0x62, i];
			case STACK_STORE(i): return [0x63, i];
			case GLOBAL_LOAD(i): return [0x64, i];
			case GLOBAL_STORE(i): return [0x65, i];
			case CONS: return [0x70];
			case CAR: return [0x71];
			case CDR: return [0x72];
			case LIST(n): return [0x73, n];
			case APPEND: return [0x74];
			case LENGTH: return [0x75];
			case IS_NIL: return [0x80];
			case IS_LIST: return [0x81];
			case IS_INT: return [0x82];
			case IS_FLOAT: return [0x83];
			case IS_STRING: return [0x84];
			case IS_CLOSURE: return [0x85];
			case TYPE_OF: return [0x86];
			case PRINT: return [0x90];
			case PRINT_RAW: return [0x91];
			case INSPECT: return [0x92];
			case READ_LINE: return [0x93];
		}
	}
}
