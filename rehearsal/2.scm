;;;
;;;   ~|~ [- |\/| |^ () ( /\ |\| |\| () |\|
;;;
;;;  tempocannon
;;;  copyright (C) 2026 j.bonthron;
;;;
;;;  Study No. 2
;;;

(define output #f)

(define (print-output)
  (for-each (lambda (o)
	      (format #t "~s => ~s~%" (car o) (cdr o))
	      ) output)
  (format #t "~%")
  )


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
             #:in-ports '(doubled)
             #:out-ports '(stamped) )
  )


(define pipeline-net
  (network-make 'pipeline-net
                #:in-ports '(n)
                #:out-ports '(stamped)
                #:nodes (list double stamp)
                ))


(define fan-out-net
  (network-make 'fan-out-net
                #:in-ports '(n)
                #:out-ports '(doubled stamped)
                #:nodes (list double stamp)
                ))



(define NOW (NOW-make '(n) '((n . 1))))
(define output (step-network pipeline-net '((n . 1))) )
(print-output)
;;stamped => 2


(define NOW (NOW-make '(n) '((n . 1))))
(define output (step-network fan-out-net '((n . 1))) )
(print-output)




