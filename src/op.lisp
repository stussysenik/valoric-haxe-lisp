;;;; op.lisp — RISC-style opcodes for the Valoric VM
;;;;

(in-package #:valoric)

;;; ═══════════════════════════════════════════════════════════════
;;; Opcode encoding: each opcode is a CONS cell (TYPE . ARGS)
;;; TYPE is a keyword symbol, ARGS is a list of immediates
;;; ═══════════════════════════════════════════════════════════════

(deftype opcode () 'cons)

;;; ── Opcode constructors ──────────────────────────────────────

(defun op-type (op) (car op))
(defun op-arg1 (op) (cadr op))
(defun op-arg2 (op) (caddr op))

(defun op-nop ()       (cons :nop nil))
(defun op-halt ()      (cons :halt nil))
(defun op-push-const (idx) (cons :push-const (list idx)))
(defun op-push-reg (r)   (cons :push-reg (list r)))
(defun op-pop-reg (r)    (cons :pop-reg (list r)))
(defun op-mov-reg (dst src) (cons :mov-reg (list dst src)))
(defun op-dup ()         (cons :dup nil))
(defun op-swap ()        (cons :swap nil))
(defun op-drop ()        (cons :drop nil))
(defun op-pick (n)       (cons :pick (list n)))
(defun op-rot ()         (cons :rot nil))

(defun op-add ()         (cons :add nil))
(defun op-sub ()         (cons :sub nil))
(defun op-mul ()         (cons :mul nil))
(defun op-div ()         (cons :div nil))
(defun op-mod ()         (cons :mod nil))
(defun op-neg ()         (cons :neg nil))
(defun op-inc ()         (cons :inc nil))
(defun op-dec ()         (cons :dec nil))

(defun op-and-op ()      (cons :and nil))     ; renamed from 'and' (CL reserved)
(defun op-or-op ()       (cons :or nil))       ; renamed from 'or'
(defun op-xor-op ()      (cons :xor nil))
(defun op-not-op ()      (cons :not nil))
(defun op-shl ()         (cons :shl nil))
(defun op-shr ()         (cons :shr nil))
(defun op-asr ()         (cons :asr nil))

(defun op-cmp ()         (cons :cmp nil))
(defun op-cmn ()         (cons :cmn nil))
(defun op-tst ()         (cons :tst nil))

(defun op-jmp (addr)     (cons :jmp (list addr)))
(defun op-jeq (addr)     (cons :jeq (list addr)))
(defun op-jne (addr)     (cons :jne (list addr)))
(defun op-jlt (addr)     (cons :jlt (list addr)))
(defun op-jgt (addr)     (cons :jgt (list addr)))
(defun op-jle (addr)     (cons :jle (list addr)))
(defun op-jge (addr)     (cons :jge (list addr)))
(defun op-jz (addr)      (cons :jz (list addr)))
(defun op-jnz (addr)     (cons :jnz (list addr)))

(defun op-call (addr arity)    (cons :call (list addr arity)))
(defun op-tail-call (addr arity) (cons :tail-call (list addr arity)))
(defun op-ret ()               (cons :ret nil))
(defun op-call-closure (arity) (cons :call-closure (list arity)))
(defun op-make-closure ()      (cons :make-closure nil))

(defun op-mem-load (offset)    (cons :mem-load (list offset)))
(defun op-mem-store (offset)   (cons :mem-store (list offset)))
(defun op-stack-local (idx)    (cons :stack-local (list idx)))
(defun op-stack-store (idx)    (cons :stack-store (list idx)))
(defun op-global-load (idx)    (cons :global-load (list idx)))
(defun op-global-store (idx)   (cons :global-store (list idx)))

(defun op-cons ()         (cons :cons nil))
(defun op-car ()          (cons :car nil))
(defun op-cdr ()          (cons :cdr nil))
(defun op-list-op (n)     (cons :list (list n)))    ; 'list is CL reserved
(defun op-append ()       (cons :append nil))
(defun op-length ()       (cons :length nil))

(defun op-is-nil ()       (cons :is-nil nil))
(defun op-is-list ()      (cons :is-list nil))
(defun op-is-int ()       (cons :is-int nil))
(defun op-is-float ()     (cons :is-float nil))
(defun op-is-string ()    (cons :is-string nil))
(defun op-is-closure ()   (cons :is-closure nil))
(defun op-type-of ()      (cons :type-of nil))

(defun op-print ()        (cons :print nil))
(defun op-print-raw ()    (cons :print-raw nil))
(defun op-inspect ()      (cons :inspect nil))
(defun op-read-line ()    (cons :read-line nil))

;;; ── Opcode name (for trace/debug) ─────────────────────────────

(defun op-name (op)
  (string-downcase (symbol-name (car op))))

;;; ── Branch target helpers ─────────────────────────────────────

(defun branch-target (op)
  "Extract the branch target address from a branch opcode"
  (case (car op)
    ((:jmp :jeq :jne :jlt :jgt :jle :jge :jz :jnz :call :tail-call)
     (cadr op))
    (otherwise nil)))

(defun op-has-target-p (op)
  "True if this opcode has a branch target"
  (member (car op) '(:jmp :jeq :jne :jlt :jgt :jle :jge :jz :jnz :call :tail-call)))

(defun op-terminates-p (op)
  "True if this opcode terminates a basic block"
  (member (car op) '(:jmp :jeq :jne :jlt :jgt :jle :jge :jz :jnz :ret :halt :tail-call)))

(defun op-falls-through-p (op)
  "True if execution can fall through to the next opcode"
  (not (member (car op) '(:jmp :ret :halt :tail-call))))
