package valoric;

/**
 * Token types for the Valoric lexer.
 * S-expression grammar: atoms, strings, parens, quote.
 */
enum Token {
	TInt(v: String);
	TFloat(v: String);
	TString(v: String);
	TIdent(v: String);
	TParenOpen;
	TParenClose;
	TQuote;
	TEof;
}
