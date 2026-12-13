;;;
;;;   ~|~ [- |\/| |^ () ( /\ |\| |\| () |\|
;;;
;;;  tempocannon
;;;  copyright (C) 2026 j.bonthron;
;;;
;;;  Study No. 3
;;;

(define counter
  (node-make 'counter
             (lambda (inputs prev first? tick)
               (list (if first? 0 (+ (get-previous prev 'OUT 'n) 1))))
             #:in-ports '()
	     #:out-ports '(n)))

(define count-net
  (network-make 'count-net
		#:in-ports '()
		#:out-ports '(n)
		#:nodes (list counter)))


(step-network count-net '())
(step-network count-net '()) 
;; => ((n . 0))
;; => ((n . 1))


(define delay
  (node-make 'delay
             (lambda (inputs prev first? tick)
               (list (if first? 0 (get-previous prev 'IN 'x))))
             #:in-ports '(x)
	     #:out-ports '(y)))

(define delay-net
  (network-make 'delay-net
		#:in-ports '(x)
		#:out-ports '(y)
		#:nodes (list delay)))


(step-network delay-net '((x . 5)))
(step-network delay-net '((x . 7)))
;; => ((y . 0))
;; => ((y . 5)) 


