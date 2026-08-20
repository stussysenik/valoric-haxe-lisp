;;;; repl.lisp — Interactive REPL and source execution for Valoric
;;;;

(in-package #:valoric)

;;; ═══════════════════════════════════════════════════════════════
;;; Execute source code
;;; ═══════════════════════════════════════════════════════════════

(defun execute-source (source &key (trace nil) (optimize-bc t))
  "Execute a Valoric source string, return the result value"
  (let* ((ast (parse-source source))
         (code (compile-program ast))
         (vm (make-vm :trace trace)))
    (when optimize-bc
      (setf (code-bytecode code)
            (optimize-bc (code-bytecode code) :trace trace)))
    (when trace
      (format t "~&;; Bytecode (~a ops):~%" (length (code-bytecode code)))
      (dotimes (i (length (code-bytecode code)))
        (format t "  ~4d | ~a~%" i (aref (code-bytecode code) i))))
    (vm-execute vm code)))

(defun run-source (source &key (trace nil) (optimize-bc t))
  "Execute source and print the result"
  (let ((result (execute-source source :trace trace :optimize-bc optimize-bc)))
    (when (and result (not (v-void-p result)) (not (v-nil-p result)))
      (format t "~a~%" (v-to-string result)))
    result))

(defun run-file (filename &key (trace nil) (optimize-bc t))
  "Execute a .val file"
  (format t "Loading: ~a~%" filename)
  (let ((source (read-file-string filename)))
    (run-source source :trace trace :optimize-bc optimize-bc)))

(defun read-file-string (filename)
  "Read an entire file into a string"
  (with-open-file (s filename :direction :input)
    (let ((seq (make-array (file-length s) :element-type 'character)))
      (read-sequence seq s)
      seq)))

;;; ═══════════════════════════════════════════════════════════════
;;; REPL
;;; ═══════════════════════════════════════════════════════════════

(defvar *repl-vm* nil "Persistent VM across REPL evaluations")
(defvar *repl-trace* nil)
(defvar *repl-optimize-bc* t)

(defun ensure-repl-vm ()
  (unless *repl-vm*
    (setf *repl-vm* (make-vm :trace *repl-trace*)))
  *repl-vm*)

(defun run-repl ()
  "Start the interactive Valoric REPL"
  (format t "╔══════════════════════════════════════╗~%")
  (format t "║  Valoric Lisp — RISC Bytecode VM     ║~%")
  (format t "║  :help for commands, :quit to exit   ║~%")
  (format t "╚══════════════════════════════════════╝~%")
  (terpri)

  (setf *repl-vm* (make-vm))
  (vm-init-builtins *repl-vm*)

  (loop
    (format t "λ> ")
    (force-output)
    (let ((line (read-line)))
      (when (or (null line)
                (string= line ":quit")
                (string= line ":q"))
        (format t "Goodbye!~%")
        (return))
      (cond
        ((string= line ":help")
         (format t "Commands:~%")
         (format t "  :help    Show this help~%")
         (format t "  :trace   Toggle execution trace~%")
         (format t "  :opt     Toggle optimizer~%")
         (format t "  :reset   Reset VM state~%")
         (format t "  :quit    Exit REPL~%")
         (terpri)
         (format t "Syntax:~%")
         (format t "  (def f (lambda (x) (+ x 1)))~%")
         (format t "  (if (< x 10) (f x) x)~%")
         (format t "  (let ((a 1) (b 2)) (+ a b))~%")
         (terpri))

        ((string= line ":trace")
         (setf *repl-trace* (not *repl-trace*))
         (format t "Trace: ~a~%" (if *repl-trace* "on" "off")))

        ((string= line ":opt")
         (setf *repl-optimize-bc* (not *repl-optimize-bc*))
         (format t "Optimize: ~a~%" (if *repl-optimize-bc* "on" "off")))

        ((string= line ":reset")
         (setf *repl-vm* (make-vm))
         (vm-init-builtins *repl-vm*)
         (format t "VM reset.~%"))

        ((string= line "") nil)

        (t
         (handler-case
             (let* ((ast (parse-source line))
                    (code (compile-program ast)))
               (when *repl-optimize-bc*
                 (setf (code-bytecode code)
                       (optimize-bc (code-bytecode code))))
               (let ((vm (ensure-repl-vm)))
                 (setf (vm-trace vm) *repl-trace*)
                 (let ((result (vm-execute vm code)))
                   (when (and result (not (v-void-p result)) (not (v-nil-p result)))
                     (format t "~a~%" (v-to-string result))))))
           (error (e)
             (format t "Error: ~a~%" e)))))))

;;; ═══════════════════════════════════════════════════════════════
;;; Demo
;;; ═══════════════════════════════════════════════════════════════

(defun run-demo ()
  "Run a demonstration of Valoric capabilities"
  (format t "═══ Valoric Demo ═══~%~%")
  (let ((demos '(("Basic arithmetic" "(+ 1 2)")
                 ("Nested arithmetic" "(* (+ 1 2) (- 10 3))")
                 ("Let binding" "(let ((x 10) (y 20)) (+ x y))")
                 ("Lambda application" "((lambda (x) (* x x)) 7)")
                 ("Factorial"
                  "(def fact (lambda (n)
                    (if (<= n 1)
                        1
                        (* n (fact (- n 1))))))
                  (fact 10)"))))
    (dolist (demo demos)
      (format t "── ~a ──~%" (first demo))
      (format t "Code: ~a~%" (second demo))
      (handler-case
          (run-source (second demo))
        (error (e)
          (format t "Error: ~a~%" e)))
      (terpri))))

;;; ═══════════════════════════════════════════════════════════════
;;; Utility
;;; ═══════════════════════════════════════════════════════════════

(defun println (v)
  "Print a value with newline"
  (format t "~a~%" (v-to-string v)))
