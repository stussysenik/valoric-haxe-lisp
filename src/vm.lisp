;;;; vm.lisp — Stack-based RISC virtual machine for Valoric
;;;;

(in-package #:valoric)

;;; ═══════════════════════════════════════════════════════════════
;;; VM state
;;; ═══════════════════════════════════════════════════════════════

(defstruct vm
  (stack #() :type vector)
  (sp 0 :type fixnum)                       ; stack pointer
  (registers (make-array 256 :initial-element nil) :type vector)
  (globals nil :type list)
  (memory (make-array 4096 :initial-element nil) :type vector)
  (pc 0 :type fixnum)
  (code #() :type vector)
  (constants nil :type list)
  (running nil :type boolean)

  ;; Condition flags (ARM-style: Z N C V)
  (flag-z nil :type boolean)
  (flag-n nil :type boolean)
  (flag-c nil :type boolean)
  (flag-v nil :type boolean)

  ;; Call stack
  (call-stack nil :type list)

  ;; Stats
  (instr-count 0 :type fixnum)
  (max-stack 0 :type fixnum)
  (trace nil :type boolean)

  ;; Builtin functions
  (builtins (make-hash-table :test 'equal)))

;;; ═══════════════════════════════════════════════════════════════
;;; Stack operations (inline for speed)
;;; ═══════════════════════════════════════════════════════════════

(declaim (inline vm-push vm-pop vm-peek vm-stack-ref))

(defun vm-push (vm value)
  (when (>= (vm-sp vm) (length (vm-stack vm)))
    ;; Grow stack if needed
    (let ((new-len (max 1 (* 2 (length (vm-stack vm))))))
      (setf (vm-stack vm) (adjust-array (vm-stack vm) new-len))))
  (setf (aref (vm-stack vm) (vm-sp vm)) value)
  (incf (vm-sp vm))
  (when (> (vm-sp vm) (vm-max-stack vm))
    (setf (vm-max-stack vm) (vm-sp vm))))

(defun vm-pop (vm)
  (when (<= (vm-sp vm) 0)
    (error "Stack underflow at pc=~a" (vm-pc vm)))
  (decf (vm-sp vm))
  (aref (vm-stack vm) (vm-sp vm)))

(defun vm-peek (vm)
  (when (<= (vm-sp vm) 0)
    (error "Stack underflow"))
  (aref (vm-stack vm) (1- (vm-sp vm))))

(defun vm-stack-ref (vm idx)
  (aref (vm-stack vm) idx))

(defun vm-stack-set (vm idx value)
  (setf (aref (vm-stack vm) idx) value))

(defun vm-shrink-stack (vm new-sp)
  (setf (vm-sp vm) new-sp))

;;; ═══════════════════════════════════════════════════════════════
;;; Call frame
;;; ═══════════════════════════════════════════════════════════════

(defstruct call-frame
  (return-addr 0 :type fixnum)
  (stack-base 0 :type fixnum))

;;; ═══════════════════════════════════════════════════════════════
;;; Built-in function registration
;;; ═══════════════════════════════════════════════════════════════

(defun vm-register-builtin (vm name arity fn)
  (let ((native (make-v-native fn name arity))
        (idx (length (vm-globals vm))))
    (setf (gethash name (vm-builtins vm))
          (cons idx native))
    (setf (vm-globals vm) (append (vm-globals vm) (list native)))
    idx))

(defun vm-find-builtin (vm name)
  (gethash name (vm-builtins vm)))

;;; ═══════════════════════════════════════════════════════════════
;;; Arithmetic helpers
;;; ═══════════════════════════════════════════════════════════════

(defun vm-add-values (a b)
  (cond
    ((and (v-num-p a) (v-num-p b))
     (make-v-num (+ (v-num-value a) (v-num-value b))))
    ((and (v-string-p a) (v-string-p b))
     (make-v-string (concatenate 'string (v-string-value a) (v-string-value b))))
    ((and (v-num-p a) (v-num-p b))
     (make-v-num (+ (v-num-value a) (v-num-value b))))
    (t (error "ADD type error: ~a + ~a" (v-type-name a) (v-type-name b)))))

(defun vm-sub-values (a b)
  (if (and (v-num-p a) (v-num-p b))
      (make-v-num (- (v-num-value a) (v-num-value b)))
      (error "SUB type error")))

(defun vm-mul-values (a b)
  (if (and (v-num-p a) (v-num-p b))
      (make-v-num (* (v-num-value a) (v-num-value b)))
      (error "MUL type error")))

(defun vm-div-values (a b)
  (if (and (v-num-p a) (v-num-p b))
      (make-v-num (/ (v-num-value a) (v-num-value b)))
      (error "DIV type error")))

(defun vm-mod-values (a b)
  (if (and (v-num-p a) (v-num-p b))
      (make-v-num (mod (v-num-value a) (v-num-value b)))
      (error "MOD type error")))

(defun vm-compare-values (a b)
  (cond
    ((and (v-num-p a) (v-num-p b))
     (let ((da (v-num-value a)) (db (v-num-value b)))
       (cond ((< da db) -1) ((> da db) 1) (t 0))))
    ((and (v-string-p a) (v-string-p b))
     (let ((sa (v-string-value a)) (sb (v-string-value b)))
       (cond ((string< sa sb) -1) ((string> sa sb) 1) (t 0))))
    (t (error "CMP type error: ~a vs ~a" (v-type-name a) (v-type-name b)))))

;;; ═══════════════════════════════════════════════════════════════
;;; Function calling
;;; ═══════════════════════════════════════════════════════════════

(defun vm-call-function (vm fn args)
  "Call a Valoric function (closure or native)"
  (cond
    ((v-closure-p fn)
     (vm-call-closure vm fn args))
    ((v-native-p fn)
     (let ((expected (v-native-arity fn)))
       (when (and (>= expected 0) (/= (length args) expected))
         (error "~a: expected ~a args, got ~a" (v-native-name fn) expected (length args))))
     (funcall (v-native-fn fn) args vm))
    (t (error "Not a function: ~a" (v-to-string fn)))))

(defun vm-call-closure (vm closure args)
  "Execute a closure by building a new stack frame"
  (let* ((code (v-closure-code closure))
         (captured (v-closure-captured closure))
         (bytecode (code-bytecode code))
         (constants (code-constants code))
         (stack-size (code-stack-size code)))
    ;; Save state
    (push (make-call-frame :return-addr (vm-pc vm)
                           :stack-base (- (vm-sp vm) (length args)))
          (vm-call-stack vm))

    ;; Push captured environment
    (dolist (c captured)
      (vm-push vm c))

    ;; Push args
    (dolist (a args)
      (vm-push vm a))

    ;; Pad locals
    (let ((local-count (code-locals code)))
      (dotimes (i (- local-count (length args) (length captured)))
        (vm-push vm *v-nil*)))

    ;; Execute
    (let ((saved-code (vm-code vm))
          (saved-constants (vm-constants vm))
          (saved-pc (vm-pc vm)))
      (setf (vm-code vm) bytecode)
      (setf (vm-constants vm) constants)
      (setf (vm-pc vm) 0)

      (let ((result (vm-run-loop vm)))
        ;; Restore state
        (setf (vm-code vm) saved-code)
        (setf (vm-constants vm) saved-constants)
        (setf (vm-pc vm) saved-pc)

        ;; Restore stack
        (let ((frame (pop (vm-call-stack vm))))
          (vm-shrink-stack vm (call-frame-stack-base frame))
          (setf (vm-pc vm) (call-frame-return-addr frame)))

        result))))

;;; ═══════════════════════════════════════════════════════════════
;;; Main execution
;;; ═══════════════════════════════════════════════════════════════

(defmethod vm-execute ((vm vm) code)
  "Execute a code object on the VM"
  (setf (vm-code vm) (code-bytecode code))
  (setf (vm-constants vm) (code-constants code))
  (setf (vm-pc vm) 0)
  (setf (vm-running vm) t)
  (setf (vm-instr-count vm) 0)
  (setf (vm-stack vm) (make-array (code-stack-size code) :initial-element nil))
  (setf (vm-sp vm) 0)
  (setf (vm-call-stack vm) nil)

  (vm-init-builtins vm)

  (let ((result (vm-run-loop vm)))
    (setf (vm-running vm) nil)
    result))

(defun vm-run-loop (vm)
  "The main execution loop — runs until HALT or RET to top level"
  (let ((ops (vm-code vm))
        (len (length (vm-code vm))))
    (loop while (and (< (vm-pc vm) len) (vm-running vm))
          do (when (vm-trace vm)
               (format t "  [~a] ~a sp=~a~%" (vm-pc vm) (aref ops (vm-pc vm)) (vm-sp vm)))
             (let ((op (aref ops (vm-pc vm))))
               (incf (vm-instr-count vm))
               (vm-exec-op vm op))
          finally (return
                    (if (> (vm-sp vm) 0)
                        (vm-pop vm)
                        *v-nil*)))))

(defun vm-exec-op (vm op)
  "Execute a single opcode"
  (case (op-type op)
    ;; ── NOP / HALT ──
    (:nop (incf (vm-pc vm)))

    (:halt
     (vm-pop vm)
     (setf (vm-running vm) nil))

    ;; ── Stack ops ──
    (:push-const
     (vm-push vm (nth (op-arg1 op) (vm-constants vm)))
     (incf (vm-pc vm)))

    (:push-reg
     (vm-push vm (aref (vm-registers vm) (op-arg1 op)))
     (incf (vm-pc vm)))

    (:pop-reg
     (setf (aref (vm-registers vm) (op-arg1 op)) (vm-pop vm))
     (incf (vm-pc vm)))

    (:mov-reg
     (setf (aref (vm-registers vm) (op-arg1 op))
           (aref (vm-registers vm) (op-arg2 op)))
     (incf (vm-pc vm)))

    (:dup
     (vm-push vm (vm-peek vm))
     (incf (vm-pc vm)))

    (:swap
     (let ((a (vm-pop vm))
           (b (vm-pop vm)))
       (vm-push vm a)
       (vm-push vm b))
     (incf (vm-pc vm)))

    (:drop
     (vm-pop vm)
     (incf (vm-pc vm)))

    (:pick
     (let ((idx (- (vm-sp vm) 1 (op-arg1 op))))
       (when (< idx 0) (error "PICK out of bounds"))
       (vm-push vm (vm-stack-ref vm idx)))
     (incf (vm-pc vm)))

    (:rot
     (let ((a (vm-pop vm))
           (b (vm-pop vm))
           (c (vm-pop vm)))
       (vm-push vm b)
       (vm-push vm a)
       (vm-push vm c))
     (incf (vm-pc vm)))

    ;; ── Arithmetic ──
    (:add
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (vm-push vm (vm-add-values a b)))
     (incf (vm-pc vm)))

    (:sub
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (vm-push vm (vm-sub-values a b)))
     (incf (vm-pc vm)))

    (:mul
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (vm-push vm (vm-mul-values a b)))
     (incf (vm-pc vm)))

    (:div
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (vm-push vm (vm-div-values a b)))
     (incf (vm-pc vm)))

    (:mod
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (vm-push vm (vm-mod-values a b)))
     (incf (vm-pc vm)))

    (:neg
     (let ((a (vm-pop vm)))
       (if (v-num-p a)
           (vm-push vm (make-v-num (- (v-num-value a))))
           (error "NEG requires number")))
     (incf (vm-pc vm)))

    (:inc
     (let ((a (vm-pop vm)))
       (if (v-num-p a)
           (vm-push vm (make-v-num (+ (v-num-value a) 1.0d0)))
           (error "INC requires number")))
     (incf (vm-pc vm)))

    (:dec
     (let ((a (vm-pop vm)))
       (if (v-num-p a)
           (vm-push vm (make-v-num (- (v-num-value a) 1.0d0)))
           (error "DEC requires number")))
     (incf (vm-pc vm)))

    ;; ── Bitwise ──
    (:and
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (cond
         ((and (v-num-p a) (v-num-p b))
          (vm-push vm (make-v-num (logand (floor (v-num-value a))
                                           (floor (v-num-value b))))))
         ((and (v-bool-p a) (v-bool-p b))
          (vm-push vm (make-v-bool (and (v-bool-value a) (v-bool-value b)))))
         (t (error "AND type error"))))
     (incf (vm-pc vm)))

    (:or
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (cond
         ((and (v-num-p a) (v-num-p b))
          (vm-push vm (make-v-num (logior (floor (v-num-value a))
                                           (floor (v-num-value b))))))
         ((and (v-bool-p a) (v-bool-p b))
          (vm-push vm (make-v-bool (or (v-bool-value a) (v-bool-value b)))))
         (t (error "OR type error"))))
     (incf (vm-pc vm)))

    (:xor
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (cond
         ((and (v-num-p a) (v-num-p b))
          (vm-push vm (make-v-num (logxor (floor (v-num-value a))
                                           (floor (v-num-value b))))))
         ((and (v-bool-p a) (v-bool-p b))
          (vm-push vm (make-v-bool (not (eq (v-bool-value a) (v-bool-value b))))))
         (t (error "XOR type error"))))
     (incf (vm-pc vm)))

    (:not
     (let ((a (vm-pop vm)))
       (cond
         ((v-num-p a)
          (vm-push vm (make-v-num (lognot (floor (v-num-value a))))))
         ((v-bool-p a)
          (vm-push vm (make-v-bool (not (v-bool-value a)))))
         (t (error "NOT type error"))))
     (incf (vm-pc vm)))

    (:shl
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (if (and (v-num-p a) (v-num-p b))
           (vm-push vm (make-v-num (ash (floor (v-num-value a))
                                         (floor (v-num-value b)))))
           (error "SHL requires ints")))
     (incf (vm-pc vm)))

    (:shr
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (if (and (v-num-p a) (v-num-p b))
           (vm-push vm (make-v-num (ash (floor (v-num-value a))
                                         (- (floor (v-num-value b))))))
           (error "SHR requires ints")))
     (incf (vm-pc vm)))

    (:asr
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (if (and (v-num-p a) (v-num-p b))
           (vm-push vm (make-v-num (ash (floor (v-num-value a))
                                         (- (floor (v-num-value b))))))
           (error "ASR requires ints")))
     (incf (vm-pc vm)))

    ;; ── Comparison ──
    (:cmp
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (let ((c (vm-compare-values a b)))
         (setf (vm-flag-z vm) (= c 0))
         (setf (vm-flag-n vm) (< c 0))
         (setf (vm-flag-c vm) nil)
         (setf (vm-flag-v vm) nil)
         (vm-push vm (make-v-num c))))
     (incf (vm-pc vm)))

    (:cmn
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (let ((c (vm-compare-values a *v-nil*)))
         (setf (vm-flag-z vm) (= c 0))
         (setf (vm-flag-n vm) (< c 0))))
     (incf (vm-pc vm)))

    (:tst
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (when (and (v-num-p a) (v-num-p b))
         (let ((r (logand (floor (v-num-value a))
                          (floor (v-num-value b)))))
           (setf (vm-flag-z vm) (= r 0))
           (setf (vm-flag-n vm) (< r 0)))))
     (incf (vm-pc vm)))

    ;; ── Branches ──
    (:jmp
     (setf (vm-pc vm) (op-arg1 op)))

    (:jeq
     (let ((v (vm-pop vm)))
       (setf (vm-pc vm)
             (if (and (vm-flag-z vm) (v-truthyp v))
                 (op-arg1 op)
                 (1+ (vm-pc vm))))))

    (:jne
     (let ((v (vm-pop vm)))
       (setf (vm-pc vm)
             (if (and (not (vm-flag-z vm)) (v-truthyp v))
                 (op-arg1 op)
                 (1+ (vm-pc vm))))))

    (:jlt
     (setf (vm-pc vm)
           (if (vm-flag-n vm)
               (op-arg1 op)
               (1+ (vm-pc vm)))))

    (:jgt
     (setf (vm-pc vm)
           (if (and (not (vm-flag-z vm)) (not (vm-flag-n vm)))
               (op-arg1 op)
               (1+ (vm-pc vm)))))

    (:jle
     (setf (vm-pc vm)
           (if (or (vm-flag-z vm) (vm-flag-n vm))
               (op-arg1 op)
               (1+ (vm-pc vm)))))

    (:jge
     (setf (vm-pc vm)
           (if (not (vm-flag-n vm))
               (op-arg1 op)
               (1+ (vm-pc vm)))))

    (:jz
     (let ((v (vm-pop vm)))
       (setf (vm-pc vm)
             (if (not (v-truthyp v))
                 (op-arg1 op)
                 (1+ (vm-pc vm))))))

    (:jnz
     (let ((v (vm-pop vm)))
       (setf (vm-pc vm)
             (if (v-truthyp v)
                 (op-arg1 op)
                 (1+ (vm-pc vm))))))

    ;; ── Calls ──
    (:call
     (let* ((target (op-arg1 op))
            (arity (op-arg2 op))
            (fn (vm-pop vm))
            (args (loop repeat arity
                        for i from 0
                        collect (vm-stack-ref vm (- (vm-sp vm) arity i)))))
       ;; Push call frame
       (push (make-call-frame :return-addr (1+ (vm-pc vm))
                              :stack-base (- (vm-sp vm) arity))
             (vm-call-stack vm))
       (vm-shrink-stack vm (- (vm-sp vm) arity))
       ;; Set up args on stack
       (dolist (a args)
         (vm-push vm a))
       (setf (vm-pc vm) target)))

    (:tail-call
     (let* ((target (op-arg1 op))
            (arity (op-arg2 op))
            (fn (vm-pop vm))
            (args (loop repeat arity
                        for i from 0
                        collect (vm-stack-ref vm (- (vm-sp vm) arity i)))))
       (let ((base (if (vm-call-stack vm)
                       (call-frame-stack-base (first (vm-call-stack vm)))
                       0)))
         (vm-shrink-stack vm base)
         (dolist (a args)
           (vm-push vm a)))
       (setf (vm-pc vm) target)))

    (:ret
     (if (null (vm-call-stack vm))
         (let ((result (vm-pop vm)))
           (setf (vm-running vm) nil)
           result)
         (let* ((frame (pop (vm-call-stack vm)))
                (result (vm-pop vm)))
           (vm-shrink-stack vm (call-frame-stack-base frame))
           (vm-push vm result)
           (setf (vm-pc vm) (call-frame-return-addr frame)))))

    (:call-closure
     (let* ((arity (op-arg1 op))
            (fn (vm-pop vm))
            (args (loop repeat arity collect (vm-pop vm))))
       (setf args (reverse args))
       (vm-push vm (vm-call-function vm fn args)))
     (incf (vm-pc vm)))

    (:make-closure
     (let* ((captured-list (vm-pop vm))
            (vcode (vm-pop vm)))
       (if (v-compiled-p vcode)
           (vm-push vm
                    (make-v-closure (v-compiled-code vcode)
                                    (if (v-list-p captured-list)
                                        (v-list-items captured-list)
                                        nil)
                                    "closure"))
           (error "MAKE_CLOSURE requires VCode + list")))
     (incf (vm-pc vm)))

    ;; ── Memory ──
    (:mem-load
     (vm-push vm (aref (vm-memory vm) (op-arg1 op)))
     (incf (vm-pc vm)))

    (:mem-store
     (setf (aref (vm-memory vm) (op-arg1 op)) (vm-pop vm))
     (incf (vm-pc vm)))

    (:stack-local
     (vm-push vm (vm-stack-ref vm (op-arg1 op)))
     (incf (vm-pc vm)))

    (:stack-store
     (vm-stack-set vm (op-arg1 op) (vm-pop vm))
     (incf (vm-pc vm)))

    (:global-load
     (vm-push vm (nth (op-arg1 op) (vm-globals vm)))
     (incf (vm-pc vm)))

    (:global-store
     (let ((idx (op-arg1 op)))
       (loop while (>= idx (length (vm-globals vm)))
             do (setf (vm-globals vm) (append (vm-globals vm) (list *v-nil*))))
       (setf (nth idx (vm-globals vm)) (vm-pop vm)))
     (incf (vm-pc vm)))

    ;; ── Lisp primitives ──
    (:cons
     (let ((cdr-val (vm-pop vm))
           (car-val (vm-pop vm)))
       (vm-push vm (make-v-pair car-val cdr-val)))
     (incf (vm-pc vm)))

    (:car
     (let ((p (vm-pop vm)))
       (cond
         ((v-pair-p p) (vm-push vm (v-pair-car p)))
         ((and (v-list-p p) (v-list-items p))
          (vm-push vm (first (v-list-items p))))
         (t (error "CAR: not a pair"))))
     (incf (vm-pc vm)))

    (:cdr
     (let ((p (vm-pop vm)))
       (cond
         ((v-pair-p p) (vm-push vm (v-pair-cdr p)))
         ((and (v-list-p p) (v-list-items p))
          (vm-push vm (make-v-list (rest (v-list-items p)))))
         (t (error "CDR: not a pair"))))
     (incf (vm-pc vm)))

    (:list
     (let ((n (op-arg1 op)))
       (let ((items (loop repeat n collect (vm-pop vm))))
         (vm-push vm (make-v-list (reverse items)))))
     (incf (vm-pc vm)))

    (:append
     (let ((b (vm-pop vm))
           (a (vm-pop vm)))
       (let ((result nil))
         (if (v-list-p a)
             (setf result (copy-list (v-list-items a)))
             (push a result))
         (if (v-list-p b)
             (setf result (append result (v-list-items b)))
             (push b result))
         (vm-push vm (make-v-list result))))
     (incf (vm-pc vm)))

    (:length
     (let ((v (vm-pop vm)))
       (cond
         ((v-list-p v) (vm-push vm (make-v-num (length (v-list-items v)))))
         ((v-pair-p v) (vm-push vm (make-v-num (vm-list-length v))))
         ((v-string-p v) (vm-push vm (make-v-num (length (v-string-value v)))))
         (t (vm-push vm (make-v-num 0)))))
     (incf (vm-pc vm)))

    ;; ── Type predicates ──
    (:is-nil
     (vm-push vm (make-v-bool (v-nil-p (vm-pop vm))))
     (incf (vm-pc vm)))

    (:is-list
     (let ((v (vm-pop vm)))
       (vm-push vm (make-v-bool (or (v-list-p v) (v-pair-p v)))))
     (incf (vm-pc vm)))

    (:is-int
     (vm-push vm (make-v-bool (v-num-p (vm-pop vm))))
     (incf (vm-pc vm)))

    (:is-float
     (vm-push vm (make-v-bool (v-num-p (vm-pop vm))))
     (incf (vm-pc vm)))

    (:is-string
     (vm-push vm (make-v-bool (v-string-p (vm-pop vm))))
     (incf (vm-pc vm)))

    (:is-closure
     (let ((v (vm-pop vm)))
       (vm-push vm (make-v-bool (or (v-closure-p v) (v-native-p v)))))
     (incf (vm-pc vm)))

    (:type-of
     (vm-push vm (make-v-string (v-type-name (vm-pop vm))))
     (incf (vm-pc vm)))

    ;; ── I/O ──
    (:print
     (let ((v (vm-pop vm)))
       (format t "~a~%" (v-to-string v))
       (vm-push vm *v-nil*))
     (incf (vm-pc vm)))

    (:print-raw
     (let ((v (vm-pop vm)))
       (format t "~a" (v-to-string v))
       (vm-push vm *v-nil*))
     (incf (vm-pc vm)))

    (:inspect
     (let ((v (vm-pop vm)))
       (format t "~a : ~a~%" (v-to-string v) (v-type-name v))
       (vm-push vm v))
     (incf (vm-pc vm)))

    (:read-line
     (vm-push vm (make-v-string (read-line)))
     (incf (vm-pc vm)))

    ;; ── Default ──
    (otherwise
     (error "Unknown opcode: ~a at pc=~a" (op-type op) (vm-pc vm)))))

(defun vm-list-length (v)
  (let ((count 0)
        (cur v))
    (loop
      (cond
        ((v-pair-p cur)
         (incf count)
         (setf cur (v-pair-cdr cur)))
        ((v-list-p cur)
         (return (+ count (length (v-list-items cur)))))
        ((v-nil-p cur)
         (return count))
        (t (return count))))))
