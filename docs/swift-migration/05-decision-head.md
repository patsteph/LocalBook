# Decision head for the fast layer (2026-12-03)

The living copy is the Claude Doc "Decision head for the fast layer"; this is the record on `dev`.

**Answer in one paragraph.** A self-training decision head is a sound System 1 for the routing half of the fast jobs and costs
nothing to run: one prototype per action in the vector space EmbeddingGemma 2 already computes for every question, taught by the
big model's own calls and by the user's corrections, gated by a frozen gold set. It cannot write, so follow-ups and query rewrites
still need a generative model. Whether any of it enters the app is decided by the lab against the pass bar below, on a 16 GB Mac
profile; the app changes nothing until a set-up clears it.

**Today.** Old app: Gemma 4 E4B (System 2) + Phi-4-mini 3.8B (System 1: intents, follow-ups, classify); on 16/18 GB M2/M3 Macs the
big model took 10–18 s, which made the split worth having. Swift app: one answer model, no fast model; rules, EmbeddingGemma and
MiniLM already cover question type, retrieval and re-ranking; follow-ups, query rewrites, agent intents and small JSON still go to
the big model.

**Design.** `FastJobs.DecisionHead`: a prototype (mean of normalised vectors) per action over the 12 Ask-bar routes; cosine to the
nearest prototype; margin to the runner-up is the confidence; below 0.05 the head is unsure and the big model decides. Closed form,
no gradient. Learns from two sources only: the big model's call when the head was unsure, and the user's corrections (another mode,
Go deeper, re-ask, dismissed follow-up); never from its own confident guesses. Retrain = move a mean; a retrained head replaces the
one in use only if `DecisionHead.accepts` (at least as right on the 24 held-out gold lines). Related work: on-device text
classification tasks on one shared encoder in closed form (arXiv 2612.00445); analytic classifiers that do not overwrite old
boundaries (ECCV 2026 spotlight 6074).

**Risks and holds.** Feedback collapse → own guesses are never examples. Drift → gold-set gate. New action → seed lines ship in
code, unsure until taught. Writing jobs → stay on a generative model. Privacy → examples live in the app's memory database on the
device. 16 GB Mac → every run is projected onto the M2 16 GB profile and the bar is set there. Complexity → lab-only behind the
Developer tools switch until the bar is cleared.

**What the lab measures (Settings › Models › Lab › Fast jobs).** 24 held-out routing lines over 12 actions, 3 follow-up cases, 3
rewrite cases, graded by rule; seconds per job; times projected onto a profile by memory bandwidth (labelled a projection); memory
fit against the profile's working set. The proof is the same run on a real 16 GB Mac.

**The bar (fixed 2026-12-03, before any result; `FastJobs.verdict`).** Against the answer model alone on M2 · 16 GB: no loss
(routing at least as right; follow-ups and rewrites ≥ 90 % of its scores); the fast jobs take ≤ half its time and save ≥ 2 s per
answer; the pair fits the working set with room (not tight); the head hands back ≤ 1 in 10 lines as unsure. Nothing clears it →
keep the app as it is.

**Candidates (all Qwen-free).** Answer model alone (baseline). Phi-4-mini 3.8B 4-bit (Microsoft; ~7 GB beside E4B, fits). Decision
head (nothing added; built, lab-only). Apple on-device Foundation Model (not built; needs Apple Intelligence on). Gemma 4 E2B (set
aside: a smaller sibling shares the big model's blind spots).

**Next.** Run the course on the M5 (Sitting 2 step 37), then on a 16 GB Mac; only if a set-up clears the bar, a build flight adds the
fast role with the learning loop and a kill switch. Not being built: a fast role in the app, a swappable embedder, any download the
loaders cannot run.
