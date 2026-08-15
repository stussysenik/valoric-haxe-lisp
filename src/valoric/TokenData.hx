package valoric;

/**
 * A tagged token with source position for error messages.
 */
class TokenData {
	public var tok: Token;
	public var line: Int;
	public var col: Int;

	public function new(tok: Token, line: Int, col: Int) {
		this.tok = tok;
		this.line = line;
		this.col = col;
	}

	public function toString(): String {
		return 'TokenData($tok, $line:$col)';
	}
}
