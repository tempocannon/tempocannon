
(define counter
  (node-make 'counter
             (lambda (inputs prev first? tick)
               (list (if first? 0 (+ (get-previous prev 'OUT 'n) 1))))
             #:in-ports '()
             #:out-ports '(n)))

(define toggle
  (node-make 'toggle
             (lambda (inputs prev first? tick)
               (list (if first? 1 (- 1 (get-previous prev 'OUT 'q)))))
             #:in-ports '()
             #:out-ports '(q)))

(define delay-node
  (node-make 'delay
             (lambda (inputs prev first? tick)
               (list (if first? 0 (get-previous prev 'IN 'x))))
             #:in-ports '(x)
             #:out-ports '(y)))

(define accumulator
  (node-make 'accumulator
             (lambda (inputs prev first? tick)
               (let ((x (first inputs)))
                 (list (if first? x (+ (get-previous prev 'OUT 'sum) x)))))
             #:in-ports '(x)
             #:out-ports '(sum)))

(define double
  (node-make 'double
             (lambda (inputs prev first? tick)
               (list (* 2 (first inputs))))
             #:in-ports '(n)
             #:out-ports '(doubled)))

(define stamp
  (node-make 'stamp
             (lambda (inputs prev first? tick)
               (list (+ (first inputs) tick)))
             #:in-ports '(doubled)
             #:out-ports '(stamped)))

(define running-total
  (node-make 'running-total
             (lambda (inputs prev first? tick)
               (let ((d (first inputs)))
                 (list (if first? d (+ (get-previous prev 'OUT 'total) d)))))
             #:in-ports '(doubled)
             #:out-ports '(total)))

(define re-double
  (node-make 're-double
             (lambda (inputs prev first? tick)
               (list (* 3 (first inputs))))
             #:in-ports '(n)
             #:out-ports '(doubled)))


(define adder
  (node-make 'adder
             (lambda (inputs prev first? tick)
               (list (+ (first inputs) (first (rest inputs)))))
             #:in-ports '(y c)
             #:out-ports '(x)))


;; NETWORKS

(define counter-net
  (network-make 'counter-net
                #:in-ports '()
                #:out-ports '(n)
                #:nodes (list counter)))

(define toggle-net
  (network-make 'toggle-net
                #:in-ports '()
                #:out-ports '(q)
                #:nodes (list toggle)))

(define delay-net
  (network-make 'delay-net
                #:in-ports '(x)
                #:out-ports '(y)
                #:nodes (list delay-node)))

(define accumulator-net
  (network-make 'accumulator-net
                #:in-ports '(x)
                #:out-ports '(sum)
                #:nodes (list accumulator)))

(define pipeline-net
  (network-make 'pipeline-net
                #:in-ports '(n)
                #:out-ports '(stamped)
                #:nodes (list double stamp)))

(define sum-of-doubles-net
  (network-make 'sum-of-doubles-net
                #:in-ports '(n)
                #:out-ports '(total)
                #:nodes (list double running-total)))

(define twin-net
  (network-make 'twin-net
                #:in-ports '(xa xb) #:out-ports '(sa sb)
                #:nodes (list (subnet 'a accumulator-net #:in-ports '(xa) #:out-ports '(sa))
                              (subnet 'b accumulator-net #:in-ports '(xb) #:out-ports '(sb)))))


(step-network counter-net '())             ;; => ((n . 0))
(step-network counter-net '())             ;; => ((n . 1))
(step-network toggle-net '())              ;; => ((q . 1))
(step-network toggle-net '())              ;; => ((q . 0))
(step-network delay-net '((x . 5)))        ;; => ((y . 0))
(step-network delay-net '((x . 7)))        ;; => ((y . 5))   ;; last instant's INPUT
(step-network accumulator-net '((x . 10))) ;; => ((sum . 10))
(step-network accumulator-net '((x . 3)))  ;; => ((sum . 13))
(step-network pipeline-net '((n . 4)))     ;; => ((stamped . 8))   ;; 2n + tick, tick 0
(step-network pipeline-net '((n . 4)))     ;; => ((stamped . 9))
(step-network sum-of-doubles-net '((n . 3))) ;; => ((total . 6))
(step-network sum-of-doubles-net '((n . 3))) ;; => ((total . 12))
(step-network twin-net '((xa . 1) (xb . 100)))   ;; => ((sa . 1) (sb . 100))
(step-network twin-net '((xa . 2) (xb . 200)))   ;; => ((sa . 3) (sb . 300))

