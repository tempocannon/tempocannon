# tempocannon

**tempocannon is a dataflow language, written in Scheme, inspired by Lustre.**

A tempo canon is one pattern sounding in several voices at different tempi. Conlon Nancarrow's Study No. 40 sets tempi at e against π, a relationship of such complexity that no human could hope to perform it.

Lustre is an industrial language for safety critical applications. Lustre is a "synchronous" language. Time is ruled by a logical clock. All programs move in lock-step! Each tick of the clock is a complete moment in "The Life of the Entire Program". All computation is assumed to be completed in a single tick of the clock. This is known as the synchronous hypothesis, and, true or not, we pretend everything completes at once.

Lustre is also a data flow language, but the flow is like a movie: each frame is a single image in the same way, each step of the Lustre clock is one complete static image. You don't see the flow of movement until you speed the film up and the successive images go by quickly. One can inspect a single moment in Lustre, the way one inspects a frame of film.

Because Lustre is "instantaneous" and "all at once", it is like electricity instantaneously propagating across a circuit. Indeed, Lustre is, ultimately, compiled down to a circuit diagram! And for this reason, can be burned into firmware.

tempocannon is not Lustre.  
tempocannon is not compiled.   
tempocannon is not type checked.   
Please do not use tempocannon for safety critical applications.   

tempocannon is Scheme.  
tempocannon borrows Lustre's synchronous semantics.   

tempocannon is a synchronous dataflow programming model in Guile Scheme. Programs are networks of ported nodes wired by name and advanced one logical instant at a time. It borrows Lustre’s synchronous hypothesis, but differs substantially in how it represents feedback, stores state, and enforces causality.

**Trust No One**

tempocannon is built up study by study. Each study adds a new idea to the previous.  
tempocannon is NOT any one version, but the entire collection of artifacts.  
Trust No One.  
Inspect each study and apply yourself to reason about it.  

---

`~|~ [- |\/| |^ () ( /\ |\| |\| () |\|`
                               
---


