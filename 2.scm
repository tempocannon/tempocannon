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
;;; Study No. 2: a network
;;;
;;; wire nodes together
;;; a network has a name, boundary ports, nodes, and wiring.
;;;
;;; connections use names: when one port writes a name and other ports
;;; read it, that name is a wire.  the wiring is built once and kept;
;;; in Study No. 2 it does not determine the run order: nodes run in the
;;; order in which they appear.
;;;
;;; a port is a name
;;; time is an argument
;;; the node owns nothing
;;; a wire is a named channel in a network: every port that reads and
;;; writes it
;;;
;;; one instant of a network:
;;; NOW-make, seeds the present with the caller's inputs
;;; step-nodes, runs the entries, in the order in which they appear
;;; collect-data-from-OUT-ports, harvests the boundary's OUT ports
;;;
;;; at the boundary, (name . value) pairs go in, keyed by the in-ports,
;;; and come back, keyed by the out-ports.
;;; nothing survives to the next instant.
;;;
;;; NOW: every name's value at this instant, (name . value) pairs, grown
;;; as nodes write their out-ports; built fresh each instant, nothing
;;; survives to the next instant
;;;
;;; entries: the record keeps its nodes as entries, (index . node): the
;;; index is the node's place in the order in which they appear; the run
;;; steps the entries, and every entry is its own thing
;;;

(use-modules (srfi srfi-1)
             (srfi srfi-9))

(define rest cdr)


;; ----------------------------------------------------------------------------- NOW-make
;; make a hash and seed it with in-ports and inputs
;;
(define (NOW-make in-ports inputs)

  (unless (NOW-make-validate in-ports inputs) #f)
    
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

  (node-make-node name in-ports out-ports step)
  node?
  (name      node-name)             ;; sym
  (in-ports  node-in-ports)         ;; (sym ...)
  (out-ports node-out-ports)        ;; (sym ...)
  (step      node-step))            ;; proc: (inputs prev first? tick) -> (outputs)


;; ----------------------------------------------------------------------------- node-make
;;
(define* (node-make name proc #:key in-ports out-ports)

  (unless (node-make-validate name proc in-ports out-ports) #f)

  (node-make-node name
		  in-ports
		  out-ports
		  proc)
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
(define (step-leaf pages path node now tick)

  (let* ((name       (node-name node))
         (in-ports   (node-in-ports node))
         (out-ports  (node-out-ports node))
         (out-length (length out-ports))
         (node-proc  (node-step node))
         (PREV       (make-hash-table))  ;; empty
         (first?      #t)                ;; no past
         (inputs      (read-IN-ports in-ports now))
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
  (name      network-name)           ;; sym
  (in-ports  network-in-ports)       ;; (sym ...)
  (out-ports network-out-ports)      ;; (sym ...)
  (nodes     network-nodes)          ;; ((i . node) ...) the entries, declared order
  (wires     network-wires))         ;; hash name -> <wire>


;; ----------------------------------------------------------------------------- network-make
;;
(define* (network-make name #:key in-ports out-ports nodes)

  (unless (network-make-validate name in-ports out-ports nodes) #f)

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
;; Study No. 2: steps one entry, (index . node)
;;
(define (step-node pages path entry NOW tick)

  (step-leaf pages path (rest entry) NOW tick)
  )


;; ----------------------------------------------------------------------------- step-nodes
;;
(define (step-nodes pages path entries now tick)

  (if (null? entries)
      now
      (step-nodes pages
                  path
                  (rest entries)
                  (step-node pages path (first entries) now tick)
                  tick)
      ))


;; ----------------------------------------------------------------------------- step-network
;;
(define (step-network network inputs #:key (tick 0))

  (let* ((pages  #f) 
         (path   #f) 
         (NOW    #f)
         (final  #f)
         (output #f)
         )
    (set! NOW    (NOW-make (network-in-ports network) inputs))
    (set! final  (step-nodes pages
                             path
                             (network-nodes network)
                             NOW
                             tick))
    (set! output (collect-data-from-OUT-ports (network-out-ports network) final))

    output
    ))


;; ERRORS
;; NODE0   node-make          bad node-make: a #f name or port list,
;;                            a non-symbol name or port name, or a
;;                            step that is not a procedure
;; NODE1   node-make          node has no ports
;; NODE2   step-leaf          node returned the wrong number of outputs
;; NODE3   node-make          a port name appears more than once in one node's ports
;; NOW0    NOW-make             a declared IN port has no input
;; NOW1    NOW-get-port-data    unbound name
;; NOW2    NOW-make             an input no IN port declares, or given twice
;; NET0    network-make         bad network-make: a #f name or port list,
;;                              a non-symbol name or port name, or a nodes
;;                              list holding something that is not a node
;; NET1    check-double-writers a wire has two writers
;; NET5    check-boundary-ports the boundary repeats an IN port or an OUT port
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

  (for-each (lambda (v)
              (when (not (node? v))
                (raise-error 'NET0 "a nodes list holds nodes and subnets only" v)))
            nodes)

  (check-boundary-ports name in-ports out-ports)
  )


;; ------------------------------------------------------------------------ check-boundary-ports
;;
(define (check-boundary-ports name in-ports out-ports)

  (when (has-duplicate? in-ports)
    (raise-error 'NET5 "the boundary repeats an IN port" name in-ports))

  (when (has-duplicate? out-ports)
    (raise-error 'NET5 "the boundary repeats an OUT port" name out-ports))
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
