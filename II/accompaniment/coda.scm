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
;;;  FINAL helpers
;;;  the procedures in this file are in their final form
;;;

(define-module (accompaniment coda)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-9)
  #:export (
	    has-duplicate?
	    raise-error
	    ))

(define rest cdr)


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

