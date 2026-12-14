# Synchronous Languages for Mere Mortals

i'm not the most qualified person to be writing on this subject. i'm just a hacker, not a control-systems specialist or mathematician. You should not trust me, but then, i'm not asking you to.  


"synchronous" = happening at the same time

In a synchronous programming language, time is ruled by a logical clock. The whole program moves in lockstep. Each tick of the clock is a complete moment in the life of the entire program.

All computation is assumed to be completed in a single tick of the clock. Read that again: everything a tick demands is assumed to finish instantly, before the next tick arrives. This is known as the synchronous hypothesis, and, true or not, we pretend everything completes at once.

The hypothesis is really a contract: each reaction must finish fast enough before the next tick, and in exchange, the whole language becomes deterministic and provable. A tick could take any amount of real world time. 

Synchronous languages were developed in France in the 1980s. By a strange coincidence, three different languages were invented independently of each other: Lustre, Esterel, and Signal. One country produced three different languages in one decade. And at the beginning, they weren't even aware of each other's work: Gérard Berry in Paris, Caspi & Halbwachs in Grenoble, and Benveniste & Le Guernic in Rennes.

When we discuss synchrony, we talk about clocks and time. However, the deeper point is really causality. How does one strictly order events? What does "instantaneous" mean? Can a fact come into existence in a single moment? And can a program react in that "same" moment? Can we define a fact in terms of itself, in the same moment? These were the questions the French researchers were asking.


## Why do this?

Time and Causality. Time is difficult to reason about and difficult to program correctly. This is particularly important for safety-critical applications: airplanes, railways, satellites. These systems absolutely MUST respond correctly in real time. So ultimately, we would like to PROVE these programs WILL respond correctly.

The synchronous approach of these languages REMOVES physical time because "everything happens all at once".    
Indeed, the research of the 80s was this very question:   
**What does: "everything happens at once" mean?**   

Lustre, Esterel, and Signal were three different answers.

**Lustre** is a dataflow language. As with other dataflow languages, procedures are wired together so that information 'flows' through the system. Because this is a synchronous system, the entire flow is completed in a single tick of the clock.

A simple counter:

```
count = 0 -> PRE (count + 1)
```

"PRE" means "the previous value of". "->" seeds the first instant. That is the extent of state. PRE is the only one way to refer to the past. Because "PRE" is visible in the text, the compiler can statically prove causality: a cycle is legal exactly when it contains a "PRE". Anything else is rejected at compile time.

**Esterel** is an imperative language. On the surface it doesn't look much different from other imperative languages, but it has some unique operators like "emit", "present", and "watching". Because the notion of physical time has been removed, you don't author programs about "when" something occurs; you write programs that reason from "what" facts are present at the given moment.

Facts exist in time. Esterel calls a time-bound fact a "signal". In Esterel, state depends on signals, time-bound facts, which may -or may not- be present at any given moment.

Lustre is for data-dominated systems, where values flow and transform. Esterel is for control-dominated systems, where a machine sits in states and reacts to signals.

The third language from France is called "**Signal**." It is equation-based like Lustre, but where Lustre derives every stream's clock from one base clock, Signal lets each signal carry its own clock, which is called "polychrony." It is a program's job is to specify how the clocks relate to one another.

Synchronous languages are intended for "**reactive**" systems that live in continuous interaction with their environment. A control system may read thousands of sensors and drive actuators and servo-mechanisms. Nonetheless, physical time can be abstracted away, everything neatly organized, causality established, the run deterministic: same inputs, same outputs, every time, burned into firmware.

We should also note that a deep connection has been established between synchronous languages and circuit design. Electrical circuits are logic gates that respond to an electrical pulse (the clock). Between clock pulses, the gates settle. At each pulse, the registers snapshot the settled state. This is the synchronous hypothesis in silicon. In fact, modern Esterel compiles down to circuit diagrams. 


## Does it work?

Yes! Esterel and Lustre have been successfully used to design safety-critical applications. Thanks to several decades of academic research, many of the "kinks" associated with synchrony have been solved. The tools and systems have matured. Lustre became the core of a suite of tools called "SCADE". SCADE is used for critical control software in aircraft, helicopters, and nuclear power plants. Airbus claims much of the flight-control software for the A340 was generated from SCADE, and no coding error was ever found in the generated code.


