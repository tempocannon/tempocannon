# tempocannon

## introduction

**tempocannon is a synchronous dataflow language in Guile Scheme.**

Inspired by Lustre and Esterel, tempocannon implements the synchronous hypothesis: time advances in lockstep with deterministic concurrency.

Lustre is an industrial language for safety-critical applications. Lustre is a "synchronous" language: time is ruled by a logical clock. All programs move in lockstep. Each tick of the clock is a complete moment in the life of the entire program. All computation is assumed to be completed in a single tick of the clock. This is known as the synchronous hypothesis, and, true or not, we pretend everything completes at once. 

Synchronous languages must have a model that makes formal reasoning tractable. For this reason, tempocannon does not exist apart from the studies. The studies are not documentation; they are the final artifact.

The composer **Conlon Nancarrow** wrote music of impossible rhythmic complexity, punching it by hand into player-piano rolls. His signature form was the tempo canon, one pattern in several voices at different tempi. tempocannon takes its name from this form. All voices under one clock: a synchronous hypothesis.

tempocannon, like Lustre, is a dataflow language. The flow is like a movie: each frame is a single image. You don't see movement until you speed the film up and the successive images go by quickly. One can inspect a single moment in Lustre the way one inspects a single frame of film.

Because Lustre is "instantaneous" and "all at once", it is like electricity propagating across a circuit. Indeed, Lustre is, ultimately, compiled down to a circuit diagram! And so it can be burned into firmware.

tempocannon is not Lustre.  
tempocannon is Scheme. It is not compiled. It is not type checked.
Please do not use tempocannon for safety-critical applications. :)

---

**Trust No One**

tempocannon is built up study by study. Each study adds one idea to the previous.
tempocannon is not any one file, but the entire collection of artifacts.
Trust No One: inspect each study and apply yourself to reason about it.

---

## Nodes

The basic unit of computation is a "node" that transforms input into output.
A node is a function, but unlike an ordinary function, its connection to the world becomes a part of its definition.

Nodes connect by sharing names. Collectively, all nodes connected together form a network. And a network, placed inside another network, is itself a node, held in a subnet.

---

## Ports & Wires

The names a node declares are called "ports". There are IN ports for input and OUT ports for output. In a single instant, all input arrives at the IN ports, and the node's computation is delivered to the OUT ports.

Once an author names both IN and OUT ports, the wiring is decided: ports that share a name are wired together. A port may feed several others, or a port may return to the boundary.

tempocannon makes these relationships explicit by treating each shared name as a "wire". When the network is constructed, it builds a record of every wire, who writes it and who reads it.

---

## The STORE

The STORE is the program's one mutable root: the last value each wire carried.

---

* In what order are the nodes run?

Semantically, it doesn't matter. And you don't care. Everything happens all at once, in one tick of the clock: that is the synchronous hypothesis.

---

* What if one node depends on another node?

That's fine. We don't need to care about the order in which the nodes are run. True, some nodes will depend on the output of other nodes. So they must be SORTED: the nodes are ordered such that every node runs only after its inputs has been produced. This is a topological sort known as Kahn's algorithm.

A topological sort is a graph traversal in which each node is visited only after all its dependencies are visited. A topological ordering is possible IF AND ONLY IF the graph has no directed cycles, that is, it is a directed acyclic graph, DAG.

---

* What if there is a loop?

Nope. Not allowed. Loop means circular wiring: A waits on B while B waits on A, all in the same instant. Construction rejects it. A topological ordering exists only if the graph has no directed cycles.

---

* Can a node read its own past output?

Yes! That is how a counter exists. The counter's body is:
```
	(if first? 0 (+ (get-previous prev 'OUT 'n) 1))
```
It reads what it wrote last instant, from the STORE, not from NOW.
Nothing waits on anything in this instant, so the wiring sees no cycle.
The construction rejects a cycle in the wiring; the past is not part of the wiring, so...
a loop through the past is not a loop at all.

---

* Is every node handed its whole past? 

Yes! And more than that. It receives the last value of every wire it touches: its own OUT ports, and its IN ports too. A wire it does not touch does not exist in its past. Therefore, if one node wants to know another node's past, it must declare that wire as an IN port first.


---

* That's convenient!

