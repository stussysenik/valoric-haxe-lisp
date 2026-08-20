;;;; package.lisp — Package definitions for Valoric

(defpackage #:valoric
  (:use #:cl)
  (:export
   ;; Main entry points
   #:run-repl
   #:run-file
   #:run-source
   #:execute-source
   #:valoric-main

   ;; VM
   #:vm
   #:vm-pc
   #:vm-stack
   #:vm-registers
   #:vm-globals
   #:vm-memory
   #:vm-code
   #:vm-constants
   #:vm-running
   #:vm-trace
   #:vm-execute
   #:vm-run-loop
   #:vm-push
   #:vm-pop
   #:vm-peek

   ;; Compiler
   #:compile-program
   #:compile-expr

   ;; Optimizer
   #:optimize-bc

   ;; Values
   #:v-num #:v-bool #:v-string #:v-nil #:v-pair #:v-list
   #:v-symbol #:v-compiled #:v-closure #:v-native #:v-void
   #:v-num-p #:v-bool-p #:v-string-p #:v-nil-p #:v-pair-p #:v-list-p
   #:v-symbol-p #:v-compiled-p #:v-closure-p #:v-native-p #:v-void-p

   ;; Value utilities
   #:v-to-string
   #:v-type-name
   #:v-truthyp
   #:v-equal
   #:v-to-float
   #:v-compare

   ;; Lexer/Parser
   #:tokenize
   #:parse-source
   #:parse-all

   ;; Code object
   #:make-fn-code #:code-name #:code-params #:code-locals
   #:code-bytecode #:code-constants #:code-stack-size

   ;; Opcodes — constructors
   #:op-nop #:op-halt
   #:op-push-const #:op-push-reg #:op-pop-reg #:op-mov-reg
   #:op-dup #:op-swap #:op-drop #:op-pick #:op-rot
   #:op-add #:op-sub #:op-mul #:op-div #:op-mod #:op-neg #:op-inc #:op-dec
   #:op-and #:op-or #:op-xor #:op-not #:op-shl #:op-shr #:op-asr
   #:op-cmp #:op-cmn #:op-tst
   #:op-jmp #:op-jeq #:op-jne #:op-jlt #:op-jgt #:op-jle #:op-jge #:op-jz #:op-jnz
   #:op-call #:op-tail-call #:op-ret #:op-call-closure #:op-make-closure
   #:op-mem-load #:op-mem-store
   #:op-stack-local #:op-stack-store
   #:op-global-load #:op-global-store
   #:op-cons #:op-car #:op-cdr #:op-list #:op-append #:op-length
   #:op-is-nil #:op-is-list #:op-is-int #:op-is-float
   #:op-is-string #:op-is-closure #:op-type-of
   #:op-print #:op-print-raw #:op-inspect #:op-read-line

   ;; Opcode accessors
   #:op-type #:op-arg1 #:op-arg2))

(defpackage #:valoric-occlevel
  (:use #:cl #:valoric)
  (:export #:disassemble))
