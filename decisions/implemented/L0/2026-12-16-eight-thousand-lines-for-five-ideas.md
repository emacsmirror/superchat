# Decision: Eight thousand lines, for five ideas taken from Autolith

Status: implemented

## Problem

The product code stood at 7,527 lines of 7,550. The person read about
Autolith (https://github.com/lambda-symbolics/autolith, a self-modifying
Common Lisp agent), the two were compared, and the person chose to build
five ideas that Superchat lacks, and allowed the caps to rise for them:

1. what `eval_elisp` changed in Emacs can be put back (L2);
2. the model reports a defect of Superchat itself (L2, shown by L5);
3. the model asks a question over chosen evidence, apart from the
   conversation, and gets back only the answer (L3);
4. a learned skill is checked in a clean Emacs before its tools are made
   (L5);
5. a learned skill falls due for review by its age (L5).

Their estimates come to about 440 lines.

## Decision

The total is 8,000 lines. The cap of a module rises in the commit that
needs it, with the note of that idea. The person decided where each choice
of the five designs was open; those decisions are in their notes.

## Alternatives considered

- **Autolith's facts, rules and contracts.** Typed facts, rules that derive
  others from them, and contracts that refuse a tool call whose
  prerequisites do not hold. Not taken: notes with `:refs` already keep
  conclusions with their evidence, and an engine with one user breaks rules
  6 and 7 of the rules against overflow.
- **Choosing fewer ideas.** Offered one by one; the person chose all five.

## Consequences

- About 30 lines are left free once the five are built, if the estimates
  hold. The total is a limit, not a target: what is not used stays unused.
