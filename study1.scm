;;; 
;;;   ~|~ [- |\/| |^ () ( /\ |\| |\| () |\|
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
;;;  Study No. 1: a node
;;; 
;;;  this study is a single file
;;; 
;;;  one node, stepped by hand
;;;  just a node.  no network.  no wiring.  no past.  no clock.
;;; 
;;;  inputs,  this instant's IN port values, in declaration order
;;;  outputs, this instant's OUT port values, in declaration order
;;;  the caller supplies values
;;; 
;;;  a port is a name
;;;  time is an argument
;;;  the node owns nothing
;;; 
;;;  a node is a function of (binputs prev first? tick)
;;;  the step procedure returns one value per out-port
;;; 
;;;  there is no past and no clock
;;;  (first? and prev are not used; they anticipate future studies)
;;; 
;;;  step-node  steps one node, by hand: runs the proc against an empty
;;;             past and writes the outputs back into NOW
;;;  step-leaf  the stepping itself; step-node hands every node to step-leaf
;;; 
;;;  NOW: every name's value at this instant, (name . value) pairs
;;;  built fresh each instant, nothing survives, there is no past
;;; 

(use-modules (srfi srfi-1)
             (srfi srfi-9))

(define rest cdr) ;; just an alias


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
(define (NOW-get-port-data name now)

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
      (cons (NOW-get-port-data (first ports) now)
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


;; ----------------------------------------------------------------------------- step-node
;; in the future we will support subnets
;;
(define (step-node node now tick)

  (step-leaf #f #f node now tick)
  )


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


;; ERRORS
;; NODE0   node-make          bad node-make: a #f name or port list,
;;                            a non-symbol name or port name, or a
;;                            step that is not a procedure
;; NODE1   node-make          node has no ports
;; NODE2   step-leaf          node returned the wrong number of outputs
;; NODE3   node-make          a port name appears more than once in one node's ports
;; NOW0    NOW-make           a declared IN port has no input
;; NOW1    NOW-get-port-data  unbound name
;; NOW2    NOW-make           an input no IN port declares, or given twice
;;

;; ----------------------------------------------------------------------------- raise-error
;;
(define (raise-error code message . irritants)
  (throw code message irritants))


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


;; ------------------------------------------------------------------------- has-duplicate?
;;
(define (has-duplicate? atoms)

  (if (null? atoms)
      #f
      (if (memq (first atoms) (rest atoms))
          #t
          (has-duplicate? (rest atoms)))
      ))

 
