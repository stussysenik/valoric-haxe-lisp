;;;; valoric.asd — ASDF system definition for Valoric Lisp

(asdf:defsystem #:valoric
  :description "Valoric — A Lisp with RISC-assembly primitives"
  :author "Valoric Project"
  :license "MIT"
  :version "0.1.0"
  :depends-on (#:bordeaux-threads #:alexandria #:split-sequence)
  :components
  ((:module "src"
    :components
    ((:file "package")
     (:file "values" :depends-on ("package"))
     (:file "op" :depends-on ("package"))
     (:file "lexer" :depends-on ("package"))
     (:file "parser" :depends-on ("package" "lexer"))
     (:file "compiler" :depends-on ("package" "values" "op"))
     (:file "optimizer" :depends-on ("package" "op"))
     (:file "native" :depends-on ("package" "values"))
     (:file "vm" :depends-on ("package" "values" "op" "native"))
     (:file "repl" :depends-on ("package" "parser" "compiler" "optimizer" "vm"))
     (:file "main" :depends-on ("package" "repl" "parser" "compiler" "optimizer" "vm"))))))

(asdf:defsystem #:valoric/web
  :description "Valoric Web REPL and B2B workspace"
  :author "Valoric Project"
  :license "MIT"
  :depends-on (#:valoric #:hunchentoot #:cl-who #:parenscript #:cl-json #:bordeaux-threads)
  :components
  ((:module "web"
    :components
    ((:file "package")
     (:file "server" :depends-on ("package"))
     (:file "client" :depends-on ("package"))))))