Yes, but there is a cost. This code remembers the last value of every wire, whether anyone looks or not, one instant deep. What the STORE holds never changes. Indeed, a node is a procedure; the evaluator can't look inside it. The past is not something a node asks for; it is something handed to it, complete, every tick. 

By contrast, Lustre is a compiled language, and it reaches the past through an operator built into the language: "PRE"
```
	count = 0 -> PRE (count + 1)
```
You can refer to the past anywhere you want, but you must use "PRE", every time, in the text. That visibility is what makes causality provable. Lustre's compiler proves, syntactically, that every dependency cycle is cut by a delay: a cycle is legal exactly when it contains a "PRE". The proof is only possible because the delay is visible in the text.

Our code has no text to point at. The past arrives whole, through a procedure that does not show its insides. You cannot prove a cycle is safe by reading, instead, the construction rejects every cycle. The safety is architectural: any wiring cycle is rejected outright at construction, and the past is not part of the wiring at all.

---

* What is NOW?

NOW holds the values of every wire in a single instant, one tick.
It's just a hash of named values, (name . value) pairs.

At the start it's empty. Then it is seeded with the caller's inputs. Then it is destroyed. Built fresh each instant; nothing survives to the next instant.

What survives is the STORE: before NOW dies, every wire records what it carried. Next instant, the nodes can read their past from the STORE, not from NOW.

--- 

* What is the STORE?

The STORE is the program's mutable root. It holds two hashes, keyed by address; INSTANCES and TICKS.
- INSTANCES        address -> (name -> value)   the last value each wire carried  
- TICKS            address -> count             one instance's clock  

While the instant runs, nothing writes to the STORE. The instant writes nowhere but its draft. Every change is queued there, and nowhere else. Once the network run is complete, the close copies the committed hashes, merges the draft into the copies, and swaps the whole STORE in ONE assignment.

If the step fails, the committed hashes are untouched, and the draft dies with the step. The old STORE is whole forever: a value, diffable, serializable.

---

* What is the clock?

Understand, this clock is just a counter: an integer that begins at zero and counts up. An instance with nothing in the STORE is at instant zero.

Each instance has its own counter. A parent's instant and a child's instant are two counters. The parent's tick is not the child's business. And they cannot drift apart: the close commits every slot and every tick together, or nothing; so one tree is one clock, though no clock runs it.

And understand this: the machinery NEVER needs it! 'first?' asks the STORE whether there is a past; it never asks the clock. Nothing in the wiring reads the instant. It is included for practical reasons; it is the first thing anyone will want: a simple ordinary counter.

---

* A PORT IS A NAME
Same name, same wire. A name holds one value per instant.

* TIME IS AN ARGUMENT
The tick is an ordinary value handed to the node.

* THE NODE OWNS NOTHING
It is handed its inputs. It keeps nothing between instants.

* A NODE IS PURE
Node bodies are pure, and values are treated as immutable: a body reads its inputs, returns its outputs; because values never change, the STORE is a value, diffable and serializable. 

* AN ADDRESS IS DERIVED
An address is the top level's name, then the index of each instance down the tree.

* THE ADDRESS IS THE IDENTITY
An instance is an address and nothing else. Identity is derived like the address itself. The STORE is keyed by address alone.

* ONE WRITER PER WIRE
Every wire has exactly one writer: one port, or the boundary. Two writers are rejected.

* THE WIRING HAS NO CYCLES
Declared wiring cycles are rejected; feedback stays inside a single node's procedure. Every declared IN port has a current value written earlier in the same instant, or supplied as a network input. PREV is separate and does not remove any current dependency.

* A NETWORK IS A NODE
A network placed in a parent as a subnet is a node, and every rule holds at every level.

---

### a subtlety

A node's procedure is opaque: whether the body consults NOW or PREV is decided at run time. By contrast, Lustre is compiled. The compiler can see every "PRE" textually. Our scheduler must reason from the wiring alone: every declared IN port is read from NOW before the body runs.

The consequence: a wiring cycle cannot be broken by a delay.

---

## Coda

To improve readability "helper" code is gradually moved into "coda".  
We follow two rules:
- code must always appear in a study before it can be used from the coda.   
- coda is always the final version.  

---

## Study No. 1: a node

