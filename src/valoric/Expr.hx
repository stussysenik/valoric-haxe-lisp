package valoric;

/**
 * Atom types — literal values in the source.
 */
enum Atom {
	AInt(v: Float);
	AFloat(v: Float);
	AString(v: String);
	AIdent(v: String);
	ABool(v: String);
	ANil;
}

/**
 * Valoric surface AST node types.
 * S-expressions parsed from source text.
 */
enum Expr {
	EAtom(a: Atom);
	EList(items: Array<Expr>);
	EQuote(inner: Expr);
}
