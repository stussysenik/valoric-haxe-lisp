package valoric.lsp;

import valoric.*;

/**
 * Language Server Protocol implementation for Valoric.
 * Communicates via JSON-RPC over stdio.
 */
class LSP {
	var documents: Map<String, String>;
	var nextId: Int;
	var verbose: Bool;

	public function new() {
		this.documents = new Map();
		this.nextId = 1;
		this.verbose = false;
	}

	public function run() {
		if (verbose) log('Valoric LSP starting');

		var process = untyped __js__('process');
		var Buffer = untyped __js__('Buffer');
		var buffer = Buffer.alloc(0);

		var processBuffer = function(buf: Dynamic, Buf: Dynamic) {
			while (true) {
				var headerEnd = buf.indexOf('\r\n\r\n');
				if (headerEnd == -1)
					break;

				var headerStr = buf.subarray(0, headerEnd).toString();
				var length = 0;
				var lines: Array<String> = headerStr.split('\r\n');
				for (line in lines) {
					if (line.toLowerCase().indexOf('content-length:') == 0) {
						length = Std.parseInt(StringTools.trim(line.substring(15)));
					}
				}

				if (length == null || length <= 0) {
					buf = buf.subarray(headerEnd + 4);
					continue;
				}

				var totalNeeded = headerEnd + 4 + length;
				if (buf.length < totalNeeded)
					break;

				var body = buf.subarray(headerEnd + 4, totalNeeded).toString();
				buf = buf.subarray(totalNeeded);

				handleMessage(body);
			}
		};

		var onData = function(chunk: Dynamic) {
			buffer = Buffer.concat([buffer, chunk]);
			processBuffer(buffer, Buffer);
		};
		untyped __js__('process.stdin.on(\x27data\x27, onData)');

		process.stdin.on('end', function() {
			process.exit(0);
		});
	}

	function handleMessage(json: String) {
		var msg = haxe.Json.parse(json);
		var method: String = msg.method;

		if (method == 'initialize') {
			handleInitialize(msg);
		} else if (method == 'initialized') {
			// no-op
		} else if (method == 'textDocument/didOpen') {
			handleDidOpen(msg);
		} else if (method == 'textDocument/didChange') {
			handleDidChange(msg);
		} else if (method == 'textDocument/didSave') {
			handleDidSave(msg);
		} else if (method == 'textDocument/didClose') {
			handleDidClose(msg);
		} else if (method == 'textDocument/hover') {
			handleHover(msg);
		} else if (method == 'textDocument/completion') {
			handleCompletion(msg);
		} else if (method == 'textDocument/definition') {
			handleDefinition(msg);
		} else if (method == 'shutdown') {
			sendResponse(msg.id, null);
		} else if (method == 'exit') {
			untyped __js__('process').exit(0);
		}
	}

	function handleInitialize(msg: Dynamic) {
		var result = {
			capabilities: {
				textDocumentSync: {
					openClose: true,
					change: 1,
					save: { includeText: true }
				},
				hoverProvider: true,
				completionProvider: {
					triggerCharacters: ['(', ' ', ')']
				},
				definitionProvider: true
			},
			serverInfo: {
				name: 'valoric-lsp',
				version: '0.1.0'
			}
		};
		sendResponse(msg.id, result);
	}

	function handleDidOpen(msg: Dynamic) {
		var uri: String = msg.params.textDocument.uri;
		var text: String = msg.params.textDocument.text;
		documents.set(uri, text);
		publishDiagnostics(uri, text);
	}

	function handleDidChange(msg: Dynamic) {
		var uri: String = msg.params.textDocument.uri;
		if (msg.params.contentChanges != null) {
			var changes: Array<Dynamic> = msg.params.contentChanges;
			if (changes.length > 0) {
				var text: String = changes[changes.length - 1].text;
				if (text != null) {
					documents.set(uri, text);
					publishDiagnostics(uri, text);
				}
			}
		}
	}

	function handleDidSave(msg: Dynamic) {
		var uri: String = msg.params.textDocument.uri;
		if (msg.params.text != null) {
			documents.set(uri, msg.params.text);
		}
		publishDiagnostics(uri, documents.get(uri));
	}

	function handleDidClose(msg: Dynamic) {
		documents.remove(msg.params.textDocument.uri);
	}

	function handleHover(msg: Dynamic) {
		var uri: String = msg.params.textDocument.uri;
		var pos: Dynamic = msg.params.position;
		var text = documents.get(uri);
		if (text == null) {
			sendResponse(msg.id, null);
			return;
		}

		var word = getWordAtPosition(text, pos.line, pos.character);
		var doc = getBuiltinDoc(word);
		if (doc != null) {
			sendResponse(msg.id, {
				contents: {
					kind: 'markdown',
					value: doc
				}
			});
		} else {
			sendResponse(msg.id, null);
		}
	}

	function handleCompletion(msg: Dynamic) {
		var items: Array<Dynamic> = [];
		for (name in Builtins.names) {
			items.push({
				label: name,
				kind: 3,
				detail: 'builtin',
				documentation: getBuiltinDoc(name)
			});
		}
		for (kw in ['lambda', 'let', 'if', 'def', 'set!', 'begin', 'while', 'and', 'or', 'not', 'quote', 'cons', 'car', 'cdr', 'list']) {
			items.push({
				label: kw,
				kind: 14,
				detail: 'special form'
			});
		}
		sendResponse(msg.id, items);
	}

