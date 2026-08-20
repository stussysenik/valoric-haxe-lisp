(defun find-balance-issue (filename)
  (let ((open-count 0) (line-num 0))
    (with-open-file (s filename)
      (loop for c = (read-char s nil nil)
            while c
            do (when (char= c #\Newline) 
                 (when (> open-count 5)
                   (format t "Line ~a: depth=~a~%" (1- line-num) open-count))
                 (incf line-num))
               (case c
                 (#\( (incf open-count))
                 (#\) (decf open-count)))))))

(find-balance-issue #p"/Users/s3nik/Desktop/valoric-haxe-lisp/src/native.lisp")