## Why do we care?

This is all very interesting, but it seems incredibly niche. OK, nuclear power plants are designed with some esoteric programming languages. So what?

For safety-critical applications being correct is the primary imperative. As a general observation, it is heartening to know that: one, solutions exist; and two, they have been rigorously studied and proven in real-world practice.

The systems you and i work on may not be safety-critical; nonetheless, they are important to the people who use them. i would have much greater confidence if the critical parts of a system - not all of it, just the important bits - are correct, provably correct, because they were built on sound semantics.

Many real world systems are messy - held together and patched with duct tape. And perhaps that's OK. The world is a messy place. But what if we build upon a solid core? We could let the vegetation grow wild over solid rock.


## Why is this so little known?

i'm going to climb on my soapbox here. There is exactly one commercial vendor selling these tools: Esterel Technologies, bought by Ansys, swallowed by Synopsys. Licenses for SCADE tools reportedly run tens of thousands per seat per year, and a fully qualified deployment reaches six figures. The costs are so prohibitive that only government-backed, heavily regulated industries can afford it. i think this encourages a narrative that the entire approach must necessarily be expensive, and that therefore only the most extreme safety-critical applications justify it.

Industrially, Esterel Technologies proved its worth, but the field never expanded beyond its niche. There were once three commercial tools, today there is a single vendor. Academic interest has mostly moved on; what survives is verification. There are a handful of open source compilers, but they exist mostly for academic study. The original researchers have retired or passed on.



## Reactive frameworks

The more well known version of reactive programming is event-stream programming and "functional reactive programming". Reactive is the shared idea here but these systems are Asynchronous. Like Lustre, they use a dataflow style of programming, but they do not implement the synchronous hypothesis. Procedures are applied to "streams", a set of time-based events that can be treated as a collection. These systems have problems of causality, and the popular event-stream frameworks can suffer from "glitches" (temporary inconsistencies of state).

Event-stream frameworks have enjoyed brief moments of popularity. Reactive libraries and so called "rx" -reactive extensions- are available in many programming languages. Web frameworks and component libraries have adopted event-stream based approaches for websites. The motivation was the same: remove time and establish a form of causality. Popularity has waned. Perhaps because they are difficult to reason about. The control flow is different from ordinary imperative programming and can be difficult to follow.

What they lack is a clock: nothing forces the whole program to agree on a single instant.


## tempocannon

tempocannon is a synchronous dataflow language in Guile Scheme. Inspired by Lustre and Esterel, it implements the synchronous hypothesis: time advances in lockstep with deterministic concurrency. tempocannon is built up study by study. Each study adds one idea to the previous. The studies are not documentation; they are the final artifact.

The composer **Conlon Nancarrow** wrote music of impossible rhythmic complexity, punching it by hand into player-piano rolls. His signature form was the tempo canon, one pattern in several voices at different tempi. Despite the polyrhythms, there was one clock: the piano itself. A player-piano moves a paper roll at a constant speed; every punched hole plays a note. The machine has a single tempo slider, one speed for the whole roll. A voice's tempo is not a property of the machine; it is the spacing of the holes in the paper. tempocannon takes its name from this form. All voices under one clock: a synchronous hypothesis.

tempocannon's approach is very simple:

- We define "nodes" that are like ordinary procedures, except that they explicitly label their inputs and outputs. Nodes are "wired" together into a network, and, a network itself can be used as a node.
- A network must be a directed acyclic graph. A scheduler derives the topological order so that every node runs only after everything it reads has been produced.
- One step is one tick: the whole network evaluates once.
- At each tick, every node receives both the current input and any previous values from the node's last run: its own past.

tempocannon is more strict than Lustre. Lustre's compiler proves, syntactically, that every dependency cycle is accompanied by the 'PRE' operator; a cycle is only legal if uses "PRE". This can be proved because the delay is visible in the source text.