Lustre is a synchronous dataflow language for modeling reactive systems. Its basic unit is the node: a computation that transforms input streams into output streams.

A stream is a sequence of values over time. At each discrete instant, a node reads its inputs and produces its outputs. Lustre assumes these computations happen instantaneously within each step. This is known as the synchronous hypothesis.

In Study No. 1, there is just a node. No network. No wiring. No stored state. A node is called directly, one step at a time.

A node is a function of (inputs prev first? tick)

In Study No. 1 there is no past and no clock; ('first?' and 'prev' are not used. They anticipate future studies.)

A node receives this instant's input values, in the order its IN ports were declared. It receives values, not port names: the caller supplies the values. It returns this instant's output values, in declaration order. The port names are part of the node's declaration, but in Study No. 1, the caller must keep track of which values go with which ports.

node-make checks the node at construction: a #f name or port list is rejected, a node with no ports is rejected, and a port name repeated within one side, or declared on both sides, is rejected.

Stepping one node, by hand:

````
(define NOW (NOW-make '(n) '((n . 3))))
(define doubled (step-node double NOW 0))
;; doubled => 6
````

NOW-make seeds NOW with the caller's inputs, and the seeding is checked: every declared IN port must find its input, an input no IN port declares is rejected, and so is one input given twice. step-node runs the procedure against an empty past and writes the outputs back into NOW. 

A port is a name.
Time is an argument.
The node owns nothing.

---

## Study No. 2: a network

Wire nodes together. A network has a name, boundary ports, nodes, and wiring.

Connections use names. When one port writes a name and other ports read it, that name is a "wire". The network's wiring is built once and kept.

The wiring describes the connections, but in Study No. 2 it does not determine the run order: nodes run in the order in which they appear. A network that puts a reader before its writer will fail. Inside the network, each node still receives its values in its ports' declaration order.

A network keeps its nodes as a list of entries (index . node): the index is the node's place in the order in which they appear. 

NOW is built fresh each instant; nothing survives to the next instant.

A port is a name.
Time is an argument.
The node owns nothing.
A wire is a named channel in a network: the name it carries, and every port that reads and writes it.

---

## Study No. 3: the past

Study No. 3 adds memory: the STORE.

The STORE is the program's one mutable root, keyed by address; it holds two hashes: INSTANCES, address -> (name -> value), the last value each wire carried, and TICKS, address -> count, one instance's clock. In Study No. 3 there is one address, the toplevel's name, held in a list.

Every node is now handed its past: PREV, keyed by (direction . port), the last value of each port the node declares, at the address of the instance that holds it; and first?, true exactly when the wires have no memory yet (PREV came back empty). The node reads its own last values with get-previous, and seeds its first instant under first?.

The instant writes nowhere but the draft: the close copies the committed hashes, merges the draft into the copies, and swaps the whole STORE in ONE assignment; every wire's last value is recorded once for the whole network, or nothing if the instant failed. Nothing reads the draft: PREV and the clock are read from the committed hashes. A step may not run inside a step, and construction and reset wait for the close.

---

## Study No. 4: local state

A node may declare locals: names that never leave the node. A local holds one value per instant, like a port; the node writes it every instant, and the STORE remembers it. A local is not a wire: no other node reads it, no network sees it, and scheduling ignores it.

The node declares its locals; the STORE keeps them. The procedure stays pure: it is handed the last value of each local in PREV, under (LOCAL . name), and returns each local's new value. One flat list: a node returns one value per declared name, in declaration order; its OUT ports first, then its locals.

To keep a local unchanged, return its previous value.   
A local is seeded like an OUT port, under first?: there are no declared initial values, so PREV stays whole, or empty.

A leaf that declares locals is an instance: its locals live in INSTANCES at the leaf's own address, the network's address with the leaf's index appended; derived, not issued. The index is the leaf's place among the network's declared nodes; one index is one placement, so no two placements share an address. The leaf keeps no tick of its own: it runs on its network's tick.

One concept, one name: every address is computed, never passed alongside another. child-address appends an index; holder-address drops it. PREV reads two addresses: the ports from the holder's address, where the network keeps its wires, and the locals from the leaf's own address.

A network declares no locals: its inner wires are its locals. Locals do NOT break a wiring cycle: every declared IN port is still read from NOW before the body runs.