	function handleDefinition(msg: Dynamic) {
		sendResponse(msg.id, null);
	}

	// ─── Diagnostics ────────────────────────────────────────────

	function publishDiagnostics(uri: String, text: String) {
		var diagnostics: Array<Dynamic> = [];

		try {
			var lexer = new Lexer(text);
			var tokens = lexer.tokenize();
			var parser = new Parser(tokens);
			parser.parseAll();
		} catch (e: Dynamic) {
			var msg = Std.string(e);
			var line = 0;
			var col = 0;
			var regex = ~/@?(\d+):(\d+)/;
			if (regex.match(msg)) {
				line = Std.parseInt(regex.matched(1)) - 1;
				col = Std.parseInt(regex.matched(2)) - 1;
			}
			diagnostics.push({
				range: {
					start: { line: line, character: col },
					end: { line: line, character: col + 1 }
				},
				severity: 1,
				source: 'valoric',
				message: msg
			});
		}

		sendNotification('textDocument/publishDiagnostics', {
			uri: uri,
			diagnostics: diagnostics
		});
	}

	// ─── Helpers ────────────────────────────────────────────────

	function getWordAtPosition(text: String, line: Int, char: Int): String {
		var lines = text.split('\n');
		if (line >= lines.length) return '';
		var lineText = lines[line];
		if (char >= lineText.length) return '';

		var start = char;
		while (start > 0 && isIdentChar(lineText.charAt(start - 1))) {
			start--;
		}
		var end = char;
		while (end < lineText.length && isIdentChar(lineText.charAt(end))) {
			end++;
		}

		return lineText.substring(start, end);
	}

	function isIdentChar(c: String): Bool {
		var code = c.charCodeAt(0);
		if (code >= 48 && code <= 57) return true;
		if (code >= 65 && code <= 90) return true;
		if (code >= 97 && code <= 122) return true;
		return switch (code) {
			case 43, 45, 42, 47, 60, 62, 61, 33, 63, 95, 46, 58, 64, 36, 37, 94, 38, 126, 124: true;
			default: false;
		};
	}

	function getBuiltinDoc(name: String): Null<String> {
		return switch (name) {
			case "+": "**+** `(+ x y ...)` — Numeric addition";
			case "-": "**-** `(- x y)` — Numeric subtraction";
		 case "*": "**\\*** `(* x y ...)` — Numeric multiplication";
			case "/": "**/** `(/ x y)` — Numeric division";
			case "mod": "**mod** `(mod x y)` — Modulo";
			case "=": "**=** `(= a b)` — Deep equality";
			case "<": "**<** `(< a b)` — Less than";
			case ">": "**>** `(> a b)` — Greater than";
			case "<=": "**<=** `(<= a b)` — Less or equal";
			case ">=": "**>=** `(>= a b)` — Greater or equal";
			case "cons": "**cons** `(cons a b)` — Construct pair";
			case "car": "**car** `(car pair)` — First element";
			case "cdr": "**cdr** `(cdr pair)` — Rest of pair";
			case "list": "**list** `(list x ...)` — Create list";
			case "append": "**append** `(append lst ...)` — Concatenate lists";
			case "length": "**length** `(length lst)` — List length";
			case "null?": "**null?** `(null? x)` — Check for nil";
			case "int?": "**int?** `(int? x)` — Check for number";
			case "string?": "**string?** `(string? x)` — Check for string";
			case "print": "**print** `(print x ...)` — Print values";
			case "lambda": "**lambda** `(lambda (params...) body)` — Anonymous function";
			case "let": "**let** `((let ((name val) ...) body)` — Local bindings";
			case "if": "**if** `(if cond then else?)` — Conditional";
			case "def": "**def** `(def name val)` — Define global";
			case "set!": "**set!** `(set! name val)` — Mutate variable";
			case "begin": "**begin** `(begin expr ...)` — Sequence expressions";
			case "while": "**while** `(while cond body ...)` — Loop";
			case "and": "**and** `(and expr ...)` — Short-circuit and";
			case "or": "**or** `(or expr ...)` — Short-circuit or";
			case "not": "**not** `(not x)` — Logical negation";
			case "quote": "**quote** `(quote expr)` — Quote expression";
			case _: null;
		}
	}

	// ─── JSON-RPC communication ────────────────────────────────

	function sendResponse(id: Null<Int>, result: Dynamic) {
		var response = {
			jsonrpc: '2.0',
			id: id,
			result: result
		};
		sendRaw(haxe.Json.stringify(response));
	}

	function sendNotification(method: String, params: Dynamic) {
		var notification = {
			jsonrpc: '2.0',
			method: method,
			params: params
		};
		sendRaw(haxe.Json.stringify(notification));
	}

	function sendRaw(json: String) {
		var msg = 'Content-Length: ${json.length}\r\n\r\n$json';
		untyped __js__('process').stdout.write(msg);
	}

	function log(msg: String) {
		untyped __js__('process').stderr.write('[valoric-lsp] $msg\n');
	}
}
