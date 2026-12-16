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
;;;  Study No. 5: the schedule
;;;
;;;  construction derives the run order from the wiring itself, the
;;;  Wrath of Kahn: start from the boundary's IN ports, and repeatedly
;;;  take the first entry whose IN ports are all available; its OUT
;;;  ports become available in turn.
;;;
;;;  the author declares the nodes in any order; the network runs them
;;;  in the order the wiring demands.
;;;
;;;  the schedule is a list of entries, (index . node). the index is the
;;;  node's place among the DECLARED nodes, not its place in the run: it
;;;  is the address component the run threads down, so a leaf's address
;;;  does not move when the schedule does.
;;;
;;;  no ready entry while entries remain: an unbroken loop in the
;;;  declared wiring, rejected at construction.
;;;
;;;  locals do NOT break a loop: every declared IN port is still read
;;;  from NOW before the body runs, and the schedule ignores locals.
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

  (node-make-node name in-ports out-ports locals step net)
  node?
  (name      node-name)       ;; sym
  (in-ports  node-in-ports)   ;; (sym ...)
  (out-ports node-out-ports)  ;; (sym ...)
  (locals    node-locals)     ;; (sym ...)  
  (step      node-step)       ;; proc: (inputs prev first? tick) -> (outputs)
  (net       node-net))       ;; <network>, or #f


