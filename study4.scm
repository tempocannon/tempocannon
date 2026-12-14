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
;;;  Study No. 4: local state
;;;
;;;  a node may declare locals: names that never leave the node.
;;;  a local holds one value per instant, like a port; the node writes it
;;;  every instant, and the store remembers it. a local is not a wire:
;;;  no other node reads it, no network sees it, and the schedule
;;;  ignores it.
;;;
;;;  the node declares its locals; the STORE keeps them. the procedure
;;;  stays pure: it is handed the last value of each local in PREV,
;;;  under (LOCAL . name), and returns each local's new value.
;;;
;;;  a single flat list: a node returns one value per declared name, in
;;;  declaration order; its OUT ports first, then its locals. to keep a
;;;  local unchanged, return its previous value. a local is seeded like
;;;  an OUT port, under first?: there are no declared initial values, so
;;;  PREV stays whole, or empty.
;;;
;;;  locals do NOT break a wiring cycle: every declared IN port is still
;;;  read from NOW before the body runs.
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
(define (step-leaf page path address node now tick)

  (let* ((name        (node-name node))
         (in-ports    (node-in-ports node))
         (out-ports   (node-out-ports node))
         (locals      (node-locals node))	 
         (out-length  (length out-ports))
         (node-proc   (node-step node))
         (PREV        (make-PREV path address node))  ;; node's past
         (first?      (coda:hash-empty? PREV))
         (inputs      (read-IN-ports in-ports now))
         (results     #f)
         (good-length #f)
         )

    (set! results (node-proc inputs PREV first? tick)) ;; run !
    (set! good-length (and (list? results)
                           (= (length results) (+ out-length (length locals)))))

    (if good-length
        (begin
          (remember-locals! page address locals (drop results out-length))
          (write-to-OUT-ports out-ports (take results out-length) now)
	  )
	(coda:raise-error 'NODE2 "node returned the wrong number of values"
                  name out-ports locals (+ out-length (length locals)) results)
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
(define (step-node page path entry now tick)
  (let ((address (append path
			 (list (first entry))))
	)
    (step-leaf page path address (rest entry) now tick)
    ))


;; ----------------------------------------------------------------------------- step-nodes
;;
(define (step-nodes page path run-order now tick)

  (if (null? run-order)
      now
      (step-nodes page
		  path
                  (rest run-order)
                  (step-node page path (first run-order) now tick)
                  tick)
      ))


;; ----------------------------------------------------------------------------- step-network
;; this is the public API
;;
;; one instant of a network. the page is opened and closed here:
;; every change the whole run makes goes into the page, and
;; the close commits them in one assignment
;;
(define (step-network network inputs)

  (when stepping?
    (coda:raise-error 'STORE3
		      "step-network: a step is already running; one close per instant"
		      (network-name network))
    )

  (let ((path (list (network-name network)))
	)
    (set! stepping? #t)

    (dynamic-wind
      (lambda () #f)
      (lambda () (network-step network path inputs))
      (lambda () (set! stepping? #f))
      )))


;; ----------------------------------------------------------------------------- THE STORE
;; the program's mutable root. what survives the instant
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
;; fills it, and the close merges it into the store. a page is
;; not a second store, nothing reads it
;;
(define-record-type <page>

  (make-page slots ticks)
  page?
  (slots page-slots)   ;; path -> (name -> value)
  (ticks page-ticks))  ;; path -> count

(define (open-page)
  (make-page (make-hash-table 200)
              (make-hash-table 200)))


;; --------------------------------------------------------------------------- get-instance-slots
;;
(define (get-instance-slots path)

  (let ((handle (hash-get-handle (store-instances STORE) path))
	)
    (if handle
        (rest handle)
        (make-hash-table))
    ))


;; --------------------------------------------------------------------------- get-instance-tick
;;
(define (get-instance-tick path)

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


;; ------------------------------------------------------------------------- get-page-entry
;; the instant's page for one instance, or #f if it holds nothing yet
;;
(define (get-page-entry page path)

  (let ((handle (hash-get-handle (page-slots page)
				 path))
	)
    (and handle
         (rest handle))
    ))


;; ------------------------------------------------------------------------- page-add-entry!
;; a fresh empty entry for one instance, inserted in the page
;;
(define (page-add-entry! page path)

  (let ((entry (make-hash-table))
	)
    (hash-set! (page-slots page) path entry)
    entry
    ))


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
;; this node's past: one entry for each port the node declares,
;; from the slots of the instance that holds it, AND
;; one for each local, from the slots at the leaf's own address
;;
(define (make-PREV path address node)
  (let* ((port-keys     (node-port-keys node))
         (local-keys    (node-local-keys node))
         (keys          (append port-keys local-keys))
         (net-slots     (get-instance-slots path))     ;; the instance that holds the node
         (leaf-slots    (get-instance-slots address))  ;; the leaf's own address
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
;; queue every value NOW holds in the instance's own page
;;
(define (remember! page path now)

  (let ((entry (or (get-page-entry page path)
                   (page-add-entry! page path)))
	)
    (hash-for-each (lambda (name value)
                     (hash-set! entry name value))
                   now)))


;; ----------------------------------------------------------------------------- remember-locals!
;; queue the leaf's locals in its own page entry.  a leaf without
;; locals queues nothing: it is not an instance
;;
(define (remember-locals! page address locals vals)

  (unless (null? locals)
    (let ((entry (or (get-page-entry page address)
                     (page-add-entry! page address))))
      (for-each (lambda (name value)
                  (hash-set! entry name value))
                locals vals)))
  ) 


;; ------------------------------------------------------------------------- close!
;; close: copy the committed tables, merge the page into the
;; copies, and swap the whole store in ONE assignment
;;
(define (close! page)

  (let* ((instances (coda:copy-table-entries (store-instances STORE)))
         (ticks     (coda:copy-table         (store-ticks     STORE)))
	 )

    (hash-for-each (lambda (path entry)
                     (let ((slots (or (coda:entry-get  instances path)
                                      (coda:entry-add! instances path)))
                           )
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
    (coda:raise-error 'STORE4 "reset-store!: a step is running; no reset during an instant"))

  (if name
      (set! STORE (make-store (drop-paths (store-instances STORE) name)
                              (drop-paths (store-ticks     STORE) name)))
      (set! STORE (fresh-store))
      )
  )


;; ------------------------------------------------------------------------- drop-paths
;; a new table, but without paths that begin with, "name"
;; all paths begin with their toplevel name, so: one name = one tree
;;
(define (drop-paths table name)

  (let ((out (make-hash-table 200))
	)
    (hash-for-each (lambda (path value)
                     (unless (eq? (car path) name)
                       (hash-set! out path value)))
                   table)
    out))


;; ------------------------------------------------------------------------- stepping?
(define stepping? #f)


;; ----------------------------------------------------------------------------- network-step
;; notice the name reversal: network<->step
;; this is the internal procedure
;;
(define (network-step network path inputs)

  (let* ((page  (open-page))                ;; this step's page
         (tick   (get-instance-tick path))  ;; the instant, read once
         (NOW    #f)
         (final  #f)
         (output #f)
         )

    (set! NOW    (NOW-make (network-in-ports network) inputs))
    (set! final  (step-nodes page
			     path
                             (network-nodes network)
                             NOW
                             tick))
    (set! output (collect-data-from-OUT-ports (network-out-ports network) final))

    (remember! page path final)
    (set-instance-tick! page path (+ 1 tick))

    ;; the close: commit only after the whole step has succeeded
    (close! page)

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
