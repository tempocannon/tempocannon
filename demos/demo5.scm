;;; demo5 -- Study No. 5: local state
;;;
;;; a local is declared with #:locals; the step returns one value per
;;; OUT port, then one per local, in one flat list.  the STORE keeps
;;; each local at the leaf's own address; the next instant it comes
;;; back in PREV under (LOCAL . name)

(define cycler
  (node-make 'cycler
             (lambda (inputs prev first? tick)
               (let ((phase (if first? 0 (get-previous prev 'LOCAL 'phase))))
                 (list (modulo phase 3)            ;; OUT beat
                       (modulo (+ phase 1) 3))))   ;; local phase, one tick ahead
             #:in-ports '()
             #:out-ports '(beat)
             #:locals '(phase)))

(define sticky
  (node-make 'sticky
             (lambda (inputs prev first? tick)
               (let ((h (if first? (first inputs)
                            (get-previous prev 'LOCAL 'held))))
                 (list h      ;; OUT value
                       h)))   ;; local held: returned unchanged, so it never moves
             #:in-ports '(x)
             #:out-ports '(value)
             #:locals '(held)))

(define hold-last
  (node-make 'hold-last
             (lambda (inputs prev first? tick)
               (let ((x (first inputs)))
                 (list (if first? 0 (get-previous prev 'LOCAL 'last))  ;; OUT y
                       x)))                                            ;; local last
             #:in-ports '(x)
             #:out-ports '(y)
             #:locals '(last)))

(define totalizer
  (node-make 'totalizer
             (lambda (inputs prev first? tick)
               (let* ((x (first inputs))
                      (s (if first? x (+ x (get-previous prev 'LOCAL 'sum)))))
                 (list s    ;; OUT total
                       s))) ;; local sum
             #:in-ports '(x)
             #:out-ports '(total)
             #:locals '(sum)))

(define minmax
  (node-make 'minmax
             (lambda (inputs prev first? tick)
               (let* ((x  (first inputs))
                      (mn (if first? x (min x (get-previous prev 'LOCAL 'min-so-far))))
                      (mx (if first? x (max x (get-previous prev 'LOCAL 'max-so-far)))))
                 (list mn mx     ;; OUT lo, OUT hi
                       mn mx)))  ;; locals min-so-far, max-so-far, declaration order
             #:in-ports '(x)
             #:out-ports '(lo hi)
             #:locals '(min-so-far max-so-far)))

(define smooth
  (node-make 'smooth
             (lambda (inputs prev first? tick)
               (let ((x (first inputs)))
                 (if first?
                     (list x x)                    ;; y and avg, both seeded with x
                     (let ((a (/ (+ (get-previous prev 'LOCAL 'avg) x) 2)))
                       (list a a)))))              ;; y and avg move together
             #:in-ports '(x)
             #:out-ports '(y)
             #:locals '(avg)))

(define summer
  (node-make 'summer
             (lambda (inputs prev first? tick)
               (let* ((y (first inputs))
                      (s (if first? y (+ y (get-previous prev 'LOCAL 'sum)))))
                 (list s s)))
             #:in-ports '(y)
             #:out-ports '(total)
             #:locals '(sum)))


;; NETWORKS

(define cycler-net
  (network-make 'cycler-net
                #:in-ports '()
                #:out-ports '(beat)
                #:nodes (list cycler)))

(define sticky-net
  (network-make 'sticky-net
                #:in-ports '(x)
                #:out-ports '(value)
                #:nodes (list sticky)))

(define hold-net
  (network-make 'hold-net
                #:in-ports '(x)
                #:out-ports '(y)
                #:nodes (list hold-last)))

(define totalizer-net
  (network-make 'totalizer-net
                #:in-ports '(x)
                #:out-ports '(total)
                #:nodes (list totalizer)))

(define minmax-net
  (network-make 'minmax-net
                #:in-ports '(x)
                #:out-ports '(lo hi)
                #:nodes (list minmax)))

(define smooth-net
  (network-make 'smooth-net
                #:in-ports '(x)
                #:out-ports '(y)
                #:nodes (list smooth)))

;; two leaves with locals, wired together: smooth's y feeds summer's y.
;; each leaf keeps its locals at its own index: (chain-net 0), (chain-net 1)
(define chain-net
  (network-make 'chain-net
                #:in-ports '(x)
                #:out-ports '(total)
                #:nodes (list smooth summer)))

;; one record, two placements: two independent local pasts,
;; at (twin-totals-net 0 0) and (twin-totals-net 1 0)
(define twin-totals-net
  (network-make 'twin-totals-net
                #:in-ports '(xa xb)
                #:out-ports '(sa sb)
                #:nodes (list (subnet 'a totalizer-net #:in-ports '(xa) #:out-ports '(sa))
                              (subnet 'b totalizer-net #:in-ports '(xb) #:out-ports '(sb)))))

;; three components: the leaf's local lives at (nested-net 0 0)
(define nested-net
  (network-make 'nested-net
                #:in-ports '(x)
                #:out-ports '(total)
                #:nodes (list (subnet 'inner totalizer-net #:in-ports '(x) #:out-ports '(total)))))


;; a 3-beat cycle held entirely in one local: no wire, no self-read
(step-network cycler-net '())   ;; => ((beat . 0))
(step-network cycler-net '())   ;; => ((beat . 1))
(step-network cycler-net '())   ;; => ((beat . 2))
(step-network cycler-net '())   ;; => ((beat . 0))   ;; the local came back around

;; to keep a local unchanged, return its previous value
(step-network sticky-net '((x . 7)))    ;; => ((value . 7))
(step-network sticky-net '((x . 100)))  ;; => ((value . 7))   ;; held ignored the new input
(step-network sticky-net '((x . 9)))    ;; => ((value . 7))

;; a delay built from a local: compare demo4's delay, which reads its IN port's past
(step-network hold-net '((x . 5)))   ;; => ((y . 0))
(step-network hold-net '((x . 7)))   ;; => ((y . 5))   ;; last instant's x, carried by the local
(step-network hold-net '((x . 9)))   ;; => ((y . 7))

(step-network totalizer-net '((x . 10)))  ;; => ((total . 10))
(step-network totalizer-net '((x . 3)))   ;; => ((total . 13))
(step-network totalizer-net '((x . 4)))   ;; => ((total . 17))

;; one flat list: two OUT ports first, then two locals, in declaration order
(step-network minmax-net '((x . 3)))   ;; => ((lo . 3) (hi . 3))
(step-network minmax-net '((x . 1)))   ;; => ((lo . 1) (hi . 3))
(step-network minmax-net '((x . 7)))   ;; => ((lo . 1) (hi . 7))
(step-network minmax-net '((x . 5)))   ;; => ((lo . 1) (hi . 7))

(step-network smooth-net '((x . 10)))  ;; => ((y . 10))
(step-network smooth-net '((x . 14)))  ;; => ((y . 12))   ;; (10 + 14) / 2
(step-network smooth-net '((x . 30)))  ;; => ((y . 21))   ;; (12 + 30) / 2

;; wiring and locals together: two leaves with locals in one network
(step-network chain-net '((x . 10)))  ;; => ((total . 10))   ;; y = 10
(step-network chain-net '((x . 14)))  ;; => ((total . 22))   ;; y = 12
(step-network chain-net '((x . 30)))  ;; => ((total . 43))   ;; y = 21

;; one record, two placements, two pasts
(step-network twin-totals-net '((xa . 1) (xb . 100)))   ;; => ((sa . 1) (sb . 100))
(step-network twin-totals-net '((xa . 2) (xb . 200)))   ;; => ((sa . 3) (sb . 300))

;; the same record again, at a fresh address: its local starts over
(step-network nested-net '((x . 5)))   ;; => ((total . 5))
(step-network nested-net '((x . 6)))   ;; => ((total . 11))


