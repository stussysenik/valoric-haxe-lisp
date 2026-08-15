package valoric;

/**
 * Condition flags — set by CMP/CMN/TST, consumed by conditional branches.
 */
enum Cond {
	Always;
	EQ;
	NE;
	LT;
	GT;
	LE;
	GE;
	VS;
	VC;
}
