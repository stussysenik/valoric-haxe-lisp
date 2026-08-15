package valoric;

/**
 * Recursive-descent parser: TokenData[] -> Expr (AST).
 * Produces high-level Expr forms (atoms, lists, quotes).
 */
class Parser {
	var tokens: Array<TokenData>;
	var pos: Int;

	public function new(tokens: Array<TokenData>) {
		this.tokens = tokens;
		this.pos = 0;
	}

	function peek(): TokenData {
		if (pos >= tokens.length)
			return tokens[tokens.length - 1];
		return tokens[pos];
	}

	function advance(): TokenData {
		var t = peek();
		pos++;
		return t;
	}

	function expectTok(t: Token): TokenData {
		var got = peek();
		if (Type.enumEq(got.tok, t)) {
			return advance();
		}
		throw 'Expected $t but got ${got.tok} at ${got.line}:${got.col}';
	}

	public function parseAll(): Array<Expr> {
		var exprs = [];
		while (peek().tok != TEof) {
			exprs.push(parseExpr());
		}
		return exprs;
	}

	public function parseExpr(): Expr {
		var tok = peek();
		switch (tok.tok) {
			case TParenOpen:
				return parseList();
			case TQuote:
				advance();
				return EQuote(parseExpr());
			case TInt(v):
				advance();
				return EAtom(AInt(Std.parseFloat(v)));
			case TFloat(v):
				advance();
				return EAtom(AFloat(Std.parseFloat(v)));
			case TString(v):
				advance();
				return EAtom(AString(v));
			case TIdent(v):
				advance();
				return switch (v) {
					case "true": EAtom(ABool("true"));
					case "false": EAtom(ABool("false"));
					case "nil": EAtom(ANil);
					default: EAtom(AIdent(v));
				}

			case TEof:
				throw 'Unexpected EOF at ${tok.line}:${tok.col}';
			default:
				throw 'Unexpected token ${tok.tok} at ${tok.line}:${tok.col}';
		}
	}

	function parseList(): Expr {
		expectTok(TParenOpen);
		var items = [];
		while (peek().tok != TParenClose) {
			if (peek().tok == TEof)
				throw 'Unmatched ( at ${peek().line}:${peek().col}';
			items.push(parseExpr());
		}
		expectTok(TParenClose);
		return EList(items);
	}
}
