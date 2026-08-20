;;;; lexer.lisp — Tokenizer for Valoric source
;;;;

(in-package #:valoric)

;;; ═══════════════════════════════════════════════════════════════
;;; Token types
;;; ═══════════════════════════════════════════════════════════════

(deftype token () (cons symbol (cons integer (cons integer null))))

(defun make-tok (type value line col)
  (list type value line col))

(defun tok-type (tok) (first tok))
(defun tok-value (tok) (second tok))
(defun tok-line (tok) (third tok))
(defun tok-col (tok) (fourth tok))

;;; ═══════════════════════════════════════════════════════════════
;;; Character classification
;;; ═══════════════════════════════════════════════════════════════

(defun whitespace-p (c)
  (and c (member c '(#\Space #\Tab #\Linefeed #\Return))))

(defun ident-char-p (c)
  (and c
       (or (alphanumericp c)
           (member c '(#\+ #\- #\* #\/ #\< #\> #\= #\! #\? #\_ #\. #\: #\@ #\$ #\% #\^ #\& #\~ #\|)))))

(defun digit-p (c)
  (and c (digit-char-p c)))

;;; ═══════════════════════════════════════════════════════════════
;;; Lexer state
;;; ═══════════════════════════════════════════════════════════════

(defstruct lexer
  (source "" :type string)
  (pos 0 :type fixnum)
  (line 1 :type fixnum)
  (col 1 :type fixnum)
  (tokens nil :type list))

(defun lexer-peek (lex)
  (if (< (lexer-pos lex) (length (lexer-source lex)))
      (char (lexer-source lex) (lexer-pos lex))
      nil))

(defun lexer-advance (lex)
  (let ((c (lexer-peek lex)))
    (when c
      (if (char= c #\Linefeed)
          (progn (incf (lexer-line lex)) (setf (lexer-col lex) 1))
          (incf (lexer-col lex)))
      (incf (lexer-pos lex)))
    c))

(defun lexer-skip-whitespace (lex)
  (loop
    (let ((c (lexer-peek lex)))
      (cond
        ((null c) (return))
        ((whitespace-p c) (lexer-advance lex))
        ((char= c #\;)  ; single-line comment
         (loop while (and (lexer-peek lex) (char/= (lexer-peek lex) #\Linefeed))
               do (lexer-advance lex)))
        (t (return))))))

(defun lexer-read-string (lex)
  (let ((start-line (lexer-line lex))
        (start-col (lexer-col lex)))
    (lexer-advance lex)  ; skip opening "
    (let ((chars nil))
      (loop
        (let ((c (lexer-peek lex)))
          (cond
            ((null c) (return))
            ((char= c #\") (lexer-advance lex) (return))
            ((char= c #\\)
             (lexer-advance lex)
             (let ((esc (lexer-peek lex)))
               (case esc
                 (#\n (push #\Linefeed chars))
                 (#\t (push #\Tab chars))
                 (#\r (push #\Return chars))
                 (#\\ (push #\\ chars))
                 (#\" (push #\" chars))
                 (otherwise
                  (when esc
                    (push (code-char (digit-char-p esc 16)) chars))))
               (when esc (lexer-advance lex))))
            (t (push c chars) (lexer-advance lex)))))
      (make-tok :string (coerce (nreverse chars) 'string) start-line start-col))))

(defun lexer-read-number (lex)
  (let ((start-line (lexer-line lex))
        (start-col (lexer-col lex))
        (chars nil)
        (is-float nil))
    ;; Handle leading minus
    (when (char= (lexer-peek lex) #\-)
      (push #\- chars)
      (lexer-advance lex))
    ;; Read digits and at most one decimal point
    (loop
      (let ((c (lexer-peek lex)))
        (cond
          ((null c) (return))
          ((digit-p c) (push c chars) (lexer-advance lex))
          ((and (char= c #\.) (not is-float))
           (setf is-float t)
           (push c chars)
           (lexer-advance lex))
          (t (return)))))
    ;; Check if lone "-"
    (when (and (= (length chars) 1) (char= (first chars) #\-))
      ;; Back up and return as ident
      (decf (lexer-pos lex))
      (decf (lexer-col lex))
      (return-from lexer-read-number
        (make-tok :ident "-" start-line start-col)))
    (let ((str (coerce (nreverse chars) 'string)))
      (if is-float
          (make-tok :float str start-line start-col)
          (make-tok :int str start-line start-col)))))

(defun lexer-read-ident (lex)
  (let ((start-line (lexer-line lex))
        (start-col (lexer-col lex))
        (chars nil))
    (loop
      (let ((c (lexer-peek lex)))
        (if (and c (ident-char-p c))
            (progn (push c chars) (lexer-advance lex))
            (return))))
    (let ((str (coerce (nreverse chars) 'string)))
      (cond
        ((string= str "true") (make-tok :bool "true" start-line start-col))
        ((string= str "false") (make-tok :bool "false" start-line start-col))
        ((string= str "nil") (make-tok :nil nil start-line start-col))
        (t (make-tok :ident str start-line start-col))))))

(defun tokenize (source)
  "Tokenize a Valoric source string into a token list"
  (let ((lex (make-lexer :source source)))
    (loop
      (lexer-skip-whitespace lex)
      (when (>= (lexer-pos lex) (length (lexer-source lex)))
        (push (make-tok :eof nil (lexer-line lex) (lexer-col lex)) (lexer-tokens lex))
        (return))
      (let ((c (lexer-peek lex)))
        (cond
          ((char= c #\() (lexer-advance lex)
           (push (make-tok :paren-open nil (lexer-line lex) (lexer-col lex)) (lexer-tokens lex)))
          ((char= c #\)) (lexer-advance lex)
           (push (make-tok :paren-close nil (lexer-line lex) (lexer-col lex)) (lexer-tokens lex)))
          ((char= c #\') (lexer-advance lex)
           (push (make-tok :quote nil (lexer-line lex) (lexer-col lex)) (lexer-tokens lex)))
          ((char= c #\") (push (lexer-read-string lex) (lexer-tokens lex)))
          ((digit-p c) (push (lexer-read-number lex) (lexer-tokens lex)))
          ((and (char= c #\-) (< (1+ (lexer-pos lex)) (length (lexer-source lex)))
                (digit-p (char (lexer-source lex) (1+ (lexer-pos lex)))))
           (push (lexer-read-number lex) (lexer-tokens lex)))
          ((ident-char-p c) (push (lexer-read-ident lex) (lexer-tokens lex)))
          (t (lexer-advance lex)))))  ; skip unknown chars
    (nreverse (lexer-tokens lex))))
