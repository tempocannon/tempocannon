;;;
;;;   ~|~ [- |\/| |^ () ( /\ |\| |\| () |\|
;;;
;;;  FINAL helpers
;;;  the procedures in this file are in their final form !!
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
;;; -----------------------------------------------------------------------------
;;;
;;;  ERRORS
;;;  NODE0   node-make          bad node-make: a #f name, port list or
;;;                             locals list, a locals list that is not
;;;                             a list, a non-symbol name, port name or
;;;                             local, or a step that is not a procedure
;;;  NODE1   node-make          node has no ports
;;;  NODE2   step-leaf          node returned the wrong number of values:
;;;                             not a list, or not one value per OUT
;;;                             port then one per local
;;;  NODE3   node-make          a name appears more than once in one
;;;                             node's ports and locals
;;;  NET0    network-make         bad network-make: a #f argument, or a
;;;                               non-symbol name or port name
;;;  NET1    check-double-writers wire written twice
;;;  NET2    check-reads          a name read but never written
;;;  NET3    check-out-ports      an out-port nobody writes
;;;  NET4    schedule             unbroken loop
;;;  NET5    check-boundary-ports the boundary repeats a port on one side
;;;  NET6    check-nodes          a node is listed twice
;;;  NET8    check-in-ports       a declared IN nobody reads
;;;  SUBNET0 subnet               bad subnet: a non-symbol name, or a
;;;                               record that is not a network
;;;  SUBNET1 subnet               aliases do not match the net's ports
;;;  SUBNET2 subnet               an alias appears more than once in one subnet's ports
;;;  SUBNET3 subnet               an alias is not a symbol
;;;  NOW0    NOW-make             a declared IN port has no input
;;;  NOW1    NOW-get-port-data    unbound name
;;;  NOW2    NOW-make             an input no IN port declares, or given twice
;;;  STORE1  get-previous         port-direction must be 'IN, 'OUT or 'LOCAL
;;;  STORE2  get-previous         bad port or local: undeclared, or read
;;;                               before any past
;;;  STORE3  step-network         a step inside a step
;;;  STORE4  network-make,        a step is running: no construction,
;;;          reset-store!         no reset, until the close
;;;  STORE5  check-identity-token!  an entry was issued against a different
;;;                                 record: the name moved.  reset, or rename
;;;
;;; -----------------------------------------------------------------------------
;;;

(define-module (tempocannon coda)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-9)
  #:export (
	    wire?
	    wire-make
	    wire-name
	    wire-readers
	    wire-writer
	    wire-get
	    wire-add-reader
	    wire-add-writer	    
	    check-double-writers	    
	    check-boundary-ports
	    has-duplicate?
	    raise-error
	    hash-empty?
	    copy-table
	    copy-table-entries
	    entry-get
	    entry-add!
	    drop-addresses-by-name	    
	    ))

(define rest cdr)

;; ----------------------------------------------------------------------------- <wire>
(define-record-type <wire>
  (wire-make-wire name writer readers)
  wire?
  (name    wire-name)                   ;; sym
  (writer  wire-writer  wire-writer!)   ;; (node . out-port)
  (readers wire-readers wire-readers!)) ;; ((node . in-port) ...)


;; ----------------------------------------------------------------------------- wire-make
(define* (wire-make name #:key writer readers)
  (wire-make-wire name writer readers))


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


;; ------------------------------------------------------------------------ check-double-writers
;;
(define (check-double-writers name held new)
  (raise-error 'NET1 "wire written twice" name))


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


;; ------------------------------------------------------------------------- has-duplicate?
;;
(define (has-duplicate? atoms)

  (if (null? atoms)
      #f
      (if (memq (first atoms) (rest atoms))
          #t
          (has-duplicate? (rest atoms)))
      ))


;; ----------------------------------------------------------------------------- raise-error
;;
(define (raise-error code message . irritants)
  (apply throw code message irritants))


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
