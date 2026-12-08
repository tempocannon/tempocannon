;; sketch for 6:  mount
;;;
;;; a node's port names are its own: formals, invisible outside the
;;; node.  a network names its wires: the words its mounts speak.  a
;;; mount seats a node or network in a network, and binds the
;;; component's formals to the network's wires
;;;

(use-modules (srfi srfi-1)
             (srfi srfi-9))

(define rest cdr)


;; ----------------------------------------------------------------------------- NOW-make
;; make a hash and seed it with in-ports and inputs
;;
(define (NOW-make in-ports inputs)

  (NOW-make-validate in-ports inputs)   ;; raises on bad input

  (let ((now (make-hash-table))
        )
    (for-each (lambda (p)
		(let ((kv (assq p inputs))
		      )
		  (hash-set! now p (rest kv))  ;; shared, not copied: THE LAW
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

  (node-make-node name in-ports out-ports locals step)
  node?
  (name      node-name)             ;; sym
  (in-ports  node-in-ports)         ;; (sym ...) formals, invisible outside the node
  (out-ports node-out-ports)        ;; (sym ...)
  (locals    node-locals)           ;; (sym ...) names that never leave the node
  (step      node-step))            ;; proc: (inputs prev first? tick) -> (outs ... locals ...)


;; ----------------------------------------------------------------------------- node-make
;;
(define* (node-make name proc #:key in-ports out-ports (locals '()))

  (node-make-validate name proc in-ports out-ports locals)   ;; raises on bad input

  (node-make-node name
		  in-ports
		  out-ports
		  locals
		  proc)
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
;; one value per OUT formal; a formal feeds every wire it is bound
;; to, and every wire holds the same value: THE LAW
;;
(define (write-to-OUT-ports m formals values now)

  (if (null? formals)
      now
      (write-to-OUT-ports m
                          (rest formals)
                          (rest values)
                          (write-formal m (first formals) (first values) now))
      ))


;; -------------------------------------------------------------------------- write-formal
;; one formal's value to every wire it is bound to
;;
(define (write-formal m formal value now)

  (for-each (lambda (b)
              (when (eq? (car b) formal)
                (NOW-add-to-now now (rest b) value))  ;; shared, not copied: THE LAW
              ) (mount-bind-out m))
  now)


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
              (hash-set! (page-entry page address) name value)  ;; shared, not copied: THE LAW
              ) locals vals)
  )


;; ----------------------------------------------------------------------------- step-leaf
;; one flat list comes back: one value per OUT port, then one per local
;;
(define (step-leaf page path entry NOW tick)

  (let* ((m         (rest entry))
         (node      (mount-comp m))
         (name      (node-name node))
         (in-ports  (node-in-ports node))
         (out-ports (node-out-ports node))
         (locals    (node-locals node))
         (out-length (length out-ports))
         (node-proc (node-step node))
         (address   (leaf-address path entry))         ;; the address, derived
         (PREV      (make-PREV path address m))        ;; node's past
         (first?    (hash-empty? PREV))
         (inputs    (read-IN-ports (mount-in-wires m in-ports) NOW path))
         (results     #f)
         (good-length #f)
         )

    (set! results (node-proc inputs PREV first? tick)) ;; run !
    (set! good-length (and (list? results)
                           (= (length results) (+ out-length (length locals)))))

    (if good-length
        (begin
          (remember-locals! page address locals (drop results out-length))
          (write-to-OUT-ports m out-ports (take results out-length) NOW))
        (raise-error 'NODE2 "node returned the wrong number of values" name out-ports locals results) )
    ))


;; ----------------------------------------------------------------------------- <wire>
;; a named channel in a network: every mount that reads and writes it
;;
(define-record-type <wire>

  (wire-make-wire name writer readers)
  wire?
  (name    wire-name)                   ;; sym
  (writer  wire-writer  wire-writer!)   ;; (mount . out-formal)
  (readers wire-readers wire-readers!)) ;; ((mount . in-formal) ...)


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
(define (build-wires declared-wires in-ports out-ports mounts)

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

    ;; MOUNTS: every binding speaks a word of this network: a declared
    ;; wire, or a boundary port
    (for-each (lambda (m)
                (for-each (lambda (b)
                            (when (not (memq (rest b) (append declared-wires in-ports out-ports)))
                              (raise-error 'NET7 "a binding names a wire the network does not declare"
                                    (mount-word m) (rest b)))
                            ) (append (mount-bind-in m) (mount-bind-out m)))
                ) mounts)

    ;; MOUNTS: IN formals
    (for-each (lambda (m)
                (for-each (lambda (b)
                            (wire-add-reader wires (rest b) (cons m (car b)))
                            ) (mount-bind-in m))
                ) mounts)

    ;; MOUNTS: OUT formals -- one formal may feed several wires; every
    ;; wire holds the same value: THE LAW
    (for-each (lambda (m)
                (for-each (lambda (b)
                            (wire-add-writer wires (rest b) (cons m (car b)))
                            ) (mount-bind-out m))
                ) mounts)
    wires
    ))


;; ----------------------------------------------------------------------------- <mount>
;; a node or network seated in a network: the record of one placement.
;; the seated component's port names are its own; the bind lists say
;; what feeds what.  the word is the authoring name, unique in one
;; network; the index -- not the word -- is the address
;;
;;   bind-in   ((formal . wire) ...)  every IN formal, exactly once
;;   bind-out  ((formal . wire) ...)  every OUT formal, once or more;
;;                                    one formal may feed several
;;                                    wires: fan-out
;;
(define-record-type <mount>

  (mount-make-mount word comp bind-in bind-out)
  mount?
  (word     mount-word)         ;; sym
  (comp     mount-comp)         ;; <node> or <network>: the seated component
  (bind-in  mount-bind-in)      ;; ((formal . wire) ...)
  (bind-out mount-bind-out))    ;; ((formal . wire) ...)


;; ----------------------------------------------------------------------------- mount
;; the author's word
;;
(define* (mount word comp #:key bind-in bind-out)

  (mount-make-validate word comp bind-in bind-out)   ;; raises on bad input

  (mount-make-mount word comp bind-in bind-out)
  )


;; ------------------------------------------------------------------------- component-in-ports
;; the seated component's IN formals, whichever kind of record it is
;;
(define (component-in-ports c)
  (if (network? c) (network-in-ports c) (node-in-ports c)))


;; ------------------------------------------------------------------------- component-out-ports
;;
(define (component-out-ports c)
  (if (network? c) (network-out-ports c) (node-out-ports c)))


;; ------------------------------------------------------------------------- mount-in-wire
;; the wire an IN formal reads: the mount's binding
;;
(define (mount-in-wire m formal)
  (rest (assq formal (mount-bind-in m))))


;; ------------------------------------------------------------------------- mount-in-wires
;; the mount's IN wires, in the component's own order: one wire per
;; formal, for read-IN-ports
;;
(define (mount-in-wires m formals)
  (map (lambda (p) (mount-in-wire m p)) formals))


;; ------------------------------------------------------------------------- mount-bound-wire
;; the wire a port's past lives in: an IN formal from bind-in, an OUT
;; formal from the first binding in bind-out -- a fan-out formal feeds
;; several wires the same value, so the first holds the node's past
;;
(define (mount-bound-wire m formal)
  (rest (or (assq formal (mount-bind-in m))
            (assq formal (mount-bind-out m)))))


;; ------------------------------------------------------------------------- mount-read-wires
;; every wire the mount reads, in binding order -- membership only:
;; the schedule asks whether a wire is available, not where it sits
;;
(define (mount-read-wires m)
  (map rest (mount-bind-in m)))


;; ------------------------------------------------------------------------- mount-write-wires
;; every wire the mount writes
;;
(define (mount-write-wires m)
  (map rest (mount-bind-out m)))


;; ----------------------------------------------------------------------------- <network>
;;
(define-record-type <network>

  (network-make-network name in-ports out-ports declared-wires declared ordered wires identity-token)
  network?
  (name      network-name)       ;; sym
  (in-ports  network-in-ports)   ;; (sym ...) the boundary's formals, seen from outside
  (out-ports network-out-ports)  ;; (sym ...)
  (declared-wires network-declared-wires)  ;; (sym ...) the connection's words
  (declared  network-declared)   ;; ((i . mount) ...) the author's entries: the path components
  (ordered   network-ordered)    ;; ((i . mount) ...) the DERIVED schedule
  (wires     network-wires)      ;; hash name -> <wire>
  (identity-token network-identity-token))   ;; eq?-unique tag: the freeze rule, checked


;; ----------------------------------------------------------------------------- network-make
;;
(define* (network-make name #:key in-ports out-ports (wires '()) mounts)

  (network-make-validate name in-ports out-ports wires mounts)   ;; raises on bad input

  (let ((wire-table (build-wires wires in-ports out-ports mounts))
	)
    (check-declared-wires wires wire-table)
    (check-reads wire-table)
    (check-out-ports out-ports wire-table)
    (check-in-ports in-ports wire-table)

    (let* ((entries (map cons (iota (length mounts)) mounts))  ;; the declared entries
           (ordered  (schedule in-ports entries '())))       ;; the derived schedule

      (network-make-network name in-ports out-ports wires entries ordered wire-table (fresh-identity-token))
      )))


;; ----------------------------------------------------------------- collect-data-from-OUT-ports
;;
(define (collect-data-from-OUT-ports ports now path)

  (if (null? ports)
      '()
      (cons (cons (first ports)
		  (NOW-get-port-data now (first ports) path))  ;; shared, not copied: THE LAW
            (collect-data-from-OUT-ports (rest ports) now path)) ;; recurse
      ))


;; ----------------------------------------------------------------------------- step-mount
;;
(define (step-mount page path entry now tick)

  (if (network? (mount-comp (rest entry)))
      (step-child page path entry now)
      (step-leaf page path entry now tick)
      ))


;; ----------------------------------------------------------------------------- step-mounts
;;
(define (step-mounts page path entries NOW tick)

  (if (null? entries)
      NOW
      (step-mounts page
                   path
                   (rest entries)
                   (step-mount page path (first entries) NOW tick)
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
;; the slots of the instance that holds it, through the mount's
;; bindings, and one for each local, from the slots at the leaf's own
;; address.  whole, or empty.
;;
(define (make-PREV path address m)

  (let* ((node       (mount-comp m))
	 (port-keys  (node-port-keys node))
	 (local-keys (node-local-keys node))
	 (keys       (append port-keys local-keys))
	 (slots      (instance-slots path))       ;; the network's wires
	 (own        (instance-slots address))    ;; the leaf's locals
	 (handles    (append (map (lambda (k)
				    (hash-get-handle slots (mount-bound-wire m (rest k)))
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
                      (hash-set! prev key (rest handle))  ;; shared, not copied: THE LAW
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

  (let ((new-instances       (copy-entries (store-instances        STORE)))
        (new-ticks           (copy-table   (store-ticks           STORE)))
        (new-identity-tokens (copy-table   (store-identity-tokens STORE)))
	)

    (hash-for-each (lambda (path entry)
		     (let ((slots (entry-for new-instances path))
			   )
		       (hash-for-each (lambda (name value)
					(hash-set! slots name value)
					) entry))
		     ) (page-slots page))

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
         (final  (step-mounts page path (network-ordered net) NOW tick))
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
;; every wire the mount reads is already available this instant
;;
(define (all-available? ins available)

  (if (null? ins)
      #t
      (if (memq (car ins) available)
          (all-available? (cdr ins) available)
          #f)))


;; ----------------------------------------------------------------------------- ready
;; the first ready ENTRY, or #f.  entries are (index . mount): the
;; index is the address component the run will thread
;;
(define (ready available entries)

  (if (null? entries)
      #f
      (if (all-available? (mount-read-wires (rest (car entries))) available)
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
;; in-ports; repeatedly take the first ready entry and add the wires
;; its OUT formals feed to the available set.  the schedule is a list
;; of entries, so the run can thread the path: the index is the
;; address.
;;
(define (schedule available entries order)

  (if (null? entries)
      order
      (let ((entry (ready available entries))
            )
        (if entry
            (schedule (append (mount-write-wires (rest entry)) available)
                      (remove-entry entry entries)
                      (append order (list entry)))
            (raise-error 'NET4 "unbroken loop" (map (lambda (r) (mount-word (rest r))) entries))
        )
      )))


;; ----------------------------------------------------------------------------- step-child
;; the child runs one instant of its own, at its own address.
;; a mount is an adapter and nothing more: it feeds the child's IN
;; formals from the parent's wires, and writes the child's OUT values
;; back to the parent's wires.  the machine never sees a binding
;;
(define (step-child page path entry NOW)

  (let* ((m        (rest entry))
         (net      (mount-comp m))
         (ins      (network-in-ports net))
         (outs     (network-out-ports net))
         (values   (read-IN-ports (mount-in-wires m ins) NOW path))
         (inputs   (map cons ins values))
         (child-path (append path (list (first entry))))   ;; the address, derived
         (output   (run-instant page child-path net inputs))
         )

    (write-to-OUT-ports m outs (map rest output) NOW)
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
;; MOUNT0  mount              bad mount: a #f word, component or bind
;;                            list, a non-symbol word, a component
;;                            that is not a node or network, a
;;                            binding that is not a (formal . wire)
;;                            pair of symbols
;; MOUNT1  mount              bind-in names an IN formal the
;;                            component does not declare
;; MOUNT2  mount              bind-out names an OUT formal the
;;                            component does not declare
;; MOUNT3  mount              an IN formal not bound exactly once
;; MOUNT4  mount              an OUT formal not bound at all
;; MOUNT5  mount              the same binding appears twice
;; NET0    network-make       bad network-make: a #f argument, a
;;                            non-symbol name or port or wire name,
;;                            a repeated wire, a declared wire that
;;                            is also a boundary port, a mounts list
;;                            that holds something else
;; NET1    check-double-writers wire written twice
;; NET2    check-reads        a name read but never written
;; NET3    check-out-ports,   an out-port or declared wire nobody
;;         check-declared-wires  writes
;; NET4    schedule           unbroken loop
;; NET5    check-boundary-ports the boundary repeats a port on one side
;; NET6    check-mounts       a mount word is used twice
;; NET7    build-wires        a binding names a wire the network
;;                            does not declare
;; NET8    check-in-ports,    a declared IN port or wire nobody reads
;;         check-declared-wires
;; NOW0    NOW-make           a declared IN port has no input
;; NOW1    now-get-port-data  unbound name, at a path
;; NOW2    NOW-make           an input no IN port declares, or given twice
;; STORE1  get-previous       port-direction must be 'IN, 'OUT or 'LOCAL
;; STORE2  get-previous       bad port or local: undeclared, or read
;;                            before any past
;; STORE3  step-network       a step inside a step
;; STORE4  network-make,      a step is running: no construction,
;;         reset-store!       no reset, until the close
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


;; ---------------------------------------------------------------------------- mount-make-validate
;;
(define (mount-make-validate word comp bind-in bind-out)

  (when (or (eq? word #f)
            (eq? comp #f)
            (eq? bind-in #f)
            (eq? bind-out #f))
    (raise-error 'MOUNT0 "bad mount" word))

  (when (not (symbol? word))
    (raise-error 'MOUNT0 "mount: word must be a symbol" word))

  (when (not (or (node? comp) (network? comp)))
    (raise-error 'MOUNT0 "mount: the component must be a node or a network" word comp))

  (unless (every pair? (append bind-in bind-out))
    (raise-error 'MOUNT0 "mount: a binding must be a (formal . wire) pair" word))

  (unless (every symbol?
                 (append (map car bind-in) (map rest bind-in)
                         (map car bind-out) (map rest bind-out)))
    (raise-error 'MOUNT0 "mount: a binding's formal and wire must be symbols" word))

  ;; IN formals: declared, exactly once
  (for-each (lambda (b)
              (when (not (memq (car b) (component-in-ports comp)))
                (raise-error 'MOUNT1 "mount binds an IN formal the component does not declare"
                       word (car b))))
            bind-in)

  (for-each (lambda (f)
              (when (not (= 1 (length (filter (lambda (b) (eq? (car b) f)) bind-in))))
                (raise-error 'MOUNT3 "mount does not bind an IN formal exactly once"
                       word f)))
            (component-in-ports comp))

  ;; OUT formals: declared, at least once.  an OUT formal bound to
  ;; nothing writes no wire, so its past would be empty every instant
  (for-each (lambda (b)
              (when (not (memq (car b) (component-out-ports comp)))
                (raise-error 'MOUNT2 "mount binds an OUT formal the component does not declare"
                       word (car b))))
            bind-out)

  (for-each (lambda (f)
              (unless (assq f bind-out)
                (raise-error 'MOUNT4 "mount leaves an OUT formal unbound" word f)))
            (component-out-ports comp))

  (for-each (lambda (b)
              (when (> (length (filter (lambda (b2) (equal? b2 b)) bind-out)) 1)
                (raise-error 'MOUNT5 "mount repeats a binding" word b)))
            bind-out)
  )


;; ------------------------------------------------------------------------- network-make-validate
;;
(define (network-make-validate name in-ports out-ports wires mounts)

  (when stepping?
    (raise-error 'STORE4 "network-make: a step is running; no construction during an instant"
           name))

  (when (or (eq? mounts #f)
            (eq? wires #f)
            (eq? in-ports #f)
            (eq? out-ports #f))
    (raise-error 'NET0 "bad network-make" name))

  (when (not (symbol? name))
    (raise-error 'NET0 "network-make: name must be a symbol" name))

  (unless (every symbol? (append in-ports out-ports wires))
    (raise-error 'NET0 "network-make: port and wire names must be symbols" in-ports out-ports wires))

  (when (has-duplicate? wires)
    (raise-error 'NET0 "network-make repeats a wire" name wires))

  (when (not (null? (filter (lambda (w) (memq w (append in-ports out-ports))) wires)))
    (raise-error 'NET0 "network-make declares a wire that is also a boundary port" name wires))

  (for-each (lambda (v)
              (when (not (mount? v))
                (raise-error 'NET0 "a mounts list holds mounts only" v)))
            mounts)

  (check-boundary-ports name in-ports out-ports)
  (check-mounts name mounts)
  )


;; ------------------------------------------------------------------------ check-double-writers
;;
(define (check-double-writers name held new)
  (raise-error 'NET1 "wire written twice" name))


;; ----------------------------------------------------------------------------- check-reads
;;
(define (check-reads wires)

  (hash-for-each (lambda (name w)
                   (let ((mount-readers (filter (lambda (r)
                                                 (not (eq? (car r) 'BOUNDARY)))
                                                 (wire-readers w)))
                         )
                     (when (and (not (null? mount-readers))
                                (not (wire-writer w)))
                       (raise-error 'NET2 "a name read but never written" name))
                     ))
                 wires)
  )


;; ----------------------------------------------------------------------------- check-out-ports
;; every declared network output must be written by someone: a mount,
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


;; ------------------------------------------------------------------------- check-declared-wires
;; a declared wire is a word of this network: somebody must write it,
;; and somebody must read it
;;
(define (check-declared-wires declared-wires wires)

  (for-each (lambda (name)
              (let ((w (wire-get wires name))
                    )
                (when (or (not w)
                          (not (wire-writer w)))
                  (raise-error 'NET3 "a declared wire nobody writes" name))
                (when (null? (wire-readers w))
                  (raise-error 'NET8 "a declared wire nobody reads" name))
                ))
            declared-wires)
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


;; ------------------------------------------------------------------------ check-mounts
;; the same record may be mounted many times, bound differently: each
;; mount is its own index, its own address, its own past.  what is
;; rejected is the same word twice -- one network's vocabulary cannot
;; hold one word in two places
;;
(define (check-mounts name mounts)

  (if (null? mounts)
      #t
      (begin
        (when (memq (mount-word (first mounts)) (map mount-word (rest mounts)))
          (raise-error 'NET6 "a mount word is used twice" name (mount-word (first mounts))))
        (check-mounts name (rest mounts))) ;; recurse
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
