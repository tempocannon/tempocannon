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
;;; Study No. 5: local state
;;;
;;; a node may declare locals: names that never leave the node.  a
;;; local holds one value per instant, like a port; the node writes it
;;; every instant, and the store remembers it.  a local is not a wire:
;;; no other node reads it, no network sees it, and the schedule
;;; ignores it.
;;;
;;; the node declares its locals; the STORE keeps them.  the procedure
;;; stays pure: it is handed the last value of each local in PREV,
;;; under (LOCAL . name), and returns each local's new value.
;;;
;;; one flat list: a node returns one value per declared name, in
;;; declaration order; its OUT ports first, then its locals.  to keep a
;;; local unchanged, return its previous value.  a local is seeded like
;;; an OUT port, under first?: there are no declared initial values, so
;;; PREV stays whole, or empty.
;;;
;;; a leaf that declares locals is an instance: its locals live in
;;; INSTANCES at the leaf's own address, the network's path with the
;;; leaf's index appended.  the index is the leaf's place among the
;;; network's declared nodes, the same component a subnet's address
;;; uses; one index is one placement, so a leaf's address and a
;;; subnet's address never collide.  the leaf keeps no tick and no
;;; identity-token of its own: it runs on its network's tick, and the
;;; record that holds it answers for it.
;;;
;;; a network declares no locals: its inner wires are its locals.
;;;
;;; locals do NOT break a wiring cycle: every declared IN port is still
;;; read from NOW before the body runs.
;;;
;;; a port is a name
;;; a local is a name
;;; time is an argument
;;; the node owns nothing
;;; a network is a node
;;;
;;; from Study No. 4: a network placed inside another network is a
;;; node: the placement is called a subnet.  the subnet declares the
;;; ports the parent sees: the network's own names, or aliases given
;;; position for position; the parent wires the alias, the network
;;; keeps its own names.  the child runs one instant of its own inside
;;; the parent's instant: its own slots, its own tick, its own past, at
;;; its own address.
;;;
;;; an address is a path: the toplevel's name, then the index of each
;;; subnet down the tree, and last, for a leaf that keeps locals, the
;;; leaf's index; derived, not issued.
;;;
;;; construction derives the run order from the wiring
;;; itself, the Wrath of Kahn: start from the boundary's IN ports and
;;; repeatedly take the first entry whose IN ports are all available.
;;; the schedule is a list of entries, (index . node); the index is the
;;; address component the run threads down.  no ready entry while
;;; entries remain: an unbroken loop in the declared wiring, rejected.
;;;
;;; STORE. what survives the instant.
;;; hashes keyed by path:
;;;
;;;   INSTANCES   path -> (name -> value)   one instance's slots: the
;;;                                         last value each wire carried,
;;;                                         or each local held
;;;   TICKS       path -> count             one instance's clock
;;;   IDENTITY-TOKENS
;;;               path -> identity-token    the record each instance
;;;                                         was issued against
;;;
;;; every step compares identity-tokens, once at the toplevel and once per
;;; subnet it runs: a name whose slots were written by a different
;;; record is rejected; the name moved.  reset the store, or rename
;;; the new record.
;;;
;;; a page:  one step has one close.  the instant writes nowhere but
;;; its page:
;;;
;;;   page.slots     path -> (name -> value)   the values of this instant
;;;   page.ticks     path -> count             the counts of this instant
;;;   page.identity-tokens
;;;                  path -> identity-token   the identity-tokens of this instant
;;;
;;; CLOSE.  while the instant runs, nothing writes to the STORE. once
;;; the run is complete, the close copies the committed hashes, merges
;;; the page into the copies, and swaps the whole store in ONE
;;; assignment. the committed state is never half-written.
;;;
;;; one instant of a network:
;;; NOW-make, seeds the present with the caller's inputs
;;; step-nodes, runs the schedule, in the order construction derived
;;; collect-data-from-OUT-ports, harvests the boundary's OUT ports
;;;
;;; the close is not part of the instant: whoever opened the page
;;; flushes it, and only the toplevel opens one
;;;
;;; at the boundary, (name . value) pairs go in, keyed by the in-ports,
;;; and come back, keyed by the out-ports.  nothing survives to the
;;; next instant but the store.
;;;
;;; a rule: nothing on a wire is ever copied!  a wire value is data:
;;; pairs, vectors, strings, atoms, built by construction.  no
;;; procedure, port, or record rides a wire, and no one mutates a value
;;; once it is built: not the caller who passes it in, not the node
;;; that wrote it, not the node that reads it.
;;;
;;; a local's value is data under the same law.
;;;
;;; values are passed by reference: the boundary, IN read, OUT write,
;;; local write, PREV, the network's return, the store entries. sharing IS copying, 
;;; because the values do not change.  the store's history is final.
;;; a cycle is unrepresentable: building one requires mutation.
;;; however, not making copies means a node could break this law and rewrite
;;; the past silently.  DON'T DO THIS.
;;;

