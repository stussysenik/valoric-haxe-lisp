;;;; compiler.lisp — AST -> RISC bytecode compiler for Valoric

(in-package #:valoric)

;;; ═══════════════════════════════════════════════════════════════
;;; Compiler state
;;; ═══════════════════════════════════════════════════════════════

(defstruct compiler
  (constants nil)
  (constant-map (make-hash-table :test 'equal))
  (globals (make-hash-table :test 'equal))
  (next-global 0)
  (ops nil)
  (macros (make-hash-table :test 'equal)))

;;; ═══════════════════════════════════════════════════════════════
;;; Constant pool
;;; ═══════════════════════════════════════════════════════════════

(defun compiler-add-constant (comp value)
  (let ((key (v-to-string value)))
    (multiple-value-bind (existing found)
        (gethash key (compiler-constant-map comp))
      (if found
          existing
          (let ((idx (length (compiler-constants comp))))
            (push value (compiler-constants comp))
            (setf (gethash key (compiler-constant-map comp)) idx)
            idx)))))

(defun compiler-add-num (comp n)
  (compiler-add-constant comp (make-v-num n)))

(defun compiler-add-bool (comp b)
  (compiler-add-constant comp (make-v-bool b)))

;;; ═══════════════════════════════════════════════════════════════
;;; Global index management
;;; ═══════════════════════════════════════════════════════════════

(defun compiler-global-index (comp name)
  (multiple-value-bind (existing found)
      (gethash name (compiler-globals comp))
    (if found
        existing
        (let ((idx (compiler-next-global comp)))
          (setf (gethash name (compiler-globals comp)) idx)
          (incf (compiler-next-global comp))
          idx))))

;;; ═══════════════════════════════════════════════════════════════
;;; Bytecode emission
;;; ═══════════════════════════════════════════════════════════════

(defun emit (comp op)
  (push op (compiler-ops comp)))

(defun emit-push-const (comp value)
  (emit comp (op-push-const (compiler-add-constant comp value))))

(defun emit-jump (comp opcode-fn)
  "Emit a jump with placeholder target, return index for fixup"
  (let ((idx (length (compiler-ops comp))))
    (emit comp (funcall opcode-fn 0))
    idx))

(defun fix-jump (comp op-idx target)
  (let ((op (nth op-idx (compiler-ops comp))))
    (setf (nth op-idx (compiler-ops comp))
          (ecase (op-type op)
            (:jmp (op-jmp target))
            (:jeq (op-jeq target))
            (:jne (op-jne target))
            (:jlt (op-jlt target))
            (:jgt (op-jgt target))
            (:jle (op-jle target))
            (:jge (op-jge target))
            (:jz (op-jz target))
            (:jnz (op-jnz target))))))

;;; ═══════════════════════════════════════════════════════════════
;;; Top-level compilation
;;; ═══════════════════════════════════════════════════════════════

(defun compile-program (exprs)
  (let ((comp (make-compiler)))

    ;; Pass 0: collect macros
    (dolist (e exprs)
      (compile-collect-macro comp e))

    ;; Pass 1: register top-level defs
    (dolist (e exprs)
      (compile-collect-def comp e))

    ;; Pass 2: compile expressions
    (let ((non-macro-count
            (count-if #'not-macro-p exprs))
          (compiled 0))
      (dolist (e exprs)
        (unless (is-macro-def-p e)
          (compile-expr comp e nil)
          (incf compiled)
          (when (< compiled non-macro-count)
            (emit comp (op-drop))))))

    ;; Emit HALT
    (emit comp (op-halt))

    (make-fn-code
     :name "main"
     :params nil
     :locals 0
     :bytecode (coerce (reverse (compiler-ops comp)) 'vector)
     :constants (compiler-constants comp)
     :stack-size 64)))

(defun compile-collect-macro (comp e)
  (when (and (eq (ast-type e) :list)
             (ast-value e)
             (>= (length (ast-value e)) 4))
    (let ((items (ast-value e)))
      (when (and (eq (ast-type (first items)) :ident)
                 (string= (ast-value (first items)) "defmacro"))
        (let ((name (ast-value (second items)))
              (params (third items))
              (body (fourth items)))
          (setf (gethash name (compiler-macros comp))
                (ast-list (list (ast-ident "lambda") params body))))))))

(defun compile-collect-def (comp e)
  (when (and (eq (ast-type e) :list)
             (ast-value e)
             (>= (length (ast-value e)) 3))
    (let ((items (ast-value e)))
      (when (and (eq (ast-type (first items)) :ident)
                 (string= (ast-value (first items)) "def"))
        (compiler-global-index comp (ast-value (second items)))))))

(defun not-macro-p (e)
  (not (is-macro-def-p e)))

(defun is-macro-def-p (e)
  (and (eq (ast-type e) :list)
       (ast-value e)
       (>= (length (ast-value e)) 4)
       (let ((items (ast-value e)))
         (and (eq (ast-type (first items)) :ident)
              (string= (ast-value (first items)) "defmacro")))))

;;; ═══════════════════════════════════════════════════════════════
;;; Expression compilation
;;; ═══════════════════════════════════════════════════════════════

(defun compile-expr (comp expr locals)
  (ecase (ast-type expr)
    (:int
     (emit-push-const comp (make-v-num (ast-value expr))))
    (:float
     (emit-push-const comp (make-v-num (ast-value expr))))
    (:string
     (emit-push-const comp (make-v-string (ast-value expr))))
    (:bool
     (emit-push-const comp (make-v-bool (string= (ast-value expr) "true"))))
    (:nil
     (emit-push-const comp *v-nil*))
    (:quote
     (compile-quote comp (ast-value expr)))
    (:list
     (if (null (ast-value expr))
         (emit-push-const comp *v-nil*)
         (compile-list-expr comp (ast-value expr) locals)))))

(defun compile-quote (comp inner)
  (emit-push-const comp (ast-to-value inner)))

(defun ast-to-value (expr)
  (ecase (ast-type expr)
    (:int (make-v-num (ast-value expr)))
    (:float (make-v-num (ast-value expr)))
    (:string (make-v-string (ast-value expr)))
    (:bool (make-v-bool (string= (ast-value expr) "true")))
    (:nil *v-nil*)
    (:ident (make-v-symbol (ast-value expr)))
    (:list (if (null (ast-value expr))
               *v-nil*
               (make-v-list (mapcar #'ast-to-value (ast-value expr)))))
    (:quote (make-v-symbol "quote"))))

(defun compile-list-expr (comp items locals)
  (let ((head (first items))
        (args (rest items)))
    (if (eq (ast-type head) :ident)
        (compile-special-or-call comp (ast-value head) args locals)
        (compile-apply comp head args locals))))

(defun compile-special-or-call (comp name args locals)
  (cond
    ((string= name "if") (compile-if comp args locals))
    ((string= name "let") (compile-let comp args locals))
    ((string= name "lambda") (compile-lambda comp args locals))
    ((string= name "def") (compile-def comp args locals))
    ((string= name "set!") (compile-set comp args locals))
    ((string= name "begin") (compile-begin comp args locals))
    ((string= name "while") (compile-while comp args locals))
    ((string= name "quote")
     (when (= (length args) 1)
       (compile-quote comp (first args))))
    ((string= name "cons") (compile-cons comp args locals))
    ((string= name "car")
     (when (= (length args) 1)
       (compile-expr comp (first args) locals)
       (emit comp (op-car))))
    ((string= name "cdr")
     (when (= (length args) 1)
       (compile-expr comp (first args) locals)
       (emit comp (op-cdr))))
    ((string= name "list")
     (dolist (a args)
       (compile-expr comp a locals))
     (emit comp (op-list-op (length args))))
    ((string= name "and") (compile-and comp args locals))
    ((string= name "or") (compile-or comp args locals))
    ((string= name "not") (compile-not comp args locals))
    ;; Check macros
    ((gethash name (compiler-macros comp))
     (let* ((template (gethash name (compiler-macros comp)))
            (expanded (expand-macro template args)))
       (compile-expr comp expanded locals)))
    (t (compile-apply comp (ast-ident name) args locals))))

;;; ═══════════════════════════════════════════════════════════════
;;; Special form compilers
;;; ═══════════════════════════════════════════════════════════════

(defun compile-if (comp args locals)
  (assert (>= (length args) 2) () "if requires at least 2 args")
  (let ((cond-expr (first args))
        (then-expr (second args))
        (else-expr (third args)))
    (compile-expr comp cond-expr locals)
    (let ((jz-idx (emit-jump comp #'op-jz)))
      (compile-expr comp then-expr locals)
      (if else-expr
          (let ((jmp-idx (emit-jump comp #'op-jmp)))
            (let ((alt-pos (length (compiler-ops comp))))
              (fix-jump comp jz-idx alt-pos)
              (compile-expr comp else-expr locals)
              (fix-jump comp jmp-idx (length (compiler-ops comp)))))
          (fix-jump comp jz-idx (length (compiler-ops comp)))))))

(defun compile-let (comp args locals)
  (assert (>= (length args) 2) () "let requires bindings and body")
  (let* ((bindings (ast-value (first args)))
         (body-exprs (rest args))
         (new-locals (copy-list locals)))
    (dolist (b bindings)
      (let* ((b-items (ast-value b))
             (bname (ast-value (first b-items)))
             (bval (second b-items)))
        (compile-expr comp bval new-locals)
        (push bname new-locals)
        (emit comp (op-stack-store (1- (length new-locals))))))
    (let ((body-len (length body-exprs)))
      (loop for i from 0 below body-len
            for b in body-exprs
            do (compile-expr comp b new-locals)
               (when (< i (1- body-len))
                 (emit comp (op-drop)))))))

(defun compile-lambda (comp args locals)
  (assert (>= (length args) 2) () "lambda requires params and body")
  (let* ((params (mapcar (lambda (p)
                            (if (eq (ast-type p) :ident)
                                (ast-value p)
                                (error "lambda param must be ident")))
                          (ast-value (first args))))
         (body (rest args))
         (sub (compile-sub-code "lambda" body params)))
    (emit-push-const comp (make-v-compiled sub))
    (dolist (l locals)
      (emit comp (op-stack-local (position l locals))))
    (emit comp (op-list-op (length locals)))
    (emit comp (op-make-closure))))

(defun compile-sub-code (name body-exprs params)
  (let ((sub-comp (make-compiler))
        (locals (copy-list params)))
    (let ((body-len (length body-exprs)))
      (loop for i from 0 below body-len
            for e in body-exprs
            do (compile-expr sub-comp e locals)
               (when (< i (1- body-len))
                 (emit sub-comp (op-drop)))))
    (emit sub-comp (op-ret))
    (make-fn-code
     :name name
     :params params
     :locals (length locals)
     :bytecode (coerce (reverse (compiler-ops sub-comp)) 'vector)
     :constants (compiler-constants sub-comp)
     :stack-size 64)))

(defun compile-def (comp args locals)
  (assert (= (length args) 2) () "def requires name and value")
  (let ((name (ast-value (first args)))
        (val (second args)))
    (compile-expr comp val locals)
    (emit comp (op-global-store (compiler-global-index comp name)))
    (emit-push-const comp *v-nil*)))

(defun compile-set (comp args locals)
  (assert (= (length args) 2) () "set! requires name and value")
  (let ((name (ast-value (first args)))
        (val (second args)))
    (compile-expr comp val locals)
    (let ((idx (position name locals)))
      (if idx
          (emit comp (op-stack-store idx))
          (emit comp (op-global-store (compiler-global-index comp name)))))))

(defun compile-begin (comp args locals)
  (let ((n (length args)))
    (loop for i from 0 below n
          for a in args
          do (compile-expr comp a locals)
             (when (< i (1- n))
               (emit comp (op-drop))))))

(defun compile-while (comp args locals)
  (assert (>= (length args) 2) () "while requires condition and body")
  (let ((loop-start (length (compiler-ops comp))))
    (compile-expr comp (first args) locals)
    (let ((jz-idx (emit-jump comp #'op-jz)))
      (dolist (b (rest args))
        (compile-expr comp b locals)
        (emit comp (op-drop)))
      (emit comp (op-jmp loop-start))
      (fix-jump comp jz-idx (length (compiler-ops comp)))
      (emit-push-const comp *v-nil*))))

(defun compile-cons (comp args locals)
  (assert (= (length args) 2) () "cons requires 2 args")
  (compile-expr comp (first args) locals)
  (compile-expr comp (second args) locals)
  (emit comp (op-cons)))

(defun compile-and (comp args locals)
  (if (null args)
      (emit-push-const comp (make-v-bool t))
      (let ((end-jumps nil))
        (dotimes (i (length args))
          (compile-expr comp (nth i args) locals)
          (when (< i (1- (length args)))
            (push (emit-jump comp #'op-jz) end-jumps)
            (emit comp (op-drop))))
        (let ((end (length (compiler-ops comp))))
          (dolist (j (reverse end-jumps))
            (fix-jump comp j end))))))

(defun compile-or (comp args locals)
  (if (null args)
      (emit-push-const comp (make-v-bool nil))
      (let ((end-jumps nil))
        (dotimes (i (length args))
          (compile-expr comp (nth i args) locals)
          (when (< i (1- (length args)))
            (push (emit-jump comp #'op-jnz) end-jumps)
            (emit comp (op-drop))))
        (let ((end (length (compiler-ops comp))))
          (dolist (j (reverse end-jumps))
            (fix-jump comp j end))))))

(defun compile-not (comp args locals)
  (compile-expr comp (first args) locals)
  (emit comp (op-push-const (compiler-add-bool comp nil)))
  (emit comp (op-cmp))
  (let ((jne-idx (emit-jump comp #'op-jne)))
    (emit-push-const comp (make-v-bool t))
    (let ((jmp-idx (emit-jump comp #'op-jmp)))
      (let ((alt-pos (length (compiler-ops comp))))
        (fix-jump comp jne-idx alt-pos)
        (emit-push-const comp (make-v-bool nil))
        (fix-jump comp jmp-idx (length (compiler-ops comp)))))))

;;; ═══════════════════════════════════════════════════════════════
;;; Function application
;;; ═══════════════════════════════════════════════════════════════

(defun compile-apply (comp func-expr args locals)
  (dolist (a args)
    (compile-expr comp a locals))
  (compile-expr comp func-expr locals)
  (emit comp (op-call-closure (length args))))

;;; ═══════════════════════════════════════════════════════════════
;;; Macro expansion (simplified)
;;; ═══════════════════════════════════════════════════════════════

(defun expand-macro (template args)
  (substitute-params template args))

(defun substitute-params (expr args)
  (ecase (ast-type expr)
    (:ident expr)  ; simplified — real macro system tracks param names
    (:list (ast-list (mapcar (lambda (item)
                                (substitute-params item args))
                              (ast-value expr))))
    (otherwise expr)))
