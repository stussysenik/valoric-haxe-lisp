;;;; values.lisp — Runtime value types for the Valoric VM

(in-package #:valoric)

;;; ═══════════════════════════════════════════════════════════════
;;; Value type hierarchy
;;; ═══════════════════════════════════════════════════════════════

(defclass v-num ()
  ((value :initarg :value :reader v-num-value :type double-float)))

(defclass v-bool ()
  ((value :initarg :value :reader v-bool-value :type boolean)))

(defclass v-string ()
  ((value :initarg :value :reader v-string-value :type string)))

(defclass v-nil () ())

(defclass v-pair ()
  ((car :initarg :car :reader v-pair-car)
   (cdr :initarg :cdr :reader v-pair-cdr)))

(defclass v-list ()
  ((items :initarg :items :reader v-list-items :type list)))

(defclass v-symbol ()
  ((name :initarg :name :reader v-symbol-name :type string)))

(defclass v-compiled ()
  ((fn-code :initarg :fn-code :reader v-compiled-code)))

(defclass v-closure ()
  ((code :initarg :code :reader v-closure-code)
   (captured :initarg :captured :reader v-closure-captured :type list)
   (name :initarg :name :reader v-closure-name :type string)))

(defclass v-native ()
  ((fn :initarg :fn :reader v-native-fn)
   (name :initarg :name :reader v-native-name :type string)
   (arity :initarg :arity :reader v-native-arity :type fixnum)))

(defclass v-void () ())

;;; ═══════════════════════════════════════════════════════════════
;;; Convenience constructors
;;; ═══════════════════════════════════════════════════════════════

(defun make-v-num (n) (make-instance 'v-num :value (coerce n 'double-float)))
(defun make-v-bool (b) (make-instance 'v-bool :value b))
(defun make-v-string (s) (make-instance 'v-string :value s))
(defun make-v-pair (car cdr) (make-instance 'v-pair :car car :cdr cdr))
(defun make-v-list (items) (make-instance 'v-list :items items))
(defun make-v-symbol (name) (make-instance 'v-symbol :name name))
(defun make-v-compiled (fn-code) (make-instance 'v-compiled :fn-code fn-code))
(defun make-v-closure (code captured name)
  (make-instance 'v-closure :code code :captured captured :name name))
(defun make-v-native (fn name arity)
  (make-instance 'v-native :fn fn :name name :arity arity))

;;; Singletons
(defparameter *v-nil* (make-instance 'v-nil))
(defparameter *v-void* (make-instance 'v-void))

;;; ═══════════════════════════════════════════════════════════════
;;; Type predicates
;;; ═══════════════════════════════════════════════════════════════

(defun v-num-p (v) (typep v 'v-num))
(defun v-bool-p (v) (typep v 'v-bool))
(defun v-string-p (v) (typep v 'v-string))
(defun v-nil-p (v) (typep v 'v-nil))
(defun v-pair-p (v) (typep v 'v-pair))
(defun v-list-p (v) (typep v 'v-list))
(defun v-symbol-p (v) (typep v 'v-symbol))
(defun v-compiled-p (v) (typep v 'v-compiled))
(defun v-closure-p (v) (typep v 'v-closure))
(defun v-native-p (v) (typep v 'v-native))
(defun v-void-p (v) (typep v 'v-void))

;;; ═══════════════════════════════════════════════════════════════
;;; Code object — compiled function
;;; ═══════════════════════════════════════════════════════════════

(defclass code ()
  ((name :initarg :name :reader code-name :type string)
   (params :initarg :params :reader code-params :type list)
   (locals :initarg :locals :reader code-locals :type fixnum)
   (bytecode :initarg :bytecode :reader code-bytecode :type (vector fixnum))
   (constants :initarg :constants :reader code-constants :type list)
   (stack-size :initarg :stack-size :reader code-stack-size :type fixnum)))

(defun make-fn-code (&key name params locals bytecode constants (stack-size 64))
  "Create a code object for a compiled Valoric function"
  (make-instance 'code
    :name (or name "anon")
    :params (or params ())
    :locals (or locals 0)
    :bytecode (coerce (or bytecode #()) '(vector fixnum))
    :constants (or constants ())
    :stack-size (or stack-size 64)))

;;; ═══════════════════════════════════════════════════════════════
;;; Display and equality
;;; ═══════════════════════════════════════════════════════════════

(defgeneric v-to-string (v)
  (:documentation "Render a Valoric value as a string"))

(defmethod v-to-string ((v v-num))
  (let ((n (v-num-value v)))
    (if (and (= n (floor n)) (<= -1d15 n 1d15))
        (write-to-string (floor n))
        (let ((s (write-to-string n)))
          (if (find #\. s) s (concatenate 'string s ".0"))))))

(defmethod v-to-string ((v v-bool))
  (if (v-bool-value v) "true" "false"))

(defmethod v-to-string ((v v-string))
  (concatenate 'string "\"" (v-string-value v) "\""))

(defmethod v-to-string ((v v-nil)) "nil")

(defmethod v-to-string ((v v-pair))
  (format nil "(~a)" (pair-string (v-pair-car v) (v-pair-cdr v))))

(defmethod v-to-string ((v v-list))
  (format nil "(~{~a~^ ~})" (mapcar #'v-to-string (v-list-items v))))

(defmethod v-to-string ((v v-symbol))
  (v-symbol-name v))

(defmethod v-to-string ((v v-compiled))
  (format nil "#<code:~a>" (code-name (v-compiled-code v))))

(defmethod v-to-string ((v v-closure))
  (format nil "#<closure:~a>" (v-closure-name v)))

(defmethod v-to-string ((v v-native))
  (format nil "#<native:~a>" (v-native-name v)))

(defmethod v-to-string ((v v-void)) "#<void>")

(defun pair-string (car cdr)
  (let ((car-str (v-to-string car)))
    (cond
      ((v-nil-p cdr) car-str)
      ((v-pair-p cdr)
       (format nil "~a ~a" car-str (pair-string (v-pair-car cdr) (v-pair-cdr cdr))))
      ((v-list-p cdr)
       (format nil "~a . ~{~a~^ ~}" car-str (mapcar #'v-to-string (v-list-items cdr))))
      (t (format nil "~a . ~a" car-str (v-to-string cdr))))))

(defgeneric v-type-name (v)
  (:documentation "Return the type name of a value as a string"))

(defmethod v-type-name ((v v-num))
  (if (= (v-num-value v) (floor (v-num-value v))) "int" "float"))
(defmethod v-type-name ((v v-bool)) "bool")
(defmethod v-type-name ((v v-string)) "string")
(defmethod v-type-name ((v v-nil)) "nil")
(defmethod v-type-name ((v v-pair)) "pair")
(defmethod v-type-name ((v v-list)) "list")
(defmethod v-type-name ((v v-symbol)) "symbol")
(defmethod v-type-name ((v v-compiled)) "code")
(defmethod v-type-name ((v v-closure)) "closure")
(defmethod v-type-name ((v v-native)) "native")
(defmethod v-type-name ((v v-void)) "void")

(defun v-truthyp (v)
  "Return true if the value is truthy (only nil and false are falsy)"
  (cond
    ((v-nil-p v) nil)
    ((and (v-bool-p v) (not (v-bool-value v))) nil)
    (t t)))

(defgeneric v-equal (a b)
  (:documentation "Structural equality for Valoric values"))

(defmethod v-equal ((a v-num) (b v-num))
  (= (v-num-value a) (v-num-value b)))

(defmethod v-equal ((a v-bool) (b v-bool))
  (eq (v-bool-value a) (v-bool-value b)))

(defmethod v-equal ((a v-string) (b v-string))
  (string= (v-string-value a) (v-string-value b)))

(defmethod v-equal ((a v-nil) (b v-nil)) t)

(defmethod v-equal ((a v-pair) (b v-pair))
  (and (v-equal (v-pair-car a) (v-pair-car b))
       (v-equal (v-pair-cdr a) (v-pair-cdr b))))

(defmethod v-equal ((a v-list) (b v-list))
  (let ((ai (v-list-items a))
        (bi (v-list-items b)))
    (and (= (length ai) (length bi))
         (every #'v-equal ai bi))))

(defmethod v-equal ((a v-symbol) (b v-symbol))
  (string= (v-symbol-name a) (v-symbol-name b)))

(defmethod v-equal (a b)
  (eq a b))

(defun v-to-float (v)
  (cond
    ((v-num-p v) (v-num-value v))
    ((v-string-p v) (ignore-errors (parse-float-d (v-string-value v))))
    ((v-bool-p v) (if (v-bool-value v) 1.0d0 0.0d0))
    (t 0.0d0)))

(defun parse-float-d (str)
  (let ((n (read-from-string str)))
    (if (numberp n) (coerce n 'double-float) 0.0d0)))

(defun v-compare (a b)
  "Compare two values. Returns -1, 0, or 1."
  (cond
    ((and (v-num-p a) (v-num-p b))
     (let ((da (v-num-value a)) (db (v-num-value b)))
       (cond ((< da db) -1) ((> da db) 1) (t 0))))
    ((and (v-string-p a) (v-string-p b))
     (let ((sa (v-string-value a)) (sb (v-string-value b)))
       (cond ((string< sa sb) -1) ((string> sa sb) 1) (t 0))))
    (t (error "Cannot compare ~a and ~a" (v-type-name a) (v-type-name b)))))
