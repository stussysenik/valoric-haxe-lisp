package valoric.lsp;

/**
 * Entry point for the Valoric LSP server.
 *
 * Compile with: haxe -cp src -main valoric.lsp.Main -js editors/vscode/out/lsp-server.js
 *
 * Communicates via JSON-RPC over stdio per the Language Server Protocol spec.
 */
class Main {
	static function main() {
		var lsp = new LSP();
		lsp.run();
	}
}
