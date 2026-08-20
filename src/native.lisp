;;;; native.lisp — Built-in native functions for the Valoric VM

(in-package #:valoric)

(defun vm-init-builtins (vm)
  "Register all standard built-in functions"
  ;; Arithmetic
  (vm-register-builtin vm "+" 2
    (lambda (args vm)
      (declare (ignore vm))
      (vm-add-values (first args) (second args))))

  (vm-register-builtin vm "-" 2
    (lambda (args vm)
      (declare (ignore vm))
      (vm-sub-values (first args) (second args))))

  (vm-register-builtin vm "*" 2
    (lambda (args vm)
      (declare (ignore vm))
      (vm-mul-values (first args) (second args))))

  (vm-register-builtin vm "/" 2
    (lambda (args vm)
      (declare (ignore vm))
      (vm-div-values (first args) (second args))))

  (vm-register-builtin vm "mod" 2
    (lambda (args vm)
      (declare (ignore vm))
      (vm-mod-values (first args) (second args))))

  ;; Comparison
  (vm-register-builtin vm "=" 2
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-bool (v-equal (first args) (second args)))))

  (vm-register-builtin vm "<" 2
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-bool (< (vm-compare-values (first args) (second args)) 0))))

  (vm-register-builtin vm ">" 2
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-bool (> (vm-compare-values (first args) (second args)) 0))))

  (vm-register-builtin vm "<=" 2
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-bool (<= (vm-compare-values (first args) (second args)) 0))))

  (vm-register-builtin vm ">=" 2
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-bool (>= (vm-compare-values (first args) (second args)) 0))))

  ;; List operations
  (vm-register-builtin vm "cons" 2
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-pair (first args) (second args))))

  (vm-register-builtin vm "car" 1
    (lambda (args vm)
      (declare (ignore vm))
      (let ((v (first args)))
        (cond
          ((v-pair-p v) (v-pair-car v))
          ((and (v-list-p v) (v-list-items v))
           (first (v-list-items v)))
          (t (error "car requires a pair"))))))

  (vm-register-builtin vm "cdr" 1
    (lambda (args vm)
      (declare (ignore vm))
      (let ((v (first args)))
        (cond
          ((v-pair-p v) (v-pair-cdr v))
          ((and (v-list-p v) (v-list-items v))
           (make-v-list (rest (v-list-items v))))
          (t (error "cdr requires a pair"))))))

  (vm-register-builtin vm "list" -1
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-list args)))

  (vm-register-builtin vm "append" -1
    (lambda (args vm)
      (declare (ignore vm))
      (let ((result nil))
        (dolist (a args)
          (if (v-list-p a)
              (setf result (append result (copy-list (v-list-items a))))
              (push a result)))
        (make-v-list (reverse result)))))

  (vm-register-builtin vm "length" 1
    (lambda (args vm)
      (declare (ignore vm))
      (let ((v (first args)))
        (cond
          ((v-list-p v) (make-v-num (length (v-list-items v))))
          ((v-pair-p v) (make-v-num (vm-list-length v)))
          ((v-string-p v) (make-v-num (length (v-string-value v))))
          (t (make-v-num 0))))))

  ;; Type predicates
  (vm-register-builtin vm "null?" 1
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-bool (v-nil-p (first args)))))

  (vm-register-builtin vm "list?" 1
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-bool (or (v-list-p (first args)) (v-pair-p (first args))))))

  (vm-register-builtin vm "int?" 1
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-bool (v-num-p (first args)))))

  (vm-register-builtin vm "float?" 1
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-bool (v-num-p (first args)))))

  (vm-register-builtin vm "string?" 1
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-bool (v-string-p (first args)))))

  (vm-register-builtin vm "bool?" 1
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-bool (v-bool-p (first args)))))

  (vm-register-builtin vm "fn?" 1
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-bool (or (v-closure-p (first args)) (v-native-p (first args))))))

  (vm-register-builtin vm "type-of" 1
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-string (v-type-name (first args)))))

  ;; String ops
  (vm-register-builtin vm "str-concat" -1
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-string (apply #'concatenate 'string (mapcar #'v-to-string args)))))

  (vm-register-builtin vm "str-length" 1
    (lambda (args vm)
      (declare (ignore vm))
      (let ((v (first args)))
        (if (v-string-p v)
            (make-v-num (length (v-string-value v)))
            (error "str-length requires string")))))

  ;; Math
  (vm-register-builtin vm "sqrt" 1
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-num (sqrt (v-to-float (first args))))))

  (vm-register-builtin vm "abs" 1
    (lambda (args vm)
      (declare (ignore vm))
      (let ((v (first args)))
        (if (v-num-p v)
            (make-v-num (abs (v-num-value v)))
            (error "abs requires number")))))

  (vm-register-builtin vm "min" 2
    (lambda (args vm)
      (declare (ignore vm))
      (if (<= (vm-compare-values (first args) (second args)) 0)
          (first args)
          (second args))))

  (vm-register-builtin vm "max" 2
    (lambda (args vm)
      (declare (ignore vm))
      (if (>= (vm-compare-values (first args) (second args)) 0)
          (first args)
          (second args))))

  ;; Bitwise
  (vm-register-builtin vm "bit-and" 2
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-num (logand (floor (v-to-float (first args)))
                           (floor (v-to-float (second args)))))))

  (vm-register-builtin vm "bit-or" 2
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-num (logior (floor (v-to-float (first args)))
                           (floor (v-to-float (second args)))))))

  (vm-register-builtin vm "bit-xor" 2
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-num (logxor (floor (v-to-float (first args)))
                           (floor (v-to-float (second args)))))))

  (vm-register-builtin vm "bit-not" 1
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-num (lognot (floor (v-to-float (first args))))))

  (vm-register-builtin vm "bit-shl" 2
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-num (ash (floor (v-to-float (first args)))
                        (floor (v-to-float (second args))))))

  (vm-register-builtin vm "bit-shr" 2
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-num (ash (floor (v-to-float (first args)))
                        (- (floor (v-to-float (second args)))))))

  ;; I/O
  (vm-register-builtin vm "print" -1
    (lambda (args vm)
      (declare (ignore vm))
      (format t "~{~a~^ ~}" (mapcar #'v-to-string args))
      (terpri)
      *v-nil*))

  (vm-register-builtin vm "println" -1
    (lambda (args vm)
      (declare (ignore vm))
      (format t "~{~a~^ ~}" (mapcar #'v-to-string args))
      (terpri)
      *v-nil*))

  (vm-register-builtin vm "inspect" 1
    (lambda (args vm)
      (declare (ignore vm))
      (let ((v (first args)))
        (format t "~a : ~a~%" (v-to-string v) (v-type-name v))
        v)))

  ;; Utility
  (vm-register-builtin vm "not" 1
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-bool (not (v-truthyp (first args))))))

  (vm-register-builtin vm "eq?" 2
    (lambda (args vm)
      (declare (ignore vm))
      (make-v-bool (v-equal (first args) (second args)))))

  (vm-register-builtin vm "apply" 2
    (lambda (args vm)
      (let ((fn (first args))
            (arg-list (second args)))
        (unless (v-list-p arg-list)
          (error "apply requires a list as second arg"))
        (vm-call-function vm fn (v-list-items arg-list)))))

  ;; Memory
  (vm-register-builtin vm "mem-read" 1
    (lambda (args vm)
      (let ((v (first args)))
        (if (v-num-p v)
            (aref (vm-memory vm) (floor (v-num-value v)))
            (error "mem-read requires numeric address")))))

  (vm-register-builtin vm "mem-store" 2
    (lambda (args vm)
      (let ((addr (first args))
            (val (second args)))
        (if (v-num-p addr)
            (progn
              (setf (aref (vm-memory vm) (floor (v-num-value addr))) val)
              *v-nil*)
            (error "mem-store requires numeric address")))))

  ;; Reset globals to skip builtins
  (setf (vm-globals vm)
        (subseq (vm-globals vm) 0
                (hash-table-count (vm-builtins vm)))))

;;; ═══════════════════════════════════════════════════════════════
;;; Builtin registry lookup (for compiler)
;;; ═══════════════════════════════════════════════════════════════

(defvar *builtin-names*
  '("+" "-" "*" "/" "mod"
    "=" "<" ">" "<=" ">="
    "cons" "car" "cdr" "list" "append" "length"
    "null?" "list?"
    "int?" "float?" "string?" "bool?" "fn?"
    "type-of"
    "str-concat" "str-length"
    "sqrt" "abs" "min" "max"
    "bit-and" "bit-or" "bit-xor" "bit-not" "bit-shl" "bit-shr"
    "print" "println" "inspect"
    "not" "eq?" "apply"
    "mem-read" "mem-store")
  "List of all builtin function names in registration order")

(defun builtin-index (name)
  (position name *builtin-names* :test #'string=))

(defun builtin-p (name)
  (member name *builtin-names* :test #'string=))