---

## Study No. 5: the schedule is derived

Construction now derives the run order from the wiring itself; the schedule, the Wrath of Kahn: start from the boundary's IN ports, and repeatedly take the first entry whose IN ports are all available; its OUT ports become available in turn. The author declares the nodes in any order; the network runs them in the order the wiring demands.

The schedule is a list of entries (index . node). The index is the node's place among the DECLARED nodes, not its place in the run: it is the address component the run threads down, so a leaf's address does not move when the schedule does.

No ready entry while entries remain: an unbroken loop in the declared wiring, rejected at construction. A name read but never written leaves its reader never ready, so it is rejected the same way.

---

## Study No. 6: a network is a node

A network placed inside another network is a node: the placement is called a subnet. The subnet declares the ports the parent sees: the network's own names, or aliases given position for position. The parent wires the alias; the network keeps its own names. The child runs one instant of its own inside the parent's instant: its own slots, its own tick, its own past, at its own address.

A subnet's address is derived like a leaf's: the parent's address with the subnet's index appended. Two placements of one network are two addresses, two pasts.

ONE protocol, run-instant, serves every depth: the toplevel and each subnet are both its callers. The draft is opened once, at the toplevel, and threaded down; every depth queues its changes there. The close is NOT part of the protocol: whoever opened the draft closes it. One instant, one close, at the root.

A subnet is an alias adapter and nothing more: it translates the parent's aliases into the child's own names on the way in, and the child's own names back into aliases on the way out. The machine never sees an alias.

---


## Sketch for 7: port names are formal variables

;;; a node's port names are its own formals, invisible outside the record
;;; a network names its interior wires
;;; a "mount" seats a definition in a network and binds the formals
;;;
;;; a node may be mounted any number of times, bound differently: each
;;; mount is its own index, its own address, its own past.  one index
;;; is one mount, so no two components share an address.
;;;
;;; from Study No. 6, a network mounted inside another network is a
;;; component like a node: the mount binds the child's boundary
;;; formals to the parent's wires.  the child runs one instant of its
;;; own inside the parent's instant: its own slots, its own tick, its
;;; own past, at its own address.
;;;

---

## GLOSSARY

**address:**    
The toplevel's name, then the index of each subnet down the tree, and last, for a leaf that keeps locals, the leaf's index; derived, not issued. Two placements of the same network are two different addresses. Every slot and tick in the STORE is keyed by address. A placement's holder is its address without the last index.

**arrow:**    
Lustre's initialization operator; a -> b yields a's first value, then b forever after. We use 'first?' to do this.

**clock:**    
Understand, this clock is just a counter: an integer that begins at zero and counts up. Each instance counts its own: one counter per address, read once per step. A leaf that keeps locals is an instance without a counter: it runs on its network's tick. No driver runs the program; the caller drives: it hands in inputs and gets back outputs. 'first?' asks the STORE whether there is a past; it never asks the clock.

**close:**    
The step's one commit: copy the committed hashes, merge the draft into the copies, and swap the whole STORE in ONE assignment. The close is the root's: one step has one close.

**delay:**    
A delay node; y is x's previous value; Lustre's y = 0 -> PRE x. It reads its own IN port's past.

**draft:**    
The instant's changes: slots and ticks, queued by address. A draft belongs to a step, not the program: step-network opens it, every depth writes there and nowhere else, nothing reads it, and it dies with a failed step.

**first?:**    
The boolean a node receives, true exactly when the node has no memory yet (PREV came back empty): no wire it touches and no local it keeps has a past. It is the initialization hook that stands in for Lustre's arrow operator.

**in-port, out-port:**    
An in-port is a name a node reads this instant from NOW; an out-port is a name a node writes its outputs to. Each name is a wire, and the wire remembers the value at an address.

**instance:**    
One placed record with a past: a network run at an address, or a leaf that keeps locals at the leaf's own address — the network's address with the leaf's index appended. The slots hold the last value each wire carried, or each local held. A leaf keeps no tick of its own: it runs on its network's tick.

**local:**    
A name a node declares that never leaves the node. Not a wire: no other node reads it, no network sees it, the schedule ignores it, and it never enters NOW. The node writes it every instant — one value per local, after its OUT ports, in the flat return list — and the STORE keeps it at the leaf's own address. The next instant it comes back in PREV under (LOCAL . name). To keep a local unchanged, return its previous value. A leaf that declares locals is an instance; it keeps no tick of its own.

