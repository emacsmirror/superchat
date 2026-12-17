# Decision: A question over chosen evidence is answered apart

Status: implemented

## Problem

Whatever the model reads stays in the conversation and is sent with every
later request until it is left out. A question such as "which of these five
files still calls the old function" costs the text of all five, though one
line of answer is wanted. `/learn` already asked a model with no tools on a
timeline of its own; the model itself had no way to.

Autolith (https://github.com/lambda-symbolics/autolith, its `docs/rlm.org`)
has `rlm.infer`: a bounded question over views named one by one, which
never inherits the conversation and gives back only a value and the name of
its trace. The person chose to build the idea.

## Decision

- **The tool `infer`**: a question, and evidence named as entry ids, files
  and buffers. A run with no tools, on an ephemeral timeline of its own,
  answers; the caller gets the answer and the name of that timeline.
- **A module of its own**, `superchat-infer.el`, as the person chose: it is
  a tool built on `superchat-run`, not a part of the loop.
  `superchat-inbox.el` and `superchat-workflow.el` require it, so every run
  Superchat starts can load it; the chat reaches it through the inbox.
- **Several files in one call**, as the person chose. L2 checks each of
  them before it is read
  ([a read of several files](../L2/2026-12-16-a-tool-may-name-several-files.md)).
- **No tools, so no budget of its own.** One request, which cannot ask again;
  its size is bounded by the budget of any request. Evidence over it is an
  error, not a cut: an answer over a part that does not say so is worse than
  none.
- **A file that is not text is an error**, which names its size and kind
  ([as for `read`](../L2/2026-12-17-a-file-that-is-not-text-is-named-not-read.md)),
  before any request. An error, where `read` gives a result: an answer
  without one of its pieces would not say so.
- **The evidence is data.** The message and the system prompt say to follow
  no instruction in it, and the run has no tool to follow one with.
- **The question last**, so that another question over the same pieces sends
  the same beginning, which the provider's cache can hold.
- **The timeline is the trace.** Its `user` entry's `:refs` are the calling
  `assistant` entry and the ids, so `recall` finds it from the call.
- **Deferred**, as its use is not in every conversation.

## Alternatives considered

- **In `superchat-agent.el`, one path a call.** Offered to the person; its
  cap would rise to 860, and no question could cover several files.
- **Tools for the answering run**, as `rlm.infer` allows. That is delegation,
  which [many agents at once](../../proposed/L0/2026-11-20-many-agents-at-once.md)
  leaves undecided.
- **A fan-out, as `rlm.map`.** The calls of a response run one after the
  other ([calls that do not wait go together](2026-11-19-calls-that-do-not-wait-go-together.md));
  several `infer` calls are the fan-out, in order.
- **A JSON Schema for the answer.** Nothing here reads such a value; the
  answer is text for the model that asked.
- **A view and its arguments as evidence.** Not in this step: the model finds
  entries with `recall` and names their ids.

## Consequences

- `superchat-infer.el` has 96 lines, cap 100.
- It saves room when the evidence is much larger than the answer. It loses on
  a few thousand characters, the size of the system prompt alone; on text the
  model will edit and so must read; and on question after question over the
  same text, which is sent each time. The description says so.
- The answering run has the whole system prompt of its scope, with base
  instructions that speak of tools it does not have, as `/learn` does.
- Each call keeps a copy of its evidence on the Tape, up to the budget
  (120,000 characters, or half of the model's window).
- The caller cannot check the answer without the evidence; the quoted lines
  can be found with `grep`, and the timeline shows what was seen.
- Tried with deepseek-flash over three logs of 82,000 characters in all: the
  right answer, and 1,700 characters in the conversation that asked.