tempocannon is not compiled. We cannot "look inside" our procedures for a 'PRE' operator. You cannot prove a cycle safe by reading, so the construction rejects every cycle in the wiring instead. The safety is architectural.

```
-- lustre
count = 0 -> PRE (count + 1)                    

;; tempocannon
(if first? 0 (+ (get-previous prev 'OUT 'n) 1)) 
```

tempocannon carefully handles two different forms of state: the STORE and NOW. All output is written to the STORE. The STORE is one instant deep: the last values of all inputs and outpus. NOW is an ephemeral collection of state given to the nodes for a single tick. NOW is created, passed through the network, written to the STORE, then destroyed. Built fresh each instant; nothing survives to the next instant. What survives is the STORE.

## Trust No One

i have emphasized correctness and safety.  
i cannot prove it.  
The purpose of the studies is to make formal reasoning tractable. They are a chain of small steps, each one small enough to hold in your head at once, laid out so that checking them yourself is actually feasible. Trust No One. Inspect each study and apply yourself to reason about it.

Why Scheme? Scheme is an ideal language for the job: it is easy to reason about; it has a formality based on lambda calculus; there are many good implementations of Scheme. It is not commercially owned. Anything written in Scheme can be translated to another language. In fact, early versions of Esterel were programmed in Lisp.

For personal reasons, tempocannon is being developed to drive an animation engine also written in Guile Scheme. Beyond that, tempocannon should be practical. If it can drive medium-sized games at 60 frames per second, i will consider it a success.


## prior art
- Synchronous hypothesis: Lustre, Esterel, Signal
- Nodes as stream transformers with declared ports: Lustre nodes, Synchronous Data Flow actors (SDF)
- Wiring by name, one writer per wire: Lustre equations, SDF arcs
- Schedule computed once at construction: Kahn algorithm and SDF static scheduling
- Feedback only via the past with cycles rejected: SDF initial tokens; Lustre's PRE
- first? initialization hook: Lustre's arrow operator ->
- Subnets-as-nodes, rules hold at every level: Hierarchical Lustre, SCADE nodes
- NOW: ephemeral per-tick environment: Esterel "instants", HipHop reactions
- Whole-STORE atomic commit per tick: Double buffering, STM

Bcause tempocannon has opaque node bodies, it forces the question: "what does a failed instant mean?" tempocannon's tick is atomic: failure means nothing happened. Should a failed instant advance the clock? No logical time passes, but physical time has passed. 


## Why use tempocannon for animation?

A rendered frame is naturally a total recomputation: pose t = F(pose t−1, inputs t). The semantics are synchronous: every tick, every output computed exactly once from a consistent NOW snapshot. This eliminates errors where a mix of last-frame and this-frame values are confused because an update ran twice or out of order (glitches). tempocannon  makes that impossible by construction. And since the driver is outside the network, determinism is testable: record the boundary inputs (time, user events), replay, we expect the identical stream.

"For some time it was expected that synchronous technology would operate by hiding behind dominant methods and notations... Here, the user can ignore the synchronous formalisms and notations and just and use the synchronous tools." - "the synchronous languages twelve years later", proceedings of the ieee, 2003

That said, tempocannon does not need to be user facing.   
The synchronous core can be hidden behind a friendly api. 

Engine surface (user-facing)              tempocannon mechanism (internal)  
..........................................................................................  
Timeline, frame clock,  driver ticks      host feeds quantized time  
Parameter, control input                  IN port fed at the boundary  
Eased, procedural value                   one leaf, locals, deterministic body  
Spring, damper, follow-through            one leaf with self-loop through PREV  
Constraint, pose chain                    wiring DAG, one value per wire per tick  
"Where was this last frame?"              PREV on declared wires  

Adding convenience: caller should feed the last tick's outputs back as inputs. This is semantically exact for a past edge: it delivers t−1 value at t, with one tick of latency, which, is exactly what 'PRE' means. The engine can institutionalize this as a managed "feedback bus" and some sugar, keeping the DAG guarantee untouched. The argument still holds: we can't prove an opaque body only reads the past, so the proof obligation moves into engine, layer construction code, where we can control it.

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

