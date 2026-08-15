.PHONY: all js native interp test clean

all: interp

js:
	haxe build.hxml --run Main --help 2>/dev/null; \
	haxe -js bin/valoric.js -cp src -main Main -D js-flatten

native:
	haxe -cpp bin/cpp -cp src -main Main

interp:
	haxe -cp src -main Main --interp

repl:
	haxe -cp src -main Main --interp --repl

run-test:
	haxe -cp src -main Main --interp --file test/fibonacci.val

clean:
	rm -rf bin/
