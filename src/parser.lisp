;;;; parser.lisp — Recursive-descent parser for Valoric AST
;;;;

(in-package #:valoric)

;;; ═══════════════════════════════════════════════════════════════
;;; AST node types (represented as lists/structs)
;;; ═══════════════════════════════════════════════════════════════

;;; AST nodes are represented as:
;;;   (quote . EXPR)         — quoted expression
;;;   (:atom . ATOM-DATA)    — literal atom
;;;   (:list . ITEMS)        — list expression
;;;
;;; Atoms are:
;;;   (:int . FLOAT)         — integer literal
;;;   (:float . FLOAT)       — float literal
;;;   (:string . STRING)     — string literal
;;;   (:ident . STRING)      — identifier/symbol
;;;   (:bool . STRING)       — boolean literal
;;;   (:nil)                 — nil literal

(defun ast-int (v) (cons :int v))
(defun ast-float (v) (cons :float v))
(defun ast-string (v) (cons :string v))
(defun ast-ident (v) (cons :ident v))
(defun ast-bool (v) (cons :bool v))
(defun ast-nil () (list :nil))
(defun ast-list (items) (cons :list items))
(defun ast-quote (inner) (cons :quote inner))

(defun ast-type (expr) (car expr))
(defun ast-value (expr) (cdr expr))

;;; ═══════════════════════════════════════════════════════════════
;;; Parser state
;;; ═══════════════════════════════════════════════════════════════

(defstruct parser
  (tokens nil :type list)
  (pos 0 :type fixnum))

(defun parser-peek (p)
  (if (< (parser-pos p) (length (parser-tokens p)))
      (nth (parser-pos p) (parser-tokens p))
      nil))

(defun parser-advance (p)
  (let ((tok (parser-peek p)))
    (incf (parser-pos p))
    tok))

(defun parser-expect (p type)
  (let ((tok (parser-peek p)))
    (unless tok
      (error "Unexpected EOF, expected ~a" type))
    (unless (eq (tok-type tok) type)
      (error "Expected ~a but got ~a at ~a:~a"
             type (tok-type tok) (tok-line tok) (tok-col tok)))
    (parser-advance p)))

;;; ═══════════════════════════════════════════════════════════════
;;; Parse entry points
;;; ═══════════════════════════════════════════════════════════════

(defun parse-source (source)
  "Parse a source string into a list of AST expressions"
  (let* ((tokens (tokenize source))
         (parser (make-parser :tokens tokens)))
    (parse-all parser)))

(defun parse-all (parser)
  "Parse all expressions until EOF"
  (let ((exprs nil))
    (loop
      (let ((tok (parser-peek parser)))
        (unless tok (return))
        (when (eq (tok-type tok) :eof) (return))
        (push (parse-expr parser) exprs)))
    (nreverse exprs)))

(defun parse-expr (parser)
  "Parse a single expression"
  (let ((tok (parser-peek parser)))
    (unless tok (error "Unexpected EOF"))
    (case (tok-type tok)
      (:paren-open (parse-list parser))
      (:quote
       (parser-advance parser)
       (ast-quote (parse-expr parser)))
      (:int
       (let ((tok (parser-advance parser)))
         (ast-int (read-from-string (tok-value tok)))))
      (:float
       (let ((tok (parser-advance parser)))
         (ast-float (read-from-string (tok-value tok)))))
      (:string
       (let ((tok (parser-advance parser)))
         (ast-string (tok-value tok))))
      (:bool
       (let ((tok (parser-advance parser)))
         (ast-bool (tok-value tok))))
      (:nil
       (parser-advance parser)
       (ast-nil))
      (:ident
       (let ((tok (parser-advance parser)))
         (ast-ident (tok-value tok))))
      (otherwise
       (error "Unexpected token ~a at ~a:~a"
              (tok-type tok) (tok-line tok) (tok-col tok))))))

(defun parse-list (parser)
  "Parse a parenthesized list"
  (parser-expect parser :paren-open)
  (let ((items nil))
    (loop
      (let ((tok (parser-peek parser)))
        (unless tok (error "Unmatched ("))
        (when (eq (tok-type tok) :paren-close)
          (parser-advance parser)
          (return))
        (push (parse-expr parser) items)))
    (ast-list (nreverse items))))
