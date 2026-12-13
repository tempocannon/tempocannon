;;
;; tempocannon
;;
;; Study No. 2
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
             #:in-ports '(doubled)
             #:out-ports '(stamped) )
  )

(define (print-output)
  (for-each (lambda (kv)
		   (format #t "~s => ~s~%" (car kv) (cdr kv)))
		 output))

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
