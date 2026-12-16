;;; 
;;;  ~|~ [- |\/| |^ () ( /\ |\| |\| () |\|
;;; 
;;;  tempocannon
;;;  copyright (C) 2026 j.bonthron
;;; 
;;;  this file is part of tempocannon
;;; 
;;;  tempocannon is free software: you can redistribute it and/or modify it under
;;;  the terms of the GNU General Public License as published by the Free Software Foundation,
;;;  version 3 of the License.
;;; 
;;;  tempocannon is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
;;;  without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
;;;  See the GNU General Public License for more details.
;;; 
;;;  You should have received a copy of the GNU General Public License along with tempocannon.
;;;  If not, see https://www.gnu.org/licenses/gpl-3.0.html
;;; 
;;; 
;;;  Study No. 3: the past
;;; 
;;;  the store: what survives the instant. every instance has its own
;;;  slots and its own clock; a node reads its own past through prev.
;;; 
;;;  in Lustre: "y = PRE x"
;;;  y holds x's value from the previous instant;
;;;  we don't have an operator like this.  instead, we have
;;;  "prev", a node's own ports and their last values
;;;            
;;;  "first?" is true only when a wire has no memory yet
;;; 
;;;  (get-previous prev 'IN 'x)     what my in-port 'x held last instant
;;;  (get-previous prev 'OUT 'sum)  what i wrote to sum last instant
;;; 
;;;  a port is a name
;;;  time is an argument
;;;  the node owns nothing
;;; 
;;;  STORE. the program's one mutable root. what survives the instant.
;;;  two hashes keyed by address:
;;; 
;;;  INSTANCES   address -> (name -> value)  last value each wire carried
;;;  TICKS       address -> count            one instance's clock
;;; 
;;;  CLOCK: this clock is just a counter: an integer
;;;  that begins at zero and counts up. one counter per address
;;; 
;;;  DELTA. during an instant output is written to delta
;;; 
;;;    delta.slots  address -> (name -> value)   the values of this instant
;;;    delta.ticks  address -> count             the counts of this instant
;;; 
;;;  a delta belongs to a STEP
;;; 
;;;  CLOSE: while the instant runs, nothing writes to the STORE.
;;;  once the run is complete, the close copies the committed hashes,
;;;  merges the delta into the copies, and swaps the whole store in ONE
;;;  assignment.  the committed state is never half-written.
;;; 
;;;  one instant of a network:
;;;  'NOW-make', seeds the present with the caller's inputs
;;;  'step-nodes', runs the nodes, in the order in which they appear
;;;  'collect-data-from-OUT-ports', harvest the boundary's OUT ports
;;;  'close!', closes the instant
;;; 
;;;  at the boundary, (name . value) pairs go in, keyed by the in-ports,
;;;  and come back, keyed by the out-ports. nothing survives to the
;;;  next instant but the store.
;;; 
;;;  wires moved to coda
;;;

(use-modules (srfi srfi-1)
             (srfi srfi-9)
             ((tempocannon coda) #:prefix coda:)
             )

(define rest cdr)


;; ----------------------------------------------------------------------------- NOW-make
;;
(define (NOW-make in-ports inputs)

  (NOW-make-validate in-ports inputs)

  (let ((now (make-hash-table))
        )
    (for-each (lambda (p)
                (let ((kv (assq p inputs))
                      )
                  (hash-set! now p (rest kv))
                  ))  in-ports)
    now
    ))


;; ----------------------------------------------------------------------------- NOW-add-to-now
;;
(define (NOW-add-to-now now key value)
  (hash-set! now key value)
  now)


;; ----------------------------------------------------------------------------- NOW-get
;; the (name . value) pair, or #f
;;
(define (NOW-get now name)
  (hash-get-handle now name)
  )


;; --------------------------------------------------------------------------- NOW-get-port-data
;;
(define (NOW-get-port-data now name)

  (let ((pair (NOW-get now name))
        )
    (if pair
        (rest pair)
        (coda:raise-error 'NOW1 "unbound name" name))
    ))


;; ----------------------------------------------------------------------------- <node>
;;
(define-record-type <node>

  (node-make-node name in-ports out-ports step net)
  node?
  (name      node-name)             ;; sym
  (in-ports  node-in-ports)         ;; (sym ...)
  (out-ports node-out-ports)        ;; (sym ...)
  (step      node-step)             ;; proc: (inputs prev first? tick) -> (outputs)
  (net       node-net))             ;; <network>, or #f


;; ----------------------------------------------------------------------------- node-make
;;
(define* (node-make name proc #:key in-ports out-ports)

  (node-make-validate name proc in-ports out-ports)

  (node-make-node name
                  in-ports
                  out-ports
                  proc
                  #f)
  )


;; ----------------------------------------------------------------------------- read-IN-ports
;;
(define (read-IN-ports ports now)

  (if (null? ports)
      '()
      (cons (NOW-get-port-data now (first ports))
            (read-IN-ports (rest ports) now)))
  )


;; -------------------------------------------------------------------------- write-to-OUT-ports
;;
(define (write-to-OUT-ports ports values now)

  (if (null? ports)
      now
      (write-to-OUT-ports (rest ports)
                          (rest values)
                          (NOW-add-to-now now
                                          (first ports)
                                          (first values)))
      ))


;; ----------------------------------------------------------------------------- step-leaf
;;
(define (step-leaf address node now tick)

  (let* ((name        (node-name node))
         (in-ports    (node-in-ports node))
         (out-ports   (node-out-ports node))
         (out-length  (length out-ports))
         (node-proc   (node-step node))
         (PREV        (make-PREV address node))  ;; node's past
         (first?      (hash-empty? PREV))
         (inputs      (read-IN-ports in-ports now))
         (outputs     #f)
         (good-length #f)
         )

    (set! outputs (node-proc inputs PREV first? tick)) ;; run !
    (set! good-length (= (length outputs) out-length))

    (if good-length
        (write-to-OUT-ports out-ports outputs now)
        (coda:raise-error 'NODE2 "node returned the wrong number of outputs" name out-ports outputs) )
    ))


;; WIRES moved to coda

;; ----------------------------------------------------------------------------- build-wires
;;
(define (build-wires in-ports out-ports nodes)

  (let ((wires (make-hash-table))
        )
    ;; IN ports
    (for-each (lambda (p)
                (coda:wire-add-writer wires p 'BOUNDARY)
                ) in-ports)

    ;; OUT ports
    (for-each (lambda (p)
                (coda:wire-add-reader wires p (cons 'BOUNDARY p))
                ) out-ports)

    ;; NODES: IN ports
    (for-each (lambda (node)
                (for-each (lambda (p)
                            (coda:wire-add-reader wires p (cons node p))
                            ) (node-in-ports node))
                ) nodes)

    ;; NODES: OUT ports
    (for-each (lambda (node)
                (for-each (lambda (p)
                            (coda:wire-add-writer wires p (cons node p))
                            ) (node-out-ports node))
                ) nodes)
    wires
    ))


;; ----------------------------------------------------------------------------- <network>
;;
(define-record-type <network>

  (network-make-network name in-ports out-ports nodes wires)
  network?
  (name      network-name)       ;; sym
  (in-ports  network-in-ports)   ;; (sym ...)
  (out-ports network-out-ports)  ;; (sym ...)
  (nodes     network-nodes)      ;; ((i . node) ...)  declared order
  (wires     network-wires))     ;; hash name -> <wire>


;; ----------------------------------------------------------------------------- network-make
;;
(define* (network-make name #:key in-ports out-ports nodes)

  (network-make-validate name in-ports out-ports nodes)

  (let* ((wires     (build-wires in-ports out-ports nodes))
         (nums      (iota (length nodes)))
         (run-order (map (lambda (n node)
                           (cons n node)
                           ) nums 
                             nodes))
         )
    (network-make-network name
                          in-ports
                          out-ports
                          run-order
                          wires)
    )) 


;; ----------------------------------------------------------------- collect-data-from-OUT-ports
;;
(define (collect-data-from-OUT-ports ports now)

  (if (null? ports)
      '()
      (cons (cons (first ports)
                  (NOW-get-port-data now (first ports)))  
            (collect-data-from-OUT-ports (rest ports) now)) ;; recurse
      ))


;; ----------------------------------------------------------------------------- step-node
;;
(define (step-node address node now tick)
  (step-leaf address node now tick)
  )


;; ----------------------------------------------------------------------------- step-nodes
;;
(define (step-nodes address run-order now tick)

  (if (null? run-order)
      now
      (step-nodes address
                  (rest run-order)
                  (step-node address (rest (first run-order)) now tick)
                  tick)
      ))


;; ----------------------------------------------------------------------------- step-network
;; this is the public API
;;
;; one instant of a network. the delta is opened and closed here:
;; every change the whole run makes goes into the delta, and
;; the close commits them in one assignment
;;
(define (step-network network inputs)

  (when stepping?
    (coda:raise-error 'STORE3
                      "step-network: a step is already running; one close per instant"
                      (network-name network))
    )

  (let ((address (list (network-name network)))
        )
    (set! stepping? #t)

    (dynamic-wind
      (lambda () #f)
      (lambda () (network-step network address inputs))
      (lambda () (set! stepping? #f))
      )))


;; ----------------------------------------------------------------------------- THE STORE
;; the program's mutable root. what survives the instant
;;
(define-record-type <store>

  (make-store instances ticks)
  store?
  (instances store-instances)  ;; address -> hash:name -> value
  (ticks     store-ticks))     ;; address -> count

(define (fresh-store)
  (make-store (make-hash-table 200)
              (make-hash-table 200)))

(define STORE (fresh-store))


;; ------------------------------------------------------------------------- <delta>
;; a delta belongs to ONE step: the step opens it,
;; fills it, and the close merges it into the store. a delta is
;; not a second store, nothing reads it
;;
(define-record-type <delta>

  (make-delta slots ticks)
  delta?
  (slots delta-slots)  ;; address -> hash:name -> value
  (ticks delta-ticks)) ;; address -> count

(define (open-delta)
  (make-delta (make-hash-table 200)
              (make-hash-table 200)))


;; --------------------------------------------------------------------------- get-instance-slots
;;
(define (get-instance-slots address)

  (let ((handle (hash-get-handle (store-instances STORE) address))
        )
    (if handle
        (rest handle)
        (make-hash-table))
    ))


;; --------------------------------------------------------------------------- get-instance-tick
;;
(define (get-instance-tick address)

  (let ((handle (hash-get-handle (store-ticks STORE) address))
        )
    (if handle
        (rest handle)
        0)
    ))


;; --------------------------------------------------------------------------- set-instance-tick!
;; queue the instance's next tick
;;
(define (set-instance-tick! delta address t)
  (hash-set! (delta-ticks delta) address t) )


;; ------------------------------------------------------------------------- get-delta-entry
;; the instant's delta for one instance, or #f if it holds nothing yet
;;
(define (get-delta-entry delta address)

  (let ((handle (hash-get-handle (delta-slots delta)
                                 address))
        )
    (and handle
         (rest handle))
    ))


;; ------------------------------------------------------------------------- delta-add-entry!
;; a fresh empty entry for one instance, inserted in the delta
;;
(define (delta-add-entry! delta address)

  (let ((entry (make-hash-table))
        )
    (hash-set! (delta-slots delta) address entry)
    entry
    ))


;; ------------------------------------------------------------------------- node-port-keys
;; every (direction . port) the node declares, IN first, then OUT
;;
(define (node-port-keys node)

  (let* ((in-ports  (node-in-ports node))
         (out-ports (node-out-ports node))
         (in-keys   (map (lambda (p)  (cons 'IN p))  in-ports))
         (out-keys  (map (lambda (p)  (cons 'OUT p)) out-ports))	 
         )
    (append in-keys out-keys)
    ))


;; ------------------------------------------------------------------------- hash-empty?
;;
(define (hash-empty? table)
  (zero? (hash-fold (lambda (k v n) (+ n 1)) 0 table)))



;; ------------------------------------------------------------------------- copy-table
;; a copy of one hash table
;;
(define (copy-table table)

  (let ((out (make-hash-table 200))
	)
    (hash-for-each (lambda (k v)
		     (hash-set! out k v)
		     ) table)
    out))


;; ------------------------------------------------------------------------- copy-table-entries
;; a copy of the instances table, with every entry copied too
;;
(define (copy-table-entries table)

  (let ((out (make-hash-table 200))
	)
    (hash-for-each (lambda (address entry)
                     (hash-set! out address (copy-table entry)))
                   table)
    out))


;; ------------------------------------------------------------------------- entry-get
;; the entry at address, or #f
;;
(define (entry-get table address)

  (let ((handle (hash-get-handle table address))
	)
    (and handle
         (rest handle))
    ))


;; ------------------------------------------------------------------------- entry-add!
;; a fresh empty entry, inserted at address
;;
(define (entry-add! table address)

  (let ((entry (make-hash-table))
	)
    (hash-set! table address entry)
    entry
    ))




;; ----------------------------------------------------------------------------- make-PREV
;;
(define (make-PREV address node)

  (let* ((keys    (node-port-keys node))
         (slots   (get-instance-slots address))
         (handles (map (lambda (k)
                         (hash-get-handle slots (rest k))
                         )
                       keys))
         )
    (if (memq #f handles)
        (make-hash-table)
        (let ((prev (make-hash-table))
              )
          (for-each (lambda (key handle)
                      (hash-set! prev key (rest handle)))
                    keys handles)
          prev))
    ))


;; ----------------------------------------------------------------------------- get-previous
;;
(define (get-previous PREV port-direction sym)

  (when (not (memq port-direction '(IN OUT)))
    (coda:raise-error 'STORE1 "get-previous: port-direction must be 'IN or 'OUT" port-direction))

  (let ((handle (hash-get-handle PREV (cons port-direction sym))))
    (if handle
        (rest handle)
        (coda:raise-error 'STORE2 "get-previous: bad port" port-direction sym)
        )
    ))


;; ----------------------------------------------------------------------------- remember!
;; queue every value NOW holds in the instance's own delta
;;
(define (remember! delta address now)

  (let ((entry (or (get-delta-entry delta address)
                   (delta-add-entry! delta address)))
        )
    (hash-for-each (lambda (name value)
                     (hash-set! entry name value))
                   now)))


;; ------------------------------------------------------------------------- close!
;; close: copy the committed tables, merge the delta into the
;; copies, and swap the whole store in ONE assignment
;;
(define (close! delta)

  (let* ((instances (copy-table-entries (store-instances STORE)))
         (ticks     (copy-table         (store-ticks     STORE)))
         )

    (hash-for-each (lambda (address entry)
                     (let ((slots (or (entry-get  instances address)
                                      (entry-add! instances address)))
                           )
                       (hash-for-each (lambda (name value)
                                        (hash-set! slots name value))
                                      entry)
		       )) (delta-slots delta))

    (hash-for-each (lambda (address t)
                     (hash-set! ticks address t))
                   (delta-ticks delta))

    (set! STORE (make-store instances ticks))  ;; CLOSE in one assignment
    ))


;; ------------------------------------------------------------------------- reset-store!
;;
(define* (reset-store! #:optional name)

  (when stepping?
    (coda:raise-error 'STORE4 "reset-store!: a step is running; no reset during an instant"))

  (if name
      (set! STORE (make-store (drop-addresses-by-name (store-instances STORE) name)
                              (drop-addresses-by-name (store-ticks     STORE) name)))
      (set! STORE (fresh-store))
      )
  )


;; ------------------------------------------------------------------------- drop-addresses-by-name
;; a new table, but without addresses that begin with, "name"
;; all addresses begin with their toplevel name, so: one name = one tree
;;
(define (drop-addresses-by-name table name)

  (let ((out (make-hash-table 200))
        )
    (hash-for-each (lambda (address value)
                     (unless (eq? (car address) name)
                       (hash-set! out address value)))
                   table)
    out))


;; ------------------------------------------------------------------------- stepping?
(define stepping? #f)


;; ----------------------------------------------------------------------------- network-step
;; notice the name reversal: network<->step
;; this is the internal procedure NOT the public api
;;
(define (network-step network address inputs)

  (let* ((delta  (open-delta))                 
         (tick   (get-instance-tick address))  
         (NOW    #f)
         (final  #f)
         (output #f)
         )

    (set! NOW    (NOW-make (network-in-ports network) inputs))
    (set! final  (step-nodes address
                             (network-nodes network)
                             NOW
                             tick))
    (set! output (collect-data-from-OUT-ports (network-out-ports network) final))

    (remember! delta address final)
    (set-instance-tick! delta address (+ 1 tick))

    ;; the close: commit only after the whole step has succeeded
    (close! delta)

    output
    ))


;; ERRORS
;; NODE0   node-make          bad node-make: a #f name or port list,
;;                            a non-symbol name or port name, or a
;;                            step that is not a procedure
;; NODE1   node-make          node has no ports
;; NODE2   step-leaf          node returned the wrong number of outputs
;; NODE3   node-make          a port name appears more than once in one node's ports
;; NET0    network-make       bad network-make: a #f argument, or a
;;                            non-symbol name or port name
;; NET1    check-double-writers  wire written twice
;; NET5    check-boundary-ports  the boundary repeats an IN port or an OUT port
;; NOW0    NOW-make           a declared IN port has no input
;; NOW1    NOW-get-port-data  unbound name
;; NOW2    NOW-make           an input no IN port declares, or given twice
;; STORE1  get-previous       port-direction must be 'IN or 'OUT
;; STORE2  get-previous       bad port: undeclared, or read before any past
;; STORE3  step-network       a step inside a step
;; STORE4  network-make,      a step is running: no construction,
;;         reset-store!       no reset, until the close
;;

;; ----------------------------------------------------------------------------- NOW-make-validate
;;
(define (NOW-make-validate in-ports inputs)

  (when (coda:has-duplicate? (map car inputs))
    (coda:raise-error 'NOW2 "an input appears twice" (map car inputs)))

  (for-each (lambda (p)
              (let ((kv (assq p inputs)))
                (unless kv
                  (coda:raise-error 'NOW0 "network has a missing IN-port" p))
                )) in-ports)

  (for-each (lambda (kv)
              (unless (memq (car kv) in-ports)
                (coda:raise-error 'NOW2 "an input no IN port declares" (car kv))))
            inputs)
  )


;; ---------------------------------------------------------------------------- node-make-validate
;;
(define (node-make-validate name proc in-ports out-ports)

  (when (or (eq? name #f)
            (eq? in-ports #f)
            (eq? out-ports #f))
    (coda:raise-error 'NODE0 "bad node-make" name))

  (when (not (symbol? name))
    (coda:raise-error 'NODE0 "node-make: name must be a symbol" name))

  (when (not (procedure? proc))
    (coda:raise-error 'NODE0 "node-make: the step must be a procedure" name))

  (unless (every symbol? (append in-ports out-ports))
    (coda:raise-error 'NODE0 "node-make: port names must be symbols" name))

  (when (null? (append in-ports out-ports))
    (coda:raise-error 'NODE1 "node has no ports" name))

  (when (coda:has-duplicate? in-ports)
    (coda:raise-error 'NODE3 "node repeats an IN port" name in-ports))

  (when (coda:has-duplicate? out-ports)
    (coda:raise-error 'NODE3 "node repeats an OUT port" name out-ports))

  (when (not (null? (filter (lambda (p) (memq p out-ports)) in-ports)))
    (coda:raise-error 'NODE3 "node declares a port on both sides" name in-ports out-ports))
  )


;; ------------------------------------------------------------------------- network-make-validate
;;
(define (network-make-validate name in-ports out-ports nodes)

  (when (or (eq? nodes #f)
            (eq? in-ports #f)
            (eq? out-ports #f))
    (coda:raise-error 'NET0 "bad network-make" name))

  (when (not (symbol? name))
    (coda:raise-error 'NET0 "network-make: name must be a symbol" name))

  (unless (every symbol? (append in-ports out-ports))
    (coda:raise-error 'NET0 "network-make: port names must be symbols" in-ports out-ports))

  (when stepping?
    (coda:raise-error 'STORE4 "network-make: a step is running; no construction during an instant"
                      name))

  (for-each (lambda (v)
              (when (not (node? v))
                (coda:raise-error 'NET0 "a nodes list holds nodes and subnets only" v)))
            nodes)

  (coda:check-boundary-ports name in-ports out-ports)  
  )