**network:**    
A named node built from nodes and subnets: it declares boundary ports, is wired by shared names, and is checked once at construction; one writer per wire, no loop, and no name read without a writer; and then carries its derived schedule. The record is a definition: the STORE holds no data for it until it steps. It is itself a node, and may be placed as a subnet. It declares no locals: its inner wires are its locals.

**node:**    
A unit of computation, a stream transformer. It declares its ports and locals and carries a step procedure that takes (inputs prev first? tick) and returns one value per out-port then one per local; it never keeps state of its own — even a local is kept for it by the STORE — and never sees the STORE.

**NOW:**    
Every name's value at this instant (name . value) pairs. Built fresh each instant from the caller's inputs and grown as nodes write their out-ports; nothing survives to the next instant: remember! queues each name's value in the draft, and the close merges the draft into the STORE. A local never enters NOW: it is queued straight to the draft, at the leaf's own address.

**port:**    
A name (symbol) that a node or network declares, through which data flows. A network declares ports the same way a node does.

**PRE:**    
Lustre's operator for the previous value of a stream (y = PRE x). This library never implements it; instead each node is handed its own past, rebuilt from the wires.

**PREV:**    
The past a node receives, holding the last value of every port it declares and every local it keeps, keyed by (direction . name) pairs — direction one of IN, OUT, LOCAL. REBUILT each instant from two addresses: the ports from the slots at the holder's address, the locals from the slots at the leaf's own address; empty at the first instant.

**run-instant:**    
THE protocol: one instant of any network, at any depth. Read the tick once, seed NOW from inputs keyed by the network's own IN ports, run the schedule, harvest the OUT ports, and queue every change in the caller's draft. The STORE is untouched; the close is not part of it.

**schedule:**    
The derived run order, the Wrath of Kahn: start from the boundary's IN ports and repeatedly take the first entry whose IN ports are all available. A list of entries (index . node); the index is the node's place among the declared nodes, not its place in the run, and it is the address component the run threads down. No ready entry while entries remain: an unbroken loop in the declared wiring, rejected.

**step:**    
One instant of a network, one call to step-network: open the draft, run-instant at the toplevel's address, and close. The close commits the draft to the STORE in ONE assignment, or nothing. One call is one tick of the entire tree, toplevel and every subnet.

**STORE:**    
The program's one mutable root: two hashes keyed by address; INSTANCES (address -> (name -> value), the last value each wire carried, and each local a leaf keeps at the leaf's own address), TICKS (address -> count, one instance's clock). Written only by the close, once per step, or nothing. Frozen while the instant runs; whole forever once written; a value, diffable, serializable.

**stream:**    
Lustre's infinite sequence of values over time; a node transforms streams into streams, though these files always handle one instant at a time.

**subnet:**    
The record of a placement: a node whose net holds a made network, run whole inside the parent's instant. Its ports are the network's own names, or aliases given position for position: the parent wires the alias, the network keeps its own names. The child keeps its own slots, its own tick, its own past, at its own address: the parent's address with the subnet's index appended.

**synchronous hypothesis:**    
The assumption that within one instant all outputs are computed instantaneously. A node's outputs can depend ONLY on values already in the present instant (NOW).

**tick, instant:**    
One discrete time-step.

**wire:**    
A named channel in a network: the name it carries, and every port that reads and writes it. Writers and readers are (node . port) pairs, or the boundary; a name nobody writes is a wire with no writers, and the schedule finds it: its reader is never ready.


--- 

#### misc, to do, future
Céu makes abortion a language construct (par/or, watching)  
deterministic, programmatic failure rather than crash-or-rollback 
also its async blocks deliberately step outside instants, talking back only at boundaries

---

### License

**copyright (C) 2026 j.bonthron**

this file is part of tempocannon

tempocannon is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, version 3 of the License.

tempocannon is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for more details.

You should have received a copy of the GNU General Public License along with tempocannon. If not, see https://www.gnu.org/licenses/gpl-3.0.html

---

````
~|~ [- |\/| |^ () ( /\ |\| |\| () |\|
````

---
