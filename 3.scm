;;;
;;;   ~|~ [- |\/| |^ () ( /\ |\| |\| () |\|
;;;
;;;   tempocannon
;;;   copyright (C) 2026 j.bonthron
;;;
;;; this file is part of tempocannon
;;;
;;; tempocannon is free software: you can redistribute it and/or modify it under
;;; the terms of the GNU General Public License as published by the Free Software Foundation,
;;; version 3 of the License.
;;;
;;; tempocannon is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
;;; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
;;; See the GNU General Public License for more details.
;;;
;;; You should have received a copy of the GNU General Public License along with tempocannon.
;;; If not, see https://www.gnu.org/licenses/gpl-3.0.html
;;;
;;;
;;; Study No. 3: the past
;;;
;;; the store: what survives the instant.  every instance has its own
;;; slots and its own clock; a node reads its own past through prev.
;;;
;;; in Lustre: y = PRE x holds x's value LAST instant; a -> b is a at
;;; the FIRST instant, b afterwards.  we don't have operators like
;;; this.  instead, we have
;;;
;;;  prev     last instant's slots: this node's own ports and their
;;;           last values
;;;  first?   #t exactly when the wires have no memory yet
;;;
;;;  (get-previous prev 'IN 'x)     what my in-port x held last instant
;;;  (get-previous prev 'OUT 'sum)  what i wrote to sum last instant
;;;
;;; a port is a name
;;; time is an argument
;;; the node owns nothing
;;;
;;; THE ADDRESSES.  a place is a path: the toplevel's name followed by
;;; indices down the declared nodes.  the address is DERIVED, not
;;; issued.
;;;
;;; THE STORE.  the program's one mutable root.  what survives the
;;; instant.  two hashes keyed by path
;;;
;;;   INSTANCES   path -> (name -> value)   one instance's slots: the
;;;                                         last value each wire carried
;;;   TICKS       path -> count             one instance's clock
;;;
;;; PLACEMENT.  a made network owns nothing: the record is a
;;; definition, and the store holds no data for it before the first
;;; step.  the first step does not issue anything: it just runs, and
;;; the close writes the data.  a failed first step leaves an empty
;;; store.  the record is never mutated.
;;;
;;; THE CLOCK. this clock is just a counter: an integer
;;; that begins at zero and counts up.  one counter per path, the
;;; instant read once per step.
;;;
;;; THE PAGE.  one step has one close. the instant writes nowhere
;;; but its page:
;;;
;;;   page.slots   path -> (name -> value)   the values of this instant
;;;   page.ticks   path -> count             the counts of this instant
;;;
;;; the page belongs to the STEP, not to the program: step-network
;;; opens it, every change the step makes is queued in it, and nowhere
;;; else.  the page never leaves the proc that opened it.
;;;
;;; CLOSE.  while the instant runs, nothing writes to the STORE.
;;; once the run is complete, the close copies the committed hashes,
;;; merges the page into the copies, and swaps the whole store in ONE
;;; assignment.  the committed state is never half-written.
;;;
;;; one instant of a network:
;;; NOW-make, seeds the present with the caller's inputs
;;; step-nodes, runs the entries, in the order in which they appear
;;; collect-data-from-OUT-ports, harvest the boundary's OUT ports
;;; close: flush-pending!
;;;
;;; at the boundary, (name . value) pairs go in, keyed by the in-ports,
;;; and come back, keyed by the out-ports.  nothing survives to the
;;; next instant but the store.
;;;

(use-modules (srfi srfi-1)
             (srfi srfi-9))

(define rest cdr)


;; ----------------------------------------------------------------------------- NOW-make
;;
(define (NOW-make in-ports inputs)

  (NOW-make-validate in-ports inputs)   ;; raises on bad input
    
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
        (raise-error 'NOW1 "unbound name" name))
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

  (node-make-validate name proc in-ports out-ports)   ;; raises on bad input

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
;; a leaf takes no page: nodes never touch history.  the page stays
;; with the step that opened it
;;
(define (step-leaf path node now tick)

  (let* ((name       (node-name node))
         (in-ports   (node-in-ports node))
         (out-ports  (node-out-ports node))
         (out-length (length out-ports))
         (node-proc  (node-step node))
         (PREV       (make-PREV path node))  ;; node's past
         (first?     (hash-empty? PREV))
         (inputs     (read-IN-ports in-ports now))
         (outputs     #f)
         (good-length #f)
         )

    (set! outputs (node-proc inputs PREV first? tick)) ;; run !
    (set! good-length (= (length outputs) out-length))

    (if good-length
        (write-to-OUT-ports out-ports outputs now)
        (raise-error 'NODE2 "node returned the wrong number of outputs" name out-ports outputs) )
    ))


;; ----------------------------------------------------------------------------- <wire>
;; a named channel in a network: every port that reads and writes it
;;
(define-record-type <wire>

  (wire-make-wire name writer readers)
  wire?
  (name    wire-name)                   ;; sym
  (writer  wire-writer  wire-writer!)   ;; (node . out-port)
  (readers wire-readers wire-readers!)) ;; ((node . in-port)  ...)


;; ----------------------------------------------------------------------------- wire-make
;;
(define* (wire-make name #:key writer readers)

  (wire-make-wire name writer readers)
  )


;; ----------------------------------------------------------------------------- wire-get
;; the wire for a name, or #f
;;
(define (wire-get wires name)

  (let ((w (hash-get-handle wires name))
        )
    (and w
         (rest w))
    ))


;; ----------------------------------------------------------------------------- wire-add-reader
;;
(define (wire-add-reader wires name new-reader)

  (let ((w (wire-get wires name))
        )
    (when w
      (wire-readers! w (cons new-reader
                             (wire-readers w))))
    (unless w
      (hash-set! wires name (wire-make name
                                       #:writer #f
                                       #:readers (list new-reader))))
    wires
    ))


;; ----------------------------------------------------------------------------- wire-add-writer
;; a wire holds ONE writer.
;;
(define (wire-add-writer wires name new-writer)

  (let ((w (wire-get wires name))
        )
    (if (not w)
        (hash-set! wires name
                   (wire-make name
                              #:writer  new-writer
                              #:readers '()))
        (if (wire-writer w)
            (check-double-writers name (wire-writer w) new-writer)
            (wire-writer! w new-writer)))
    wires
    ))


;; ----------------------------------------------------------------------------- build-wires
;;
(define (build-wires in-ports out-ports nodes)

  (let ((wires (make-hash-table))
        )
    ;; IN ports
    (for-each (lambda (p)
                (wire-add-writer wires p 'BOUNDARY)
                ) in-ports)

    ;; OUT ports
    (for-each (lambda (p)
                (wire-add-reader wires p (cons 'BOUNDARY p))
                ) out-ports)

    ;; NODES: IN ports
    (for-each (lambda (node)
                (for-each (lambda (p)
                            (wire-add-reader wires p (cons node p))
                            ) (node-in-ports node))
                ) nodes)

    ;; NODES: OUT ports
    (for-each (lambda (node)
                (for-each (lambda (p)
                            (wire-add-writer wires p (cons node p))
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
  (nodes     network-nodes)      ;; ((i . node) ...) the entries, declared order
  (wires     network-wires))     ;; hash name -> <wire>


;; ----------------------------------------------------------------------------- network-make
;;
(define* (network-make name #:key in-ports out-ports nodes)

  (network-make-validate name in-ports out-ports nodes)   ;; raises on bad input

  (let* ((wires (build-wires in-ports out-ports nodes))
	 (nums  (iota (length nodes)))
	 (entries (map (lambda (n node)
			(cons n node)
			) nums 
			  nodes))
        )
    (network-make-network name
			  in-ports
			  out-ports
			  entries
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
(define (step-node path entry now tick)

  (step-leaf path (rest entry) now tick)
  )


;; ----------------------------------------------------------------------------- step-nodes
;;
(define (step-nodes path entries now tick)

  (if (null? entries)
      now
      (step-nodes path
                  (rest entries)
                  (step-node path (first entries) now tick)
                  tick)
      ))

;; ----------------------------------------------------------------------------- step-network
;; this is the public API
;;
;; one instant of a network.  the page is opened here and closed
;; here: every change the whole run makes goes into the page, and
;; the close commits them in ONE assignment
;;
;; a step may not run inside a step: one instant, one close.  a
;; nested step is rejected rather than allowed to commit in
;; the middle of its parent's instant
;;
(define (step-network network inputs)

  (when stepping?
    (raise-error 'STORE3 "step-network: a step is already running; one close per instant"
           (network-name network)))

  (let ((path (list (network-name network))))

    (set! stepping? #t)
    (dynamic-wind
      (lambda () #f)
      (lambda () (network-step network path inputs))
      (lambda () (set! stepping? #f))))
  )


;; ----------------------------------------------------------------------------- THE STORE
;; the program's mutable root. what survives the instant
;;
;; the store is one record of two tables, keyed by PATH: the place,
;; derived, not issued.  the close swaps the entire record in ONE
;; assignment, so the committed state is never half-written
;;
(define-record-type <store>

  (make-store instances ticks)
  store?
  (instances store-instances)  ;; path -> (name -> value)
  (ticks     store-ticks))     ;; path -> count

(define (fresh-store)
  (make-store (make-hash-table 200)
              (make-hash-table 200)))

(define STORE (fresh-store))


;; ------------------------------------------------------------------------- <page>
;; the instant's ledger. it belongs to ONE step: the step opens it,
;; fills it, and the close merges it into the store.  a page is
;; not a second store, and nobody reads it
;;
(define-record-type <page>

  (make-page slots ticks)
  page?
  (slots page-slots)   ;; path -> (name -> value)
  (ticks page-ticks))  ;; path -> count

(define (open-page)
  (make-page (make-hash-table 200)
              (make-hash-table 200)))


;; --------------------------------------------------------------------------- instance-slots
;; the machine turns a path into storage: the place's own entry of
;; slots.  before the first close there is no data: an empty table
;; make-PREV finds no handles, and the node sees first?.  after the
;; first close the entry is total: every wire the instance declares has
;; its slot, because every wire is written every instant
;;
(define (instance-slots path)

  (let ((handle (hash-get-handle (store-instances STORE) path))
	)
    (if handle
        (rest handle)
        (make-hash-table))
    ))


;; --------------------------------------------------------------------------- instance-tick
;;
(define (instance-tick path)

  (let ((handle (hash-get-handle (store-ticks STORE) path))
        )
    (if handle
        (rest handle)
        0)
    ))


;; --------------------------------------------------------------------------- set-instance-tick!
;; queue the instance's next tick
;;
(define (set-instance-tick! page path t)
  (hash-set! (page-ticks page) path t) )


;; ------------------------------------------------------------------------- page-entry
;; the instant's page for one instance, created on first write
;;
(define (page-entry page path)

  (let ((handle (hash-get-handle (page-slots page) path))
	)
    (if handle
        (rest handle)
        (let ((entry (make-hash-table)))
          (hash-set! (page-slots page) path entry)
          entry)
	)))


;; ------------------------------------------------------------------------- node-port-keys
;; every (direction . port) the node declares, IN first, then OUT
;;
(define (node-port-keys node)

  (let* ((in-ports  (node-in-ports node))
         (out-ports (node-out-ports node))
         (in-keys   (map (lambda (p)
                           (cons 'IN p)
                           ) in-ports))
         (out-keys  (map (lambda (p)
                           (cons 'OUT p)
                           ) out-ports))
         )
    (append in-keys out-keys)
    ))


;; ----------------------------------------------------------------------------- make-PREV
;; THIS node's past: the slots of the instance that holds it, one for
;; each port the node declares.  in this study every leaf of a
;; network shares the network's one entry.  no slot for any port means
;; no past at all
;;
(define (make-PREV path node)

  (let* ((keys    (node-port-keys node))
         (slots   (instance-slots path))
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
    (raise-error 'STORE1 "get-previous: port-direction must be 'IN or 'OUT" port-direction))

  (let ((handle (hash-get-handle PREV (cons port-direction sym))))
    (if handle
        (rest handle)
        (raise-error 'STORE2 "get-previous: bad port" port-direction sym))))


;; ----------------------------------------------------------------------------- remember!
;; queue every value NOW holds in the instance's own page
;;
(define (remember! page path now)
  (hash-for-each (lambda (name value)
                   (hash-set! (page-entry page path) name value))
                 now))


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


;; ------------------------------------------------------------------------- copy-entries
;; a copy of the instances table, with every entry copied too.  the
;; committed entries are never mutated in place, so a close that fails
;; half way leaves the old store whole
;;
(define (copy-entries table)

  (let ((out (make-hash-table 200))
	)
    (hash-for-each (lambda (path entry)
                     (hash-set! out path (copy-table entry)))
                   table)
    out))


;; ------------------------------------------------------------------------- entry-for
;; an instance's entry of slots in a hash, created if absent
;;
;; todo: break up entry-for into 2 separate procs
;;
(define (entry-for table path)

  (let ((handle (hash-get-handle table path))
	)
    (if handle
        (rest handle)
        (let ((entry (make-hash-table)))
          (hash-set! table path entry)
          entry))
    ))

;; ------------------------------------------------------------------------- flush-pending!
;; close: copy the committed tables, merge the page into the
;; copies, and swap the whole store in ONE assignment
;;
(define (flush-pending! page)

  (let* ((instances (copy-entries (store-instances STORE)))
         (ticks     (copy-table  (store-ticks     STORE))))

    (hash-for-each (lambda (path entry)
                     (let ((slots (entry-for instances path)))
                       (hash-for-each (lambda (name value)
                                        (hash-set! slots name value))
                                      entry)))
                   (page-slots page))

    (hash-for-each (lambda (path t)
                     (hash-set! ticks path t))
                   (page-ticks page))

    (set! STORE (make-store instances ticks))  ;; CLOSE in one assignment
    ))


;; ------------------------------------------------------------------------- reset-store!
;;
(define* (reset-store! #:optional name)

  (when stepping?
    (raise-error 'STORE4 "reset-store!: a step is running; no reset during an instant"))

  (if name
      (set! STORE (make-store (drop-paths (store-instances STORE) name)
                              (drop-paths (store-ticks     STORE) name)))
      (set! STORE (fresh-store)))
  )


;; ------------------------------------------------------------------------- stepping?
(define stepping? #f)


;; ----------------------------------------------------------------------------- network-step
;; notice the name reversal: network<->step
;; this is the interal proc
;;
(define (network-step network path inputs)

  (let* ((page  (open-page))          ;; this step's page
         (tick   (instance-tick path))  ;; the instant, read once
         (NOW    #f)
         (final  #f)
         (output #f)
         )

    (set! NOW    (NOW-make (network-in-ports network) inputs))
    (set! final  (step-nodes path
                             (network-nodes network)
                             NOW
                             tick))
    (set! output (collect-data-from-OUT-ports (network-out-ports network) final))

    (remember! page path final)
    (set-instance-tick! page path (+ 1 tick))

    ;; the close: commit only after the whole step has succeeded
    (flush-pending! page)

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
;; NOW0    NOW-make           a declared IN port has no input
;; NOW1    NOW-get-port-data  unbound name
;; NOW2    NOW-make           an input no IN port declares, or given twice
;; STORE1  get-previous       port-direction must be 'IN or 'OUT
;; STORE2  get-previous       bad port: undeclared, or read before any past
;; STORE3  step-network       a step inside a step
;; STORE4  network-make,      a step is running: no construction,
;;         reset-store!       no reset, until the close
;;

;; ----------------------------------------------------------------------------- raise-error
;;
(define (raise-error code message . irritants)
  (apply throw code message irritants))


;; ----------------------------------------------------------------------------- NOW-make-validate
;;
(define (NOW-make-validate in-ports inputs)

  (when (has-duplicate? (map car inputs))
    (raise-error 'NOW2 "an input appears twice" (map car inputs)))
  
  (for-each (lambda (p)
              (let ((kv (assq p inputs)))
                (unless kv
                  (raise-error 'NOW0 "network has a missing IN-port" p))
                )) in-ports)
  (for-each (lambda (kv)
              (unless (memq (car kv) in-ports)
                (raise-error 'NOW2 "an input no IN port declares" (car kv))))
            inputs)
  )


;; ---------------------------------------------------------------------------- node-make-validate
;;
(define (node-make-validate name proc in-ports out-ports)

  (when (or (eq? name #f)
            (eq? in-ports #f)
            (eq? out-ports #f))
    (raise-error 'NODE0 "bad node-make" name))

  (when (not (symbol? name))
    (raise-error 'NODE0 "node-make: name must be a symbol" name))

  (when (not (procedure? proc))
    (raise-error 'NODE0 "node-make: the step must be a procedure" name))

  (unless (every symbol? (append in-ports out-ports))
    (raise-error 'NODE0 "node-make: port names must be symbols" name))

  (when (null? (append in-ports out-ports))
    (raise-error 'NODE1 "node has no ports" name))

  (when (has-duplicate? in-ports)
    (raise-error 'NODE3 "node repeats an IN port" name in-ports))

  (when (has-duplicate? out-ports)
    (raise-error 'NODE3 "node repeats an OUT port" name out-ports))

  (when (not (null? (filter (lambda (p) (memq p out-ports)) in-ports)))
    (raise-error 'NODE3 "node declares a port on both sides" name in-ports out-ports))
  )


;; ------------------------------------------------------------------------- network-make-validate
;;
(define (network-make-validate name in-ports out-ports nodes)

  (when (or (eq? nodes #f)
            (eq? in-ports #f)
            (eq? out-ports #f))
    (raise-error 'NET0 "bad network-make" name))

  (when (not (symbol? name))
    (raise-error 'NET0 "network-make: name must be a symbol" name))

  (unless (every symbol? (append in-ports out-ports))
    (raise-error 'NET0 "network-make: port names must be symbols" in-ports out-ports))

  (when stepping?
    (raise-error 'STORE4 "network-make: a step is running; no construction during an instant"
		 name))

  (for-each (lambda (v)
              (when (not (node? v))
                (raise-error 'NET0 "a nodes list holds nodes and subnets only" v)))
            nodes)
  
  (check-boundary-ports name in-ports out-ports)  
  )


;; ------------------------------------------------------------------------ check-double-writers
;;
(define (check-double-writers name held new)
  (raise-error 'NET1 "wire written twice" name))


;; ------------------------------------------------------------------------- has-duplicate?
;;
(define (has-duplicate? atoms)

  (if (null? atoms)
      #f
      (if (memq (first atoms) (rest atoms))
          #t
          (has-duplicate? (rest atoms)))
      ))

;; ------------------------------------------------------------------------- hash-empty?
;;
(define (hash-empty? table)
  (zero? (hash-fold (lambda (k v n) (+ n 1)) 0 table)))


;; ------------------------------------------------------------------------- drop-paths
;; a new table without every path that begins with one name.  paths
;; begin with their toplevel's name, so one name is one tree
;;
(define (drop-paths table name)

  (let ((out (make-hash-table 200))
	)
    (hash-for-each (lambda (path value)
                     (unless (eq? (car path) name)
                       (hash-set! out path value)))
                   table)
    out))
