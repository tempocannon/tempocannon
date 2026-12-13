# tempocannon

**tempocannon is a synchronous dataflow language in Guile Scheme.**

- [tempocannon documenation](tempocannon.md)
- [synchronous langauges for mere mortals](introduction.md)

Inspired by Lustre and Esterel, tempocannon implements the synchronous hypothesis: time advances in lockstep with deterministic concurrency. tempocannon is built as a series of studies. The purpose of the studies is to make formal reasoning tractable. tempocannon does not exist apart from the studies. 

The studies are not documentation; they are the final artifact.

Lustre is an industrial language for safety-critical applications. Lustre is a **synchronous language**: time is ruled by a logical clock. All programs move in lockstep. Each tick of the clock is a complete moment in the life of the entire program. All computation is assumed to be completed in a single tick of the clock. This is known as the synchronous hypothesis, and, true or not, we pretend everything completes at once.

The composer **Conlon Nancarrow** wrote music of impossible rhythmic complexity, punching it by hand into player-piano rolls. His signature form was the tempo canon, one pattern in several voices at different tempi.
tempocannon takes its name from this form. All voices under one clock: a synchronous hypothesis.

tempocannon, like Lustre, is a dataflow language, but the flow is like a movie: each frame is a single image; each step of the clock is one complete static image. You don't see the flow of movement until you speed the film up and the successive images go by quickly. One can inspect a single moment the way one inspects a frame of film.

Because Lustre is "instantaneous" and "all at once", it is like electricity propagating across a circuit. Indeed, Lustre is, ultimately, compiled down to a circuit diagram! And so it can be burned into firmware.

tempocannon is Scheme  
tempocannon is not Lustre.  
tempocannon is not compiled.  
tempocannon is not type checked.  
Please do not use tempocannon for safety-critical applications. :)

---

**Trust No One**

tempocannon is built up study by study. Each study adds one idea to the previous.  
tempocannon is not any one file, but the entire collection of artifacts.

Trust No One.  
Inspect each study and apply yourself to reason about it.

---

## License

**copyright (C) 2026 j.bonthron**

this file is part of tempocannon

tempocannon is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, version 3 of the License.

tempocannon is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for more details.

You should have received a copy of the GNU General Public License along with tempocannon. If not, see https://www.gnu.org/licenses/gpl-3.0.html

---

`~|~ [- |\/| |^ () ( /\ |\| |\| () |\|`

---
