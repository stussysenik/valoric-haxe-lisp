package valoric;

/**
 * Lexer: converts source string into TokenData stream.
 * Recognizes integers, floats, strings, identifiers, symbols, parens, quotes.
 */
class Lexer {
	var source: String;
	var pos: Int;
	var line: Int;
	var col: Int;
	var tokens: Array<TokenData>;

	public function new(source: String) {
		this.source = source;
		this.pos = 0;
		this.line = 1;
		this.col = 1;
		this.tokens = [];
	}

	function peek(): Int {
		if (pos >= source.length)
			return 0;
		return source.charCodeAt(pos);
	}

	function advance(): Int {
		var c = source.charCodeAt(pos++);
		if (c == 10) { // '\n'
			line++;
			col = 1;
		} else {
			col++;
		}
		return c;
	}

	function skipWhitespace() {
		while (pos < source.length) {
			var c = peek();
			if (c == 32 || c == 9 || c == 10 || c == 13) {
				advance();
			} else if (c == 59) { // ';' single-line comment
				while (pos < source.length && peek() != 10) advance();
			} else {
				break;
			}
		}
	}

	function readString(): TokenData {
		var startLine = line;
		var startCol = col;
		advance(); // skip opening '"'
		var buf = new StringBuf();
		while (pos < source.length && peek() != 34) { // '"'
			var c = advance();
			if (c == 92) { // backslash escape
				var esc = advance();
				switch (esc) {
					case 110: buf.addChar(10); // \n
					case 116: buf.addChar(9);  // \t
					case 114: buf.addChar(13); // \r
					case 92: buf.addChar(92);  // \\
					case 34: buf.addChar(34);  // \"
					case 120: // \xNN hex
						var h1 = source.charAt(pos++);
						var h2 = source.charAt(pos++);
						buf.addChar(Std.parseInt('0x$h1$h2'));
						col += 2;
					default:
						buf.addChar(esc);
				}
			} else {
				buf.addChar(c);
			}
		}
		if (pos < source.length) advance(); // skip closing '"'
		return new TokenData(TString(buf.toString()), startLine, startCol);
	}

	function readNumber(): TokenData {
		var startLine = line;
		var startCol = col;
		var buf = new StringBuf();
		var isFloat = false;

		if (peek() == 45) { // '-'
			buf.addChar(advance());
		}

		while (pos < source.length) {
			var c = peek();
			if (c >= 48 && c <= 57) { // '0'-'9'
				buf.addChar(advance());
			} else if (c == 46 && !isFloat) { // '.'
				isFloat = true;
				buf.addChar(advance());
			} else {
				break;
			}
		}

		var s = buf.toString();
		// Don't treat lone '-' as a number
		if (s == '-') {
			pos--;
			col--;
			return new TokenData(TIdent("-"), startLine, startCol);
		}

		return isFloat
			? new TokenData(TFloat(s), startLine, startCol)
			: new TokenData(TInt(s), startLine, startCol);
	}

	function readIdent(): TokenData {
		var startLine = line;
		var startCol = col;
		var buf = new StringBuf();

		while (pos < source.length) {
			var c = peek();
			if (isIdentChar(c)) {
				buf.addChar(advance());
			} else {
				break;
			}
		}

		return new TokenData(TIdent(buf.toString()), startLine, startCol);
	}

	function isIdentChar(c: Int): Bool {
		if (c >= 48 && c <= 57) return true; // 0-9
		if (c >= 65 && c <= 90) return true; // A-Z
		if (c >= 97 && c <= 122) return true; // a-z
		return switch (c) {
			case 43, 45, 42, 47, 60, 62, 61, 33, 63, 95, 46, 58, 64, 36, 37, 94, 38, 126, 124: true;
			default: false;
		};
	}

	public function tokenize(): Array<TokenData> {
		while (true) {
			skipWhitespace();
			if (pos >= source.length) {
				tokens.push(new TokenData(TEof, line, col));
				break;
			}

			var c = peek();
			var startLine = line;
			var startCol = col;

			switch (c) {
				case 40: // '('
					advance();
					tokens.push(new TokenData(TParenOpen, startLine, startCol));
				case 41: // ')'
					advance();
					tokens.push(new TokenData(TParenClose, startLine, startCol));
				case 39: // '\''
					advance();
					tokens.push(new TokenData(TQuote, startLine, startCol));
				case 34: // '"'
					tokens.push(readString());
				case 48, 49, 50, 51, 52, 53, 54, 55, 56, 57: // '0'-'9'
					tokens.push(readNumber());
				case 45: // '-' might be negative number or ident
					var savePos = pos;
					var saveLine = line;
					var saveCol = col;
					advance();
					if (pos < source.length && peek() >= 48 && peek() <= 57) {
						pos = savePos;
						line = saveLine;
						col = saveCol;
						tokens.push(readNumber());
					} else {
						pos = savePos;
						line = saveLine;
						col = saveCol;
						tokens.push(readIdent());
					}
				default:
					if (isIdentChar(c)) {
						tokens.push(readIdent());
					} else {
						// unknown char, skip
						advance();
					}
			}
		}
		return tokens;
	}
}