(use-modules (srfi srfi-1)
             (srfi srfi-9))

(define rest cdr)


;; ----------------------------------------------------------------------------- NOW-make
;; make a hash and seed it with in-ports and inputs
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
;; path is where the error happened: an unbound name reads the same
;; at any depth, so the error carries the place
;;
(define (NOW-get-port-data now name path)

  (let ((pair (NOW-get now name))
        )
    (if pair
        (rest pair)
        (raise-error 'NOW1 "unbound name" (show-path path) name))
    ))


;; ----------------------------------------------------------------------------- <node>
;;
(define-record-type <node>

  (node-make-node name in-ports out-ports locals step net)
  node?
  (name      node-name)             ;; sym
  (in-ports  node-in-ports)         ;; (sym ...)
  (out-ports node-out-ports)        ;; (sym ...)
  (locals    node-locals)           ;; (sym ...) names that never leave the node
  (step      node-step)             ;; proc: (inputs prev first? tick) -> (outs ... locals ...)
  (net       node-net))             ;; <network>, or #f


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
(define (read-IN-ports ports now path)

  (if (null? ports)
      '()
      (cons (NOW-get-port-data now (first ports) path)
            (read-IN-ports (rest ports) now path)))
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


;; ----------------------------------------------------------------------------- leaf-address
;; the leaf's own address: the network's path, then the leaf's index
;;
(define (leaf-address path entry)
  (append path (list (first entry))))


;; ----------------------------------------------------------------------------- remember-locals!
;; queue the leaf's locals in its own page entry.  a leaf without
;; locals queues nothing: it is not an instance
;;
(define (remember-locals! page address locals vals)

  (for-each (lambda (name value)
              (hash-set! (page-entry page address) name value)
              ) locals vals)
  )


;; ----------------------------------------------------------------------------- step-leaf
;; one flat list comes back: one value per OUT port, then one per local
;;
(define (step-leaf page path entry NOW tick)

  (let* ((node       (rest entry))
         (name       (node-name node))
         (in-ports   (node-in-ports node))
         (out-ports  (node-out-ports node))
         (locals     (node-locals node))
         (out-length (length out-ports))
         (node-proc  (node-step node))
         (address    (leaf-address path entry))         ;; the address, derived
         (PREV       (make-PREV path address node))     ;; node's past
         (first?     (hash-empty? PREV))
         (inputs     (read-IN-ports in-ports NOW path))
         (results     #f)
         (good-length #f)
         )

    (set! results (node-proc inputs PREV first? tick)) ;; run !
    (set! good-length (and (list? results)
                           (= (length results) (+ out-length (length locals)))))

    (if good-length
        (begin
          (remember-locals! page address locals (drop results out-length))
          (write-to-OUT-ports out-ports (take results out-length) NOW))
        (raise-error 'NODE2 "node returned the wrong number of values" name out-ports locals results) )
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

  (network-make-network name in-ports out-ports declared nodes wires identity-token)
  network?
  (name      network-name)       ;; sym
  (in-ports  network-in-ports)   ;; (sym ...)
  (out-ports network-out-ports)  ;; (sym ...)
  (declared  network-declared)   ;; (node ...) the author's entries: the path components
  (nodes     network-nodes)      ;; ((i . node) ...) the DERIVED schedule
  (wires     network-wires)      ;; hash name -> <wire>
  (identity-token network-identity-token))   ;; eq?-unique tag: the freeze rule, checked


;; ----------------------------------------------------------------------------- network-make
;;
(define* (network-make name #:key in-ports out-ports nodes)

  (network-make-validate name in-ports out-ports nodes)

  (let ((wires (build-wires in-ports out-ports nodes))
	)
    (check-reads wires)
    (check-out-ports out-ports wires)
    (check-in-ports in-ports wires)

    (let* ((entries (map cons (iota (length nodes)) nodes))  ;; the declared entries
           (ordered  (schedule in-ports entries '())))       ;; the derived schedule

      (network-make-network name in-ports out-ports entries ordered wires (fresh-identity-token))
      )))


;; ----------------------------------------------------------------- collect-data-from-OUT-ports
;;
(define (collect-data-from-OUT-ports ports now path)

  (if (null? ports)
      '()
      (cons (cons (first ports)
		  (NOW-get-port-data now (first ports) path)) 
            (collect-data-from-OUT-ports (rest ports) now path)) ;; recurse
      ))


;; ----------------------------------------------------------------------------- step-node
;;
(define (step-node page path entry now tick)

  (if (node-net (rest entry))
      (step-subnet page path entry now)
      (step-leaf page path entry now tick)
      ))


;; ----------------------------------------------------------------------------- step-nodes
;;
(define (step-nodes page path entries NOW tick)

  (if (null? entries)
      NOW
      (step-nodes page
                  path
                  (rest entries)
                  (step-node page path (first entries) NOW tick)
                  tick)
      ))


;; ----------------------------------------------------------------------------- step-network
;; this is the public API
;;
;; one instant of a network.  the page is opened and closed by
;; network-step: every change the whole run makes goes into the page,
;; and the close commits them in ONE assignment
;;
;; a step may not run inside a step: one instant, one close.
;; a nested step is rejected rather than allowed to commit in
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
      (lambda () (set! stepping? #f)))
    ))


;; ----------------------------------------------------------------------------- THE STORE
;; the program's mutable root. what survives the instant
;;
(define-record-type <store>

  (make-store instances ticks identity-tokens)
  store?
  (instances store-instances)               ;; path -> (name -> value)
  (ticks     store-ticks)                   ;; path -> count
  (identity-tokens store-identity-tokens))  ;; path -> identity-token


(define (fresh-store)
  (make-store (make-hash-table 200)
              (make-hash-table 200)
              (make-hash-table 200)))


(define STORE (fresh-store))


;; ------------------------------------------------------------------------- <page>
;; the instant's ledger. it belongs to ONE step: the step opens it,
;; fills it, and the close merges it into the store.  a page is
;; not a second store, and nobody reads it
;;
(define-record-type <page>

  (make-page slots ticks identity-tokens)
  page?
  (slots page-slots)                        ;; path -> (name -> value)
  (ticks page-ticks)                        ;; path -> count
  (identity-tokens page-identity-tokens))   ;; path -> identity-token


(define (open-page)
  (make-page (make-hash-table 200)
             (make-hash-table 200)
             (make-hash-table 200)))


;; --------------------------------------------------------------------------- instance-slots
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


;; ------------------------------------------------------------------------- node-local-keys
;; every (LOCAL . name) the node declares
;;
(define (node-local-keys node)

  (map (lambda (l)
		 (cons 'LOCAL l)
		 ) (node-locals node))
  )


;; ----------------------------------------------------------------------------- make-PREV
;; THIS node's past: one entry for each port the node declares, from
;; the slots of the instance that holds it, and one for each local,
;; from the slots at the leaf's own address.  whole, or empty.
;;
(define (make-PREV path address node)

  (let* ((port-keys  (node-port-keys node))
		 (local-keys (node-local-keys node))
		 (keys       (append port-keys local-keys))
		 (slots      (instance-slots path))       ;; the network's wires
		 (own        (instance-slots address))    ;; the leaf's locals
		 (handles    (append (map (lambda (k)
									(hash-get-handle slots (rest k))
									) port-keys)
							 (map (lambda (k)
									(hash-get-handle own (rest k))
									) local-keys)))
		 )
    (if (memq #f handles)
        (make-hash-table)
        (let ((prev (make-hash-table))
              )
          (for-each (lambda (key handle)
                      (hash-set! prev key (rest handle))
		      ) keys
			handles)
          prev))
    ))


;; ----------------------------------------------------------------------------- get-previous
;;
(define (get-previous PREV port-direction sym)

  (when (not (memq port-direction '(IN OUT LOCAL)))
    (raise-error 'STORE1 "get-previous: port-direction must be 'IN, 'OUT or 'LOCAL" port-direction))

  (let ((handle (hash-get-handle PREV (cons port-direction sym))))
    (if handle
        (rest handle)
        (raise-error 'STORE2 "get-previous: bad port or local" port-direction sym))
    ))


;; ----------------------------------------------------------------------------- remember!
;; queue every value NOW holds in the instance's own page
;;
(define (remember! page path now)
  (hash-for-each (lambda (name value)
                   (hash-set! (page-entry page path) name value))
                 now)
  )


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


;; ------------------------------------------------------------------------- entry-get
;; the entry at path, or #f.  a pure read: the table is untouched
;;
(define (entry-get table path)

  (let ((handle (hash-get-handle table path))
	)
    (and handle
         (rest handle))
    ))


;; ------------------------------------------------------------------------- entry-add!
;; a fresh, empty entry, inserted at path.  the one write:
;; call it only when a new entry is meant to exist
;;
(define (entry-add! table path)

  (let ((entry (make-hash-table))
	)
    (hash-set! table path entry)
    entry
    ))


;; ------------------------------------------------------------------------- flush-pending!
;; close: copy the committed tables, merge the page into the
;; copies, and swap the whole store in ONE assignment
;;
(define (flush-pending! page)

  (let ((new-instances       (copy-entries (store-instances        STORE)))
        (new-ticks           (copy-table   (store-ticks           STORE)))
        (new-identity-tokens (copy-table   (store-identity-tokens STORE)))
	)
    (hash-for-each (lambda (path entry)
                     (let ((slots (or (entry-get new-instances path)
                                      (entry-add! new-instances path)))
                           )
                       (hash-for-each (lambda (name value)
                                        (hash-set! slots name value))
                                      entry)))
                   (page-slots page))
    
    (hash-for-each (lambda (path t)
                     (hash-set! new-ticks path t)
		     ) (page-ticks page))

    (hash-for-each (lambda (path v)
                     (hash-set! new-identity-tokens path v)
		     ) (page-identity-tokens page))

    (set! STORE (make-store new-instances new-ticks new-identity-tokens))
    ))


;; ------------------------------------------------------------------------- reset-store!
;;
(define* (reset-store! #:optional name)

  (when stepping?
    (raise-error 'STORE4 "reset-store!: a step is running; no reset during an instant"))

  (if name
      (set! STORE (make-store (drop-paths (store-instances        STORE) name)
                              (drop-paths (store-ticks            STORE) name)
                              (drop-paths (store-identity-tokens  STORE) name)))
      (set! STORE (fresh-store)))
  )


;; ------------------------------------------------------------------------- stepping?
(define stepping? #f)


;; ----------------------------------------------------------------------------- run-instant
;; THE PROTOCOL.  one instant of any network, at any depth.
;;
;; the machine's side:
;;   serve the record at `path`: the identity-token checked, the tick
;;   read once, the derived schedule run once, every effect queued on
;;   the caller's page.  the STORE is untouched.
;;
;; the caller's side:
;;   - inputs: (name . value) pairs, keyed by the net's OWN in-ports,
;;     complete, no extras.  the host discharges this duty at run
;;     time; a parent discharges it at construction.
;;   - a page: opened by the outermost caller, threaded down.
;;     possession of the page is the right to queue effects.
;;
;; returns: (name . value) pairs, keyed by the net's own out-ports.
;; the close is NOT part of the protocol: whoever opened the page
;; flushes it.
;;
(define (run-instant page path net inputs)

  (check-identity-token! path net)              ;; the name serves its record

  (let* ((tick   (instance-tick path))          ;; the instant, read once
         (NOW    (NOW-make (network-in-ports net) inputs))
         (final  (step-nodes page path (network-nodes net) NOW tick))
         (output (collect-data-from-OUT-ports (network-out-ports net) final path))
         )

    (remember! page path final)
    (set-instance-tick! page path (+ 1 tick))
    (set-page-identity-token! page path (network-identity-token net))

    output
    ))


;; ----------------------------------------------------------------------------- network-step
;; notice the name reversal: network<->step
;; the toplevel caller: opens the page, serves the ONE protocol to the
;; network at its own address, and closes.  this is the only place a
;; page is opened or flushed
;;
(define (network-step network path inputs)

  (let* ((page   (open-page))              ;; this step's page
         (output (run-instant page path network inputs))
         )

    ;; close: commit only after the whole step has succeeded
    (flush-pending! page)

    output
    ))


;; ----------------------------------------------------------------------------- fresh-identity-token
;; the record each instance was issued against
;;
(define (fresh-identity-token)
  (list 'identity-token))


;; --------------------------------------------------------------------------- set-page-identity-token!
;; queue the instance's identity-token
;;
(define (set-page-identity-token! page path v)
  (hash-set! (page-identity-tokens page) path v))


;; ------------------------------------------------------------------------- check-identity-token!
;; the store's identity-token at this path against the record's own
;;
(define (check-identity-token! path net)

  (let ((handle (hash-get-handle (store-identity-tokens STORE)
				 path))
	)
    (when (and handle
               (not (eq? (rest handle) (network-identity-token net))))
      (raise-error 'STORE5 "the store holds entries from a different record at this path"
             (show-path path)
             (network-name net)))
    ))


;; ----------------------------------------------------------------------------- all-available?
;; every name the node reads is already available this instant
;;
(define (all-available? ins available)

  (if (null? ins)
      #t
      (if (memq (car ins) available)
          (all-available? (cdr ins) available)
          #f)))


;; ----------------------------------------------------------------------------- ready
;; the first ready ENTRY, or #f.  entries are (index . node): the
;; index is the address component the run will thread
;;
(define (ready available entries)

  (if (null? entries)
      #f
      (if (all-available? (node-in-ports (rest (car entries))) available)
          (car entries)
          (ready available (cdr entries)))))


;; ----------------------------------------------------------------------------- remove-entry
;; the list without this entry
;;
(define (remove-entry entry entries)

  (if (null? entries)
      '()
      (if (eq? entry (car entries))
          (cdr entries)
          (cons (car entries) (remove-entry entry (cdr entries))))))


;; ----------------------------------------------------------------------------- schedule
;; the Wrath of Kahn.  start with the network's
;; in-ports; repeatedly take the first ready entry and add its
;; out-ports to the available set.  the schedule is a list of entries,
;; so the run can thread the path: the index is the address.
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
            (raise-error 'NET4 "unbroken loop" (map (lambda (r) (node-name (rest r))) entries))
        )
      )))

  
;; ----------------------------------------------------------------------------- subnet
;; a network placed inside another network: the parent sees the
;; subnet's ports, the child keeps its own names
;;
(define* (subnet name net #:key in-ports out-ports)

  (when (or (not (symbol? name))
            (not (network? net)))
    (raise-error 'SUBNET0 "bad subnet" name net))

  (let ((ins  (if in-ports  in-ports  (network-in-ports net)))
        (outs (if out-ports out-ports (network-out-ports net)))
        )

    (unless (every symbol? ins)
      (raise-error 'SUBNET3 "subnet: IN aliases must be symbols" name ins))
    
    (unless (every symbol? outs)
      (raise-error 'SUBNET3 "subnet: OUT aliases must be symbols" name outs))

    (when (not (= (length ins) (length (network-in-ports net))))
      (raise-error 'SUBNET1 "subnet: IN aliases do not match the network's IN ports"
             name ins (network-in-ports net)))

    (when (not (= (length outs) (length (network-out-ports net))))
      (raise-error 'SUBNET1 "subnet: OUT aliases do not match the network's OUT ports"
             name outs (network-out-ports net)))

    (when (has-duplicate? ins)
      (raise-error 'SUBNET2 "subnet repeats an IN alias" name ins))

    (when (has-duplicate? outs)
      (raise-error 'SUBNET2 "subnet repeats an OUT alias" name outs))

    (when (not (null? (filter (lambda (p) (memq p outs)) ins)))
      (raise-error 'SUBNET2 "subnet declares a port on both sides" name ins outs))

    (node-make-node name ins outs '() #f net)   ;; no locals: its inner wires are its locals
    ))


;; ----------------------------------------------------------------------------- step-subnet
;; the child runs one instant of its own, at its own address.
;; a subnet is an alias adapter and nothing more: it translates the
;; parent's aliases into the child's own names on the way in, and the
;; child's own names back into aliases on the way out.  the machine
;; never sees an alias.
;;
(define (step-subnet page path entry NOW)

  (let* ((sub        (rest entry))
         (net        (node-net sub))
         (ins        (network-in-ports net))
         (outs       (network-out-ports net))
         (values     (read-IN-ports (node-in-ports sub) NOW path))
         (inputs     (map cons ins values))
         (child-path (append path (list (first entry))))   ;; the address, derived
         (output     (run-instant page child-path net inputs))
         )

    (write-to-OUT-ports (node-out-ports sub)
                        (map rest output)
                        NOW)
    ))


;; ERRORS
;; NODE0   node-make          bad node-make: a #f name, port list or
;;                            locals list, a locals list that is not
;;                            a list, a non-symbol name, port name or
;;                            local, or a step that is not a procedure
;; NODE1   node-make          node has no ports
;; NODE2   step-leaf          node returned the wrong number of values:
;;                            not a list, or not one value per OUT
;;                            port then one per local
;; NODE3   node-make          a name appears more than once in one
;;                            node's ports and locals
;; NET0    network-make         bad network-make: a #f argument, or a
;;                              non-symbol name or port name
;; NET1    check-double-writers wire written twice
;; NET2    check-reads          a name read but never written
;; NET3    check-out-ports      an out-port nobody writes
;; NET4    schedule             unbroken loop
;; NET5    check-boundary-ports the boundary repeats a port on one side
;; NET6    check-nodes          a node is listed twice
;; NET8    check-in-ports       a declared IN nobody reads
;; SUBNET0 subnet               bad subnet: a non-symbol name, or a
;;                              record that is not a network
;; SUBNET1 subnet               aliases do not match the net's ports
;; SUBNET2 subnet               an alias appears more than once in one subnet's ports
;; SUBNET3 subnet               an alias is not a symbol
;; NOW0    NOW-make             a declared IN port has no input
;; NOW1    now-get-port-data    unbound name, at a path
;; NOW2    NOW-make             an input no IN port declares, or given twice
;; STORE1  get-previous         port-direction must be 'IN, 'OUT or 'LOCAL
;; STORE2  get-previous         bad port or local: undeclared, or read
;;                              before any past
;; STORE3  step-network         a step inside a step
;; STORE4  network-make,        a step is running: no construction,
;;         reset-store!         no reset, until the close
;; STORE5  check-identity-token!  an entry was issued against a different
;;                                record: the name moved.  reset, or rename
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
(define (node-make-validate name proc in-ports out-ports locals)

  (when (or (eq? name #f)
            (eq? in-ports #f)
            (eq? out-ports #f)
            (eq? locals #f))
    (raise-error 'NODE0 "bad node-make" name))

  (when (not (symbol? name))
    (raise-error 'NODE0 "node-make: name must be a symbol" name))

  (when (not (procedure? proc))
    (raise-error 'NODE0 "node-make: the step must be a procedure" name))

  (unless (every symbol? (append in-ports out-ports))
    (raise-error 'NODE0 "node-make: port names must be symbols" name))

  (unless (list? locals)
    (raise-error 'NODE0 "node-make: locals must be a list" name locals))

  (unless (every symbol? locals)
    (raise-error 'NODE0 "node-make: locals must be symbols" name locals))

  (when (has-duplicate? locals)
    (raise-error 'NODE3 "node repeats a local" name locals))

  (when (not (null? (filter (lambda (l) (memq l (append in-ports out-ports))) locals)))
    (raise-error 'NODE3 "a local shares a name with a port" name locals))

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

  (when stepping?
    (raise-error 'STORE4 "network-make: a step is running; no construction during an instant"
           name))

  (when (or (eq? nodes #f)
            (eq? in-ports #f)
            (eq? out-ports #f))
    (raise-error 'NET0 "bad network-make" name))

  (when (not (symbol? name))
    (raise-error 'NET0 "network-make: name must be a symbol" name))

  (unless (every symbol? (append in-ports out-ports))
    (raise-error 'NET0 "network-make: port names must be symbols" in-ports out-ports))

  (for-each (lambda (v)
              (when (not (node? v))
                (raise-error 'NET0 "a nodes list holds nodes and subnets only" v)))
            nodes)

  (check-boundary-ports name in-ports out-ports)
  (check-nodes name nodes)
  )


;; ------------------------------------------------------------------------ check-double-writers
;;
(define (check-double-writers name held new)
  (raise-error 'NET1 "wire written twice" name))


;; ----------------------------------------------------------------------------- check-reads
;;
(define (check-reads wires)

  (hash-for-each (lambda (name w)
                   (let ((node-readers (filter (lambda (r)
                                                 (not (eq? (car r) 'BOUNDARY)))
                                                 (wire-readers w)))
                         )
                     (when (and (not (null? node-readers))
                                (not (wire-writer w)))
                       (raise-error 'NET2 "a name read but never written" name))
                     ))
                 wires)
  )


;; ----------------------------------------------------------------------------- check-out-ports
;; every declared network output must be written by someone: a node,
;; or the boundary itself
;;
(define (check-out-ports out-ports wires)

  (for-each (lambda (p)
              (let ((w (wire-get wires p))
                    )
                (when (or (not w)
                          (not (wire-writer w)))
                  (raise-error 'NET3 "an out-port nobody writes" p))
                ))
            out-ports)
  )


;; ------------------------------------------------------------------------- check-in-ports
;; the inverse of check-out-ports: a declared IN that nobody reads is
;; dead weight -- the caller must supply it (NOW0) and nothing ever
;; sees the value.  a pass-through wire reads itself at the OUT side,
;; so it passes.  the wire table already knows
;;
(define (check-in-ports in-ports wires)

  (for-each (lambda (p)
              (let ((w (wire-get wires p))
                    )
                (when (null? (wire-readers w))
                  (raise-error 'NET8 "a declared IN port nobody reads" p))
                ))
            in-ports)
  )


;; ------------------------------------------------------------------------ check-boundary-ports
;; each side may repeat nothing within itself.  one name on BOTH sides
;; is not a repeat: it is a pass-through wire; the boundary writes
;; it at the IN side and reads it at the OUT side
;;
(define (check-boundary-ports name in-ports out-ports)

  (when (has-duplicate? in-ports)
    (raise-error 'NET5 "the boundary repeats an IN port" name in-ports))

  (when (has-duplicate? out-ports)
    (raise-error 'NET5 "the boundary repeats an OUT port" name out-ports))
  )


;; ------------------------------------------------------------------------ check-nodes
;; the same record may stand under many parents: one driving path per
;; PLACEMENT.  what is rejected is the same record twice in one entry --
;; one owner's entry cannot hold one place twice
;;
(define (check-nodes name nodes)

  (if (null? nodes)
      #t
      (begin
        (when (memq (first nodes) (rest nodes))
          (raise-error 'NET6 "a node is listed twice" name (node-name (first nodes))))
        (check-nodes name (rest nodes))) ;; recurse
      ))


;; ------------------------------------------------------------------------- has-duplicate?
;;
(define (has-duplicate? atoms)

  (if (null? atoms)
      #f
      (if (memq (first atoms) (rest atoms))
          #t
          (has-duplicate? (rest atoms)))
      ))


;; ------------------------------------------------------------------------- show-path
;; for error messages: the place, read by a human
;;
(define (show-path path)

  (if (null? path)
      ""
      (let ((here (if (symbol? (car path))
                      (symbol->string (car path))
                      (number->string (car path)))))
        (if (null? (cdr path))
            here
            (string-append here "/" (show-path (cdr path))))
        )))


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
