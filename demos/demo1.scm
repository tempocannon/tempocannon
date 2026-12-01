;;
;; tempocannon
;;
;; Study No. 1
;;
(define double
  (node-make 'double
             (lambda (inputs prev first? tick)
               (list (* 2 (car inputs)))
               )
             #:in-ports '(n)
             #:out-ports '(doubled)
             ))

(define stamp
  (node-make 'stamp
             (lambda (inputs prev first? tick)
               (list (+ (car inputs) tick))
               )
             #:in-ports '(n)
             #:out-ports '(stamped) )
  )

(define (print-output)
  (hash-for-each (lambda (key value)
		   (format #t "~s => ~s~%" key value))
		 output))

 (define NOW (NOW-make '(n) '((n . 3))))
 (define output (step-node double NOW 0))
 (print-output)
;; doubled => 6
;; n => 3
(define NOW (NOW-make '(n) '((n . 3))))
(define output (step-node double NOW 666))
 (print-output)
;; doubled => 6
;; n => 3

 (define NOW (NOW-make '(n) '((n . 3))))
 (define output (step-node stamp NOW 0))
 (print-output)
;; n => 3
;; stamped => 3
 (define output (step-node stamp NOW 1))
 (print-output)
;; n => 3
;; stamped => 4