;; ----------------------------------------------------------------------------- node-make
;;
(define* (node-make name proc #:key in-ports out-ports (locals '()))

  (node-make-validate name proc in-ports out-ports locals)

  (node-make-node name
                  in-ports
                  out-ports
                  locals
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
;; a single flat list comes back: one value per OUT port, then one per local
;; 
(define (step-leaf draft address node now tick)

  (let* ((name            (node-name node))
         (in-ports        (node-in-ports node))
         (out-ports       (node-out-ports node))
         (locals          (node-locals node))        
         (out-length      (length out-ports))
         (local-length    (length locals))
	 (expected-length (+ out-length local-length))
         (node-proc       (node-step node))
         (PREV            (make-PREV address node))  ;; node's past
         (first?          (coda:hash-empty? PREV))
         (inputs          (read-IN-ports in-ports now))
         (results         #f)
         (good-length     #f)
         )

    (set! results (node-proc inputs PREV first? tick)) ;; run !
    (set! good-length (and (list? results)
                           (= (length results) expected-length)))

    (if good-length
        (begin
          (remember-locals! draft address locals (drop results out-length))
          (write-to-OUT-ports out-ports (take results out-length) now)
          )
        (coda:raise-error 'NODE2 "node returned the wrong number of values"
                          name out-ports locals expected-length results)
        )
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
  (nodes     network-nodes)      ;; ((i . node) ...)  the DERIVED schedule
  (wires     network-wires))     ;; hash name -> <wire>


;; ----------------------------------------------------------------------------- network-make
;;
(define* (network-make name #:key in-ports out-ports nodes)

  (network-make-validate name in-ports out-ports nodes)

  (let* ((wires     (build-wires in-ports out-ports nodes))
	 (entries   (map cons (iota (length nodes)) nodes))  ;; declared order: the index is the address
	 (run-order (schedule in-ports entries '()))         ;; the derived schedule
		 )
	(network-make-network name
			  in-ports
			  out-ports
			  run-order
			  wires)
	)) 


;; ----------------------------------------------------------------------------- all-available?
;; every name the node reads is already available this instant
;;
(define (all-available? ins available)

  (if (null? ins)
	  #t
	  (if (memq (first ins) available)
		  (all-available? (rest ins) available)
		  #f)
	  ))


;; ----------------------------------------------------------------------------- ready
;; the first ready entry, or #f
;;
(define (ready available entries)

  (if (null? entries)
	  #f
	  (if (all-available? (node-in-ports (rest (first entries))) available)
		  (first entries)
		  (ready available (rest entries)))
	  ))


;; ----------------------------------------------------------------------------- remove-entry
;; the list without this entry
;;
(define (remove-entry entry entries)

  (if (null? entries)
	  '()
	  (if (eq? entry (first entries))
		  (rest entries)
		  (cons (first entries)
		(remove-entry entry (rest entries))))
	  ))


;; ----------------------------------------------------------------------------- schedule
;; the Wrath of Kahn. start with the network's IN ports; repeatedly
;; take the first ready entry and add its OUT ports to the available
;; set. the entries keep their declared index: the run threads it
;; down as the address
;;
(define (schedule available entries order)

  (if (null? entries)
	  order
	  (let ((entry (ready available entries))
			)
		(if entry
			(schedule (append (node-out-ports (rest entry)) available)
					  (remove-entry entry entries)
					  (append order (list entry)))
			(coda:raise-error 'NET4 "unbroken loop"
				  (map (lambda (e) (node-name (rest e))) entries))
		))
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


;; ----------------------------------------------------------------------------- child-address
;;
(define (child-address address index)
  (append address (list index)))


;; ----------------------------------------------------------------------------- holder-address
;; the address of the instance that holds this one
;;
(define (holder-address address)
  (drop-right address 1))


;; ----------------------------------------------------------------------------- step-node
;;
(define (step-node draft address entry now tick)
  (step-leaf draft
             (child-address address (first entry))
             (rest entry)
             now
             tick)
  )


;; ----------------------------------------------------------------------------- step-nodes
;;
(define (step-nodes draft address run-order now tick)

  (if (null? run-order)
      now
      (step-nodes draft
                  address
                  (rest run-order)
                  (step-node draft address (first run-order) now tick)
                  tick)
      ))


;; ----------------------------------------------------------------------------- step-network
;; this is the public API
;;
;; one instant of a network. the draft is opened and closed here:
;; every change the whole run makes goes into the draft, and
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
  (instances store-instances)  ;; address -> (name -> value)
  (ticks     store-ticks))     ;; address -> count

(define (fresh-store)
  (make-store (make-hash-table 200)
              (make-hash-table 200)))

(define STORE (fresh-store))


;; ------------------------------------------------------------------------- <draft>
;; the instant's ledger. it belongs to ONE step: the step opens it,
;; fills it, and the close merges it into the store. a draft is
;; not a second store, nothing reads it
;;
(define-record-type <draft>

  (make-draft slots ticks)
  draft?
  (slots draft-slots)  ;; address -> (name -> value)
  (ticks draft-ticks)) ;; address -> count

(define (open-draft)
  (make-draft (make-hash-table 200)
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
(define (set-instance-tick! draft address t)
  (hash-set! (draft-ticks draft) address t) )


;; ------------------------------------------------------------------------- get-draft-entry
;; the instant's draft for one instance, or #f if it holds nothing yet
;;
(define (get-draft-entry draft address)

  (let ((handle (hash-get-handle (draft-slots draft)
                                 address))
        )
    (and handle
         (rest handle))
    ))


;; ------------------------------------------------------------------------- draft-add-entry!
;; a fresh empty entry for one instance, inserted in the draft
;;
(define (draft-add-entry! draft address)

  (let ((entry (make-hash-table))
        )
    (hash-set! (draft-slots draft) address entry)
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


;; ------------------------------------------------------------------------- node-local-keys
;; every (LOCAL . name) the node declares
;;
(define (node-local-keys node)
  (map (lambda (l) (cons 'LOCAL l)) (node-locals node))
  )


;; ----------------------------------------------------------------------------- make-PREV
;; this node's past: one entry for each port the node declares,
;; from the slots at the holder's address, AND
;; one for each local, from the slots at the leaf's own address
;;
(define (make-PREV address node)
  (let* ((port-keys     (node-port-keys node))
         (local-keys    (node-local-keys node))
         (keys          (append port-keys local-keys))
         (net-slots     (get-instance-slots (holder-address address)))  ;; the instance that holds the node
         (leaf-slots    (get-instance-slots address))                   ;; the leaf's own address
         (port-handles  (map (lambda (k) (hash-get-handle net-slots  (rest k))) port-keys))
         (local-handles (map (lambda (k) (hash-get-handle leaf-slots (rest k))) local-keys))
         (handles       (append port-handles local-handles))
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

  (when (not (memq port-direction '(IN OUT LOCAL)))
    (coda:raise-error 'STORE1 "get-previous: port-direction must be 'IN, 'OUT, or 'LOCAL" port-direction))

  (let ((handle (hash-get-handle PREV (cons port-direction sym))))
    (if handle
        (rest handle)
        (coda:raise-error 'STORE2 "get-previous: bad port or local" port-direction sym)
        )
    ))


;; ----------------------------------------------------------------------------- remember!
;; queue every value NOW holds in the instance's own draft
;;
(define (remember! draft address now)

  (let ((entry (or (get-draft-entry draft address)
                   (draft-add-entry! draft address)))
        )
    (hash-for-each (lambda (name value)
                     (hash-set! entry name value)
                     ) now)
    ))


;; ----------------------------------------------------------------------------- remember-locals!
;;
(define (remember-locals! draft address locals vals)

  (let ((entry (or (get-draft-entry draft address)
                   (draft-add-entry! draft address)))
        )
    (for-each (lambda (name value)
                (hash-set! entry name value)
                ) locals vals)
    ))


;; ------------------------------------------------------------------------- close!
;; close: copy the committed tables, merge the draft into the
;; copies, and swap the whole store in ONE assignment
;;
(define (close! draft)

  (let* ((instances (coda:copy-table-entries (store-instances STORE)))
         (ticks     (coda:copy-table         (store-ticks     STORE)))
         )

    (hash-for-each (lambda (address entry)
                     (let ((slots (or (coda:entry-get  instances address)
                                      (coda:entry-add! instances address)))
                           )
                       (hash-for-each (lambda (name value)
                                        (hash-set! slots name value))
                                      entry)))
                   (draft-slots draft))

    (hash-for-each (lambda (address t)
                     (hash-set! ticks address t))
                   (draft-ticks draft))

    (set! STORE (make-store instances ticks))  ;; CLOSE in one assignment
    ))


;; ------------------------------------------------------------------------- reset-store!
;;
(define* (reset-store! #:optional name)

  (when stepping?
    (coda:raise-error 'STORE4 "reset-store!: a step is running; no reset during an instant"))

  (if name
      (set! STORE (make-store (coda:drop-addresses-by-name (store-instances STORE) name)
                              (coda:drop-addresses-by-name (store-ticks     STORE) name)))
      (set! STORE (fresh-store))
      )
  )


;; ------------------------------------------------------------------------- stepping?
(define stepping? #f)


;; ----------------------------------------------------------------------------- network-step
;; notice the name reversal: network<->step
;; this is the internal procedure
;;
(define (network-step network address inputs)

  (let* ((draft  (open-draft))                 ;; this step's draft
         (tick   (get-instance-tick address))  ;; the instant, read once
         (NOW    #f)
         (final  #f)
         (output #f)
         )

    (set! NOW    (NOW-make (network-in-ports network) inputs))
    (set! final  (step-nodes draft
                             address
                             (network-nodes network)
                             NOW
                             tick))
    (set! output (collect-data-from-OUT-ports (network-out-ports network) final))

    (remember! draft address final)
    (set-instance-tick! draft address (+ 1 tick))

    ;; the close: commit only after the whole step has succeeded
    (close! draft)

    output
    ))


;; ERRORS
;; NODE0   node-make          bad node-make: a false name, port list, or locals
;;                            a non-symbol name, port name, local, or a
;;                            step that is not a procedure
;; NODE1   node-make          node has no ports
;; NODE2   step-leaf          node returned the wrong number of outputs
;; NODE3   node-make          a name appears more than once in one node's ports or locals
;; NET0    network-make       bad network-make: a #f argument, or a
;;                            non-symbol name or port name
;; NET1    check-double-writers  wire written twice
;; NET4    schedule           unbroken loop
;; NET5    check-boundary-ports  the boundary repeats an IN port or an OUT port
;; NOW0    NOW-make           a declared IN port has no input
;; NOW1    NOW-get-port-data  unbound name
;; NOW2    NOW-make           an input no IN port declares, or given twice
;; STORE1  get-previous       port-direction must be 'IN, 'OUT, or 'LOCAL
;; STORE2  get-previous       bad port or local: undeclared, or read before any past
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
(define (node-make-validate name proc in-ports out-ports locals)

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

  (unless (list? locals)
    (coda:raise-error 'NODE0 "node-make: locals must be a list" name locals))

  (unless (every symbol? locals)
    (coda:raise-error 'NODE0 "node-make: locals must be symbols" name locals))

  (when (coda:has-duplicate? locals)
    (coda:raise-error 'NODE3 "node repeats a local" name locals))

  (when (coda:has-duplicate? in-ports)
    (coda:raise-error 'NODE3 "node repeats an IN port" name in-ports))

  (when (coda:has-duplicate? out-ports)
    (coda:raise-error 'NODE3 "node repeats an OUT port" name out-ports))

  (when (not (null? (filter (lambda (l) (memq l (append in-ports out-ports))) locals)))
    (coda:raise-error 'NODE3 "a local shares a name with a port" name locals))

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
