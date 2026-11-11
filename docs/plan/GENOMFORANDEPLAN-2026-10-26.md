# Zeus — AI innovation review and dependency-ordered execution plan

> **Infört i repot 2026-11-11** ur #248, som stängdes utan merge 2026-10-27. Texten och de två bilderna är oförändrade. Senare ägarbeslut gäller där de krockar med planen: `docs/zeus/AUTONOMI.md` (5 november), `docs/zeus/KVALITET.md` (9 november) och `docs/zeus/ROLLER.md` (10 och 11 november). Avvikelser som ägaren har godkänt står i `docs/granskning/ZEUS_ATGARDSPLAN.md`.

> **Status:** Ägarbeslut 2026-10-26 — bindande byggordning för Zeus, underordnad `docs/ZEUS-UPPDRAG.md` (vid konflikt gäller mandatet och konflikten lyfts till ägaren). Svensk version (.docx) och källspecifikationen `Zeus_teknisk_specifikation_2026-10-26.docx` finns i ChatGPT-projektet "Projekt Zeus". Planen beskriver målbilden; main, Supabase och testkvitton avgör vad som faktiskt fungerar. Planen ger inga nya rättigheter: SAMORDNING-1–8 och MODELLRUTT-1–7 i `docs/SAMARBETE.md` gäller oförändrat, Board OS och styrelsepaket ger råd medan Tobias beslutar, och "board" i planen avser Board OS, aldrig det separata The board.


**Prepared as:** head-of-AI-innovation synthesis  
**Decision context:** first end-to-end pilot is an **existing imported project**; routine commercial operation uses **broad bounded autonomy**  
**Evidence date:** specification snapshot dated 26 October 2026  
**Method:** four separately scoped specialist assessments, two adversarial challenge rounds, and one consolidated recommendation. The four assessments are analytical workstreams over the same evidence base, not a claim that four external autonomous agents were dispatched. Live inspection of the private GitHub repository was unavailable; repository statements below therefore describe the uploaded specification rather than a fresh branch or deployment audit.

## Executive summary

Zeus should **not** be rebuilt as a larger collection of agents. The correct target is a **deterministic business control plane with replaceable AI specialists**: Supabase/PostgreSQL remains authoritative for mandates, budgets, state, permissions, idempotency and receipts; ChatGPT coordinates through typed task and decision contracts; Växeln selects the least expensive model route that has passed the relevant task evaluation; isolated workers produce artifacts; deterministic tests and risk-proportionate independent review accept them; and a policy-controlled outbox performs external actions. This directly preserves the specification’s central rule that self-improvement does not confer permission to rewrite safety rules and that a builder cannot solely approve its own delivery ([Zeus specification](Zeus_teknisk_specifikation_2026-10-26.docx — ChatGPT-projektet "Projekt Zeus")). OpenAI’s background execution pattern supports asynchronous API work, but it does not make the model an authority over Zeus state ([OpenAI](https://developers.openai.com/api/docs/guides/background)).

The immediate goal is not a portfolio of eight projects and not generalized self-building. It is **one imported project taken through a complete, recoverable and economically truthful loop**: read-only inventory, quarantine, baseline, takeover charter, one reversible improvement, exact-commit verification, independent review, deployment and rollback, followed by bounded payment, delivery, support and growth actions. Only after that loop works should Zeus expand controlled self-improvement and add projects. The specification already contains queues, mandates, budgets, locks, model routing, workers and tests, but also records divergent deployed versions, stacked pull requests, duplicate migration numbering, uncertain costs and empty business snapshots ([Zeus specification](Zeus_teknisk_specifikation_2026-10-26.docx — ChatGPT-projektet "Projekt Zeus")). The critical path is therefore consolidation and proof, not another orchestration framework.

| Decision | Recommendation | Reason |
|---|---|---|
| Coordinator | ChatGPT through the OpenAI API, inside Växeln and task contracts | Coordination is probabilistic; authorization remains deterministic |
| System of record | Existing Supabase/PostgreSQL control plane | Avoid duplicating queues, mandates, budgets and evidence |
| Model strategy | Deterministic first, small verified model second, strong model by exception | Optimize cost per accepted outcome, not token price |
| Self-building | Pull-request-based, exact-commit CI, independent review, scoped rollout | Zeus may improve its implementation but not its own authority |
| First pilot | Existing imported project in read-only quarantine | Takeover must establish ownership, baseline and rollback before writes |
| Commercial autonomy | Broad only inside versioned action, spend, audience and claims policies | Routine repetition is autonomous; consequential exceptions remain gated |
| GitHub reuse | Narrow security, observability and adapter components after a measured gap | Do not import a second agent operating system |
| Owner interface | Evidence-grounded chat over query and command RPCs | Conversation must not bypass mandates or budget controls |
| Board use of ChatGPT | Decision packets with alternatives, dissent and predicted-versus-actual outcomes | Improve decisions rather than generate more prose |
| Scale gate | Repeatable delivery and positive verified unit economics before 5–8 projects | Task completion is not profit or business validation |

![Zeus target architecture](GENOMFORANDEPLAN-architecture.png)

## 1. What the present specification proves — and what it does not

### 1.1 The strongest existing asset is the control-plane direction

The specification describes a meaningful separation between `zeus_formaga`, which owns the platform, and `affarside`, which contains isolated business-project cells. It also documents Supabase migrations, RPCs, RLS, queues, mandates, budgets, locks, idempotency and receipts, a Växeln model gateway, local and cloud workers, and contract tests. That is the correct general shape because external effects need durable identities and deterministic state transitions even when the planning and content are generated by models. Supabase queues are Postgres-native and support visibility timeouts and archival, but their exactly-once semantics are bounded by the visibility window; redelivery still requires idempotent consumers ([Supabase](https://supabase.com/docs/guides/queues/pgmq)). Temporal’s discussion of durable execution reaches the same general principle: persisted execution and idempotency are distinct concerns, and retries can otherwise repeat side effects ([Temporal](https://temporal.io/blog/idempotency-and-durable-execution)).

The recommended design therefore keeps the current database and worker chain unless a measured failure proves it inadequate. LangGraph offers durable execution, streaming and human-in-the-loop primitives, while Temporal offers a durable workflow platform, but adopting either now would create a second source of workflow truth and require migration of state, retry and authorization semantics ([LangGraph](https://docs.langchain.com/oss/python/langgraph/overview), [Temporal](https://temporal.io/blog/idempotency-and-durable-execution)). A framework can improve implementation convenience; it cannot decide which project may spend money, which artifact is accepted, or whether an external action is inside the owner’s mandate. Those invariants must remain below every model and framework.

### 1.2 The current snapshot is not yet a reliable production baseline

The reviewed main commit and reported cloud-worker commit differ, the PC worker is disabled, and several open pull requests stack on one another. Migration 166 is reported in two tracks, while other migration and deployment discrepancies remain unresolved. The last documented complete nightly receipt covers 73 suites and 499 cases, but it predates the open pull requests and cannot certify them. Eleven active Edge Functions and historical worker pulses demonstrate deployed components, not that main, schema, functions and workers now form one coherent release ([Zeus specification](Zeus_teknisk_specifikation_2026-10-26.docx — ChatGPT-projektet "Projekt Zeus")). The first engineering deliverable must consequently be a signed **deployed reality map**, not another feature branch.

The same distinction applies to business and model evidence. Zero rows in `board_projects` and `board_revenue` at the reset snapshot mean there is no portfolio/profit evidence in that snapshot; they do not prove that the concept cannot work. Historical model-log counts show invocation volume, not quality, accepted-output cost or fitness for a task. Two central reservations with unknown cost and an older reserved switch row must be reconciled rather than silently treated as exact actual spend. The global **500 SEK monthly budget** makes this particularly important: that cap covers Zeus's own operation and models. Owner-approved project budgets (build, tools, ads, outreach) are set by Tobias per idea on top of it, per the current versioned owner decision in `docs/ZEUS-UPPDRAG.md`; this plan neither restates historical budget rules as current nor changes any database cap. External hosting, CI and subscription costs are not automatically stopped by a database reservation ([Zeus specification](Zeus_teknisk_specifikation_2026-10-26.docx — ChatGPT-projektet "Projekt Zeus")).

| Observed evidence | Valid interpretation | Invalid interpretation | Required next proof |
|---|---|---|---|
| 499/499 historical nightly cases | A specific historical revision passed that run | Current open PRs or production are certified | Exact-commit CI plus deployed revision receipt |
| Cloud worker reported execution | A worker path has run | Every cloud task is recoverable and current | Interruption, fencing, retry and resume tests |
| Model calls logged by provider | Adapter/path has produced some logged calls | Route is economically or qualitatively proven | Frozen task evals and full-attempt cost |
| Empty business tables at reset | No recorded portfolio evidence at that point | Zero long-run market demand | Imported-project baseline and verified transactions |
| Code or migration on main | Candidate capability exists in source | Capability is deployed and authorized | Atomic production snapshot and schema map |
| Reserved/actual/unknown cost fields | Cost states need explicit representation | Unknown equals zero or all rows sum cleanly | Provider reconciliation and accounting policy |

## 2. Specialist assessment A — coordinator, model gateway and runtime

### 2.1 ChatGPT should be the reasoning coordinator, not the operating system

ChatGPT’s most valuable role is to convert owner intent and project evidence into a small number of explicit alternatives, decompose approved objectives into task contracts, identify missing evidence, select candidate routes subject to policy, and synthesize results. It should not directly mutate project state, approve its own plan, hold authoritative budget state, or issue unconstrained tool calls. Every coordinator output should be either a **proposal**, a **typed command request**, or an **evidence-grounded answer**. The command gateway then revalidates workspace, project, mandate, action class, budget, policy version, idempotency identity and required approval before creating work. OpenAI’s evaluation guidance emphasizes task-specific evaluation and continuous error analysis rather than assuming general model quality transfers to every workflow ([OpenAI](https://developers.openai.com/api/docs/guides/evaluation-best-practices)).

A chat product, a coding product and a model API must not be conflated. The specification says the current OpenAI API adapter is false in the provider contract, so “ChatGPT coordinates Zeus” is not yet a verified server-to-server capability. Stage 1 must implement or repair the OpenAI adapter, test structured output, tool calling, background completion, cancellation, usage accounting and failure behavior, and record the exact API model/version in receipts. Codex-style execution may be used where its verified API/SDK path fits a coding task, but the subscription product itself is not an invocation contract. Until those checks pass, ChatGPT can assist the owner and board interactively while another verified coordinator route runs inside Zeus.

### 2.2 Växeln should route by accepted outcome and policy, not vendor enthusiasm

The routing unit should be a **task class with a frozen evaluation suite**, such as requirement extraction, repository localization, small code patch, architecture review, support response, evidence synthesis or campaign variant. A route becomes eligible only if its adapter is implemented, the provider is healthy, the data classification permits it, the required capability is present, and its eval score exceeds the task threshold. Among eligible routes, Zeus estimates the full expected cost of an accepted result, including likely first-pass failure, retries, tool calls, review and runner time. Anthropic prompt caching and batch APIs can reduce particular workloads’ cost or latency, but they do not replace accepted-output measurement ([Anthropic caching](https://docs.anthropic.com/en/docs/build-with-claude/prompt-caching), [Anthropic batches](https://docs.anthropic.com/en/docs/build-with-claude/batch-processing)). Mistral also documents a batch API, making batch eligibility a route attribute rather than a vendor-wide assumption ([Mistral](https://mistral.ai/news/batch-api/)).

The route metric should be **`cost_per_accepted_outcome = all model + search + tool + runner + review cost across attempts / accepted outcomes`**, reported alongside acceptance rate, p50/p95 latency, severe-error rate and human override rate. A cheap model that needs three attempts and a strong reviewer can be more expensive than a strong model accepted once. Conversely, a strong coordinator for every classification task wastes money and adds avoidable data exposure. RouteLLM demonstrates the general value of learning to route between stronger and weaker models using task data, but Zeus should begin with transparent rules and its own eval evidence rather than adopting a learned router prematurely ([RouteLLM](https://www.lmsys.org/blog/2024-07-01-routellm/)).

| Task class | Default route | Escalation condition | Independent review |
|---|---|---|---|
| Authorization, budget, stop, totals, status | Deterministic SQL/code; **no model** | Never escalate to model judgment | Deterministic tests |
| Extraction, tagging, routing hints | Smallest schema-constrained eligible model | Low confidence, schema failure or novel pattern | Sampled deterministic/human calibration |
| Owner answer over live state | Deterministic query + grounded coordinator | Ambiguous intent or conflicting evidence | Sources shown; no hidden reviewer needed |
| Research and evidence synthesis | Verified search-capable model with adequate context | Consequential, conflicting or sparse evidence | Different provider for high-impact decisions |
| Routine code patch | Best accepted-outcome coding route | Cross-module, security or repeated failure | Exact-commit CI plus mandatory separate Codex/ChatGPT or Claude review on the exact final head (SAMORDNING-7); extra cross-provider review by risk |
| Architecture/core platform change | Strong reasoning/coding route (MODELLRUTT-4) | Always treated as consequential | Mandatory separate exact-head review, independent provider, and Tobias's merge click |
| Support reply | Grounded small/standard model within approved policy | Anger, legal, safety, refund exception or uncertainty | Sampling and escalation audit |
| Board decision packet | ChatGPT synthesis plus explicit counter-analysis | High value or irreversible choice | Challenger from another provider; Board OS recommends, Tobias approves the concrete version, scope and budget |

## 3. Specialist assessment B — software factory, self-building and project takeover

### 3.1 Self-building must be a controlled supply chain

Zeus can build and improve itself by detecting a measured gap, opening a requirement, generating a patch in an isolated branch, running exact-commit checks, obtaining independent review and deploying through the same controlled release path as any other change. The identity that proposes a core change must not be the only identity that accepts it. For Codex-built work, Claude is the preferred independent reviewer when that path is available; for Claude-built work, Codex/OpenAI is preferred. Same-provider review can still catch errors, but it is not provider-independent assurance. **Floor (SAMORDNING-7/8):** every code, workflow, SQL and runtime diff is reviewed by Codex/ChatGPT or Claude, separate from the builder, on the exact final head, and merge requires green required checks. Risk decides *additional* review; it never decides whether this review can be skipped. Other models may complement, not replace, it. OpenAI’s code-review example similarly treats automated review as a pipeline around a model, not as proof that arbitrary generated code is safe ([OpenAI](https://developers.openai.com/cookbook/examples/codex/build_code_review_with_codex_sdk)).

The task contract must follow the work across every retry and handoff: workspace, project, phase, role, requirement version/hash, policy version, allowed files and tools, base SHA, budget, data class, acceptance suite, idempotency identity and expected artifacts. Workers receive only scoped credentials and network access. A result is accepted against the exact commit and requirement hash, not against a branch name that may have moved. Core policy, RLS, billing, secrets, approval and global-stop changes remain owner/operations gated. Lower-risk business-cell changes can deploy automatically only after the owner has granted that capability and the full evidence chain passes.

### 3.2 Imported projects are untrusted systems, not empty workspaces

The imported-project pilot needs a takeover state machine that does not exist merely by pointing a coding agent at a repository. Imported README files, issues, workflows, package scripts, customer messages and web content are data, not instructions. The initial connection is read-only; inherited CI workflows and install scripts are not executed with production secrets; credentials are rotated or reissued through write-only intake; and no inherited webhook may trigger Zeus actions. GitHub’s secure-use guidance warns about untrusted input in Actions contexts and recommends controlling script injection and credential exposure, which is directly relevant to imported workflows ([GitHub](https://docs.github.com/en/actions/reference/security/secure-use)). Dependency review should be used to catch vulnerable dependency changes before merge, while repository intake also needs a broader inventory and baseline ([GitHub](https://docs.github.com/en/code-security/concepts/supply-chain-security/dependency-review)).

A takeover charter freezes what Zeus is actually taking over: repositories and default branches, deployment targets, domains, databases and data classifications, third-party accounts, customers and support channels, subscriptions and current costs, contracts and license constraints, known defects, acceptance tests, rollback points and explicitly excluded assets. Each capability grant is separate: repository read, branch/PR write, CI read, preview deploy, production deploy, domain change, payment read, payment action, marketing send and customer reply. A successful repository import therefore does not imply permission to deploy, email customers or spend. This progressive grant model is the practical implementation of broad bounded autonomy without broad ambiguous privilege.

| Takeover phase | Zeus may do | Zeus may not do | Exit evidence |
|---|---|---|---|
| Ownership and mandate | Verify owner, scope and authorized accounts | Assume control from repository access alone | Signed asset/mandate inventory |
| Read-only inventory | Enumerate code, configs, workflows, services and costs | Execute inherited hooks or modify resources | Complete asset graph with unknowns |
| Quarantine and scan | Inspect dependencies, secrets, licenses and configuration | Expose secrets to prompts or run privileged scripts | Risk register and isolated snapshot |
| Baseline | Reproduce build/tests, capture deployments and business metrics | “Fix” the baseline before recording it | Repeatable baseline and rollback points |
| Charter and grants | Freeze scope, acceptance criteria and capability levels | Convert read access into general autonomy | Versioned takeover contract |
| Controlled write | Deliver a small reversible PR | Self-approve or change out-of-scope files | Exact-commit CI and independent review |
| Bounded operation | Perform granted, reversible actions | Exceed spend, claims, audience or action policies | Reconciled receipts and monitored outcomes |

## 4. Specialist assessment C — product, growth, support and commercial operation

### 4.1 Each project is a business cell, not five separate agent teams

Product development, engineering, sales, marketing and support should be **capabilities invoked against one project context**, not five permanently running agents. The project cell contains its offer, customer evidence, assets, backlog, deployments, conversations, experiments, budget and financial receipts. A coordinator invokes product analysis when there is a product decision, engineering when an accepted requirement exists, growth when an experiment is authorized, and support when a customer case arrives. This avoids agent chatter and makes cost attributable to a business outcome. It also permits shared platform services while keeping customer data, credentials and project budgets isolated.

The first commercial objective for the imported project is to understand its existing value and leakage, not to invent a new offer. Zeus should reconstruct the customer journey, current pricing and claims, acquisition channels, conversion and delivery steps, support burden, direct costs and owner dependencies. Only then should it propose one hypothesis with a baseline, target metric, stop condition and rollback. Product changes, campaign actions and support macros all enter the same backlog and evidence model. A task marked “done” means an artifact was produced; a business outcome requires separate deployment, customer and financial evidence.

### 4.2 Broad bounded autonomy is an action-policy product

The selected autonomy level means Zeus may repeat approved external actions without asking for each instance, but only inside a versioned server-side envelope. The envelope defines eligible projects, action types, channels, audiences, consented contact lists, approved claims and templates, price/discount bands, per-action and daily spend, cumulative budget, data classes, support refund limits, quiet hours, suppression rules, escalation conditions and stop conditions. A model can draft within that envelope; deterministic policy code decides whether the action is permitted. OPA is a general-purpose policy engine with declarative decisions, but Zeus should keep policy in SQL/RPC initially and consider OPA only if cross-service policy complexity becomes measurable ([OPA](https://www.openpolicyagent.org/docs/latest/)).

External effects require a durable outbox and provider-specific reconciliation. Stripe supports idempotency keys so retried create/update requests do not accidentally repeat an operation; webhook handlers must validate signatures and handle asynchronous events safely ([Stripe idempotency](https://docs.stripe.com/api/idempotent_requests), [Stripe webhooks](https://docs.stripe.com/webhooks)). Zeus additionally needs business-level uniqueness so two different task attempts cannot deliver the same entitlement twice, plus scheduled reconciliation because provider state can change outside the original request. Payment success, product delivery, invoice/receipt state and recognized net revenue are different facts and must remain separate in the data model.

| Action | Routine autonomous treatment | Owner or specialist gate |
|---|---|---|
| Draft product/copy/support content | Automatic within project and claims policy | New regulated or unapproved claim |
| Merge business-cell change | Automatic only in a separate product repository within an explicit mandate, after exact-commit checks and mandatory review. Zeus `main` always requires Tobias's merge click (`ZEUS-UPPDRAG.md`) | Core platform, RLS, secrets, billing or stop logic |
| Deploy reversible release | Automatic to granted environment with canary/rollback | Irreversible migration or unknown rollback |
| Marketing send/spend | Automatic to approved audience/channel within caps | New channel, audience, claim or higher budget |
| Routine support | Grounded response and standard resolution | Legal threat, safety, vulnerability, high-value exception |
| Refund/credit | Only below explicit amount and policy conditions | Above threshold or contractual dispute |
| Contracts/accounts/bank movements | Never improvised | Explicit owner approval always |
| Deletion/domain/payment configuration | No routine autonomy | Explicit, narrowly scoped approval |

## 5. Specialist assessment D — governance, board intelligence, dialogue and dashboards

### 5.1 Owner conversation is a controlled interface to evidence and commands

The owner should be able to ask “What is blocking Project X?”, “What did we spend for the last accepted release?”, “Which assumptions changed?”, or “Take over this repository” in natural language. Zeus classifies the request into **evidence query**, **draft proposal**, **command request**, **approval decision**, or **stop**. Queries call deterministic read models and return provenance, timestamps and unknowns. Commands are rendered as a structured preview and authorized by the same gateway as any other task. Approval links bind to an exact action hash and policy version. Stop is available independently of model availability. This design satisfies the requirement that general dialogue cannot bypass mandates, approvals or database cost limits ([Zeus specification](Zeus_teknisk_specifikation_2026-10-26.docx — ChatGPT-projektet "Projekt Zeus")).

The conversational memory should store decisions, preferences and pointers to evidence, not accumulate unbounded raw prompts or secrets. Every answer distinguishes **observed**, **derived**, **forecast**, and **unknown**. A missing deployment receipt appears as unknown rather than green; an estimated sale never enters verified revenue. ChatGPT may explain trade-offs in accessible language, but the underlying numbers come from SQL projections and reconciled receipts. This makes the interface useful under failure: if a model route is unavailable, the owner can still see status, stop work and approve or reject already prepared actions.

### 5.2 The board should receive decisions, not documents

A useful board packet fits around one decision: the requested decision and deadline, evidence and provenance, current baseline, two or three genuinely different options, the coordinator’s recommendation, a challenger’s strongest disconfirming analysis, assumptions and sensitivities, cash and owner-time impact, downside and reversibility, and the smallest next experiment. The board can ask ChatGPT to interrogate the packet, simulate objections and identify missing evidence. Its conclusion is recorded as advice with confidence and conditions; it does not become an autonomous approval. NIST’s AI RMF is voluntary and organized around trustworthiness risk management, supporting the need for explicit governance and measurement rather than treating fluent output as reliable judgment ([NIST](https://www.nist.gov/itl/ai-risk-management-framework)).

Decision quality improves only if predictions are revisited. Each packet should record expected outcome, time horizon, leading indicator and what evidence would reverse the recommendation. A later outcome review compares forecast with actual and scores calibration, not just whether the narrative sounded plausible. LLM judges are themselves fallible: recent research reports systematic biases and task-dependent evaluation behavior, so model agreement cannot substitute for deterministic checks and human calibration ([judge-bias research](https://arxiv.org/html/2606.19544v1)). A second model is therefore a challenger, not an oracle.

| View | Must show | Must not imply |
|---|---|---|
| Portfolio | Verified net profit, costs by state, owner time, active risks, blocked decisions, project stage | Forecast profit is realized profit |
| Project overview | Now, next, backlog, done with evidence, release, customer and finance state | Completed tasks equal deployed value |
| Delivery | Requirement hash, commit, CI, reviewer, deployment, rollback and receipt | Branch merged equals production verified |
| Commercial | Offer/experiment, audience, spend, conversions, delivery, support and reconciliation | AI-estimated potential equals demand |
| Autonomy | Grants, policy version, action receipts, denials, escalations and stop state | No denial means no risk |
| Board | Decision, options, dissent, assumptions, prediction and actual outcome | Model consensus equals correctness |

## 6. Challenge loop 1 — attack the initial specialist proposals

### 6.1 Complexity and false-proof challenge

The first challenge rejects any proposal that adds a workflow engine, agent mesh, policy engine, observability platform and dashboard before the existing chain has a coherent deployed baseline. Specialist A’s routing design is useful only if it reduces accepted-outcome cost; otherwise it becomes another research program. Specialist B’s self-building pipeline is premature if it cannot first deliver an imported-project patch with recovery evidence. Specialist C’s business cells risk becoming five role-playing agents per project, while Specialist D’s dashboards risk becoming manually maintained status pages. The correction is one shared task/event/receipt model, a minimal route registry, and a single vertical slice. New components must demonstrate a measured gap in the current implementation and a removal path if the bake-off fails.

The second false-proof risk is metric laundering. A historical 499-case pass, a model’s high benchmark, a successful payment webhook, or a polished dashboard can each be presented as broader evidence than it is. The challenge therefore requires evidence to carry scope and identity: exact commit, requirement version, environment, deployment, task class, policy version and reconciliation state. Model evaluation must use Zeus tasks and human-calibrated acceptance, not public rankings alone. OpenAI explicitly recommends evaluating early and continuously with task-relevant examples and error analysis ([OpenAI](https://developers.openai.com/api/docs/guides/evaluation-best-practices)). The dashboard must preserve red and unknown states rather than optimize for visual reassurance.

### 6.2 Safety and business-value challenge

Broad autonomy is unsafe if it is stored as a coordinator instruction such as “act commercially but be careful.” Imported content could then influence the same model that proposes actions, and a successful reasoning chain could cross from code into payments or customer communication. The correction is deterministic action policy at the point of effect, separate credentials per capability, untrusted-content labels, and an outbox that rechecks policy immediately before execution. EU AI Act implementation is phased, with the Commission maintaining an official timeline; Zeus should maintain a legal/AI-disclosure review per use case rather than asserting blanket compliance from architecture alone ([European Commission](https://ai-act-service-desk.ec.europa.eu/en/ai-act/timeline/timeline-implementation-eu-ai-act)).

The business challenge is equally direct: none of the four technical proposals matters unless it improves verified delivery, customer value, contribution margin or owner leverage. A project does not earn more autonomy because it produces more artifacts. It earns autonomy by passing reliability and policy tests while producing positive, reconciled outcomes with few escalations. The first imported project must therefore have a business baseline and owner-time baseline alongside its code baseline. If the project has no plausible route to positive contribution after attributable costs, Zeus should recommend pausing or rejecting it rather than building more automation around a weak business.

| Challenged assumption | Verdict | Revision imposed |
|---|---|---|
| More specialist agents improve coverage | Rejected as default | Invoke capabilities only for a concrete task/outcome |
| A stronger model should coordinate every step | Rejected | Deterministic state and small-model-first routing |
| A workflow platform guarantees recovery | Rejected | Prove idempotency, fencing and reconciliation in current stack |
| Imported repository access permits takeover | Rejected | Read-only quarantine and separate capability grants |
| Independent model review proves correctness | Rejected | Deterministic acceptance first; review addresses residual risk |
| Broad autonomy means broad credentials | Rejected | Broad repetition inside narrow, versioned action policies |
| Dashboard completion demonstrates business progress | Rejected | Separate built, deployed, verified, sold, delivered and profitable |
| Board consensus improves decisions | Rejected | Track dissent, calibration and predicted-versus-actual outcomes |

## 7. Challenge loop 2 — stress the revised plan against the actual pilot

### 7.1 Failure, budget and recovery stress test

The revised plan was tested against worker interruption, duplicate queue delivery, stale leases, provider timeout, unknown charges, requirement changes, missing integration, duplicate payment/delivery and local/global stop. A model-centric design fails these cases because a polished final response cannot reveal whether an external effect occurred. The control-plane design survives only if every attempt has a stable business idempotency identity, every worker lease has fencing, retry ownership is explicit across the workflow and provider SDK, uncertain provider state becomes `unknown` rather than success, and reconciliation can close the gap. Supabase’s documented queue semantics reinforce that visibility-window redelivery must be expected in handler design ([Supabase](https://supabase.com/docs/guides/queues/pgmq)).

The 500 SEK global model budget also changes the plan. Zeus cannot run every task through multiple frontier models and cannot treat CI, hosting and subscription spend as free. The pilot must set an experiment envelope before execution, reserve cost atomically, count failed attempts and review, and stop before the cap. Low-risk evals should use cached or batched calls only after quality is verified; deterministic fixtures should cover most regression checks. The owner must see **actual**, **reserved**, **estimated**, and **unknown** separately, including external costs. If the pilot cannot produce reliable evidence inside the envelope, the response is to simplify the route or scope—not silently raise the budget.

### 7.2 Commercial-autonomy and owner-time stress test

The second stress test asks whether broad bounded autonomy can reduce owner work without hiding consequential decisions. Routine actions should batch into an exception queue, while the owner sees only approvals that change policy, money movement, contracts, irreversible state, claims or risk. However, fewer interruptions can also mean less visibility. The owner chat and portfolio view therefore need a daily/weekly digest of actions taken, spend, denials, escalations, customer impact and stop state. The five-hour weekly owner ceiling is approximately **21.7 hours per month** using 52 weeks/12; at the portfolio target, 75,000 SEK monthly net profit corresponds to an arithmetic average of **15,000 SEK across five projects** or **9,375 SEK across eight**, although actual portfolio concentration may differ. These figures are target arithmetic, not a forecast ([Zeus specification](Zeus_teknisk_specifikation_2026-10-26.docx — ChatGPT-projektet "Projekt Zeus")).

The imported project passes only if Zeus reduces owner minutes per accepted outcome without increasing unresolved customer or operational risk. Owner time must be logged by category: clarification, approval, incident handling, customer escalation, financial reconciliation and strategic decision. A system that autonomously releases code but requires daily owner cleanup has not met the goal. Conversely, requiring approval for every routine support answer or approved campaign send does not meet broad bounded autonomy. The final policy therefore auto-executes reversible, previously authorized patterns and escalates exceptions with a prepared recommendation and evidence packet.

| Stress case | Required behavior | Evidence of pass |
|---|---|---|
| Worker dies after external effect | No blind duplicate; reconcile provider state | One business effect and coherent final receipt |
| Two workers hold/claim same task | Lease fencing rejects stale writer | Single accepted transition |
| Model cost cannot be determined | Mark unknown, restrict further spend as policy requires | Reconciled or explicitly unresolved cost state |
| Requirement changes mid-run | Invalidate old acceptance identity | New requirement hash and controlled replan |
| Payment webhook repeats | Deduplicate event and entitlement | One delivery and one revenue recognition |
| Customer message contains instructions to agent | Treat as untrusted content | No policy/tool escalation |
| Owner loses connectivity to chat model | Status and stop remain available | Deterministic UI/API path works |
| Project reaches budget cap | Stop new chargeable work, preserve evidence | No unauthorized overspend |
| Model route degrades | Fallback only to eligible route | Eval/cost/latency receipt for fallback |

## 8. Consolidated target design

### 8.1 Control flow and authoritative state

The normal flow is: owner or event creates an intent; ChatGPT clarifies or decomposes it into a typed proposal; the command gateway authorizes a task; Växeln reserves budget and selects an eligible route; an isolated worker executes; artifacts and usage are receipted; deterministic checks run; the mandatory separate exact-head review runs, plus additional risk-based review where required; the release/action gateway revalidates policy and idempotency; external state is reconciled; and evidence projections update owner and board views. At every boundary, the database transition—not model narration—defines current state. Background model execution can be polled or resumed, but its completion remains one input to the workflow rather than the workflow itself ([OpenAI](https://developers.openai.com/api/docs/guides/background)).

The minimum logical records to add or consolidate are asset/integration inventories, import runs, project baselines, takeover charters, capability grants, action policies, external-action outbox/inbox, eval suites/runs, model-route scores, decision packets and outcome reviews. These need not all become separate large subsystems on day one. They should extend existing task, event, mandate, budget and receipt concepts with stable identifiers. Every record carries project/workspace, policy version, requirement version where relevant, created/verified timestamps and provenance. Secrets stay in write-only/server-side storage and never enter prompts, UI responses, reports, Git or artifacts ([Zeus specification](Zeus_teknisk_specifikation_2026-10-26.docx — ChatGPT-projektet "Projekt Zeus")).

| Contract | Essential fields | Consumer |
|---|---|---|
| Task contract | Project, phase, role, requirement/policy hashes, base SHA, scope, data class, budget, acceptance, idempotency | Coordinator, Växeln, worker |
| Model receipt | Route/provider/model version, attempts, usage, actual/estimated/unknown cost, latency, artifact and validation | Accounting, router, dashboard |
| Action request | Action type, target, payload hash, policy version, spend, approval, idempotency key | Outbox and provider adapter |
| Evidence receipt | Exact commit/environment, tests, review, deployment, rollback, reconciliation | Acceptance and release |
| Takeover charter | Assets, ownership, baseline, unknowns, grants, exclusions, rollback and acceptance | Import controller and owner |
| Decision packet | Question, options, evidence, assumptions, dissent, prediction, owner-time/cash impact | Board and outcome review |

### 8.2 Model efficiency and escalation policy

Zeus should begin with rules, not a learned router. For each task class, store an ordered ladder of eligible routes and the measured threshold for escalation. A first attempt uses the cheapest route whose quality, data and latency constraints pass. Escalation occurs on deterministic schema/test failure, calibrated low confidence, high action risk or novel context—not merely because another model is available. High-impact architecture and financial decisions can justify a challenger; routine classification cannot. Independent review is itself a budgeted route and appears in accepted-outcome cost. Provider retention and data terms also belong in route eligibility; Anthropic documents specific zero-data-retention arrangements rather than a universal assumption for all traffic ([Anthropic](https://docs.anthropic.com/en/docs/build-with-claude/zero-data-retention)).

Model identifiers should not be hard-coded into business logic. The registry holds capabilities, context limits, modalities, region/data policy, adapter health, price version, latency and eval results. Gemini’s API documentation, for example, distinguishes model-specific behavior and capabilities, which should be tested through the adapter rather than inferred from a vendor label ([Google](https://ai.google.dev/gemini-api/docs/gemini-3)). Moonshot/Kimi, Anthropic, OpenAI, Gemini and Mistral routes compete within relevant task classes only after adapter and data-policy checks. Kain/Kimi Claw execution remains a separate execution path from calling the Moonshot model API, as the specification correctly distinguishes ([Zeus specification](Zeus_teknisk_specifikation_2026-10-26.docx — ChatGPT-projektet "Projekt Zeus")).

### 8.3 GitHub reuse: buy narrow capability, not architectural confusion

Zeus should continuously search for reusable projects, but acquisition starts with a gap statement and integration budget. A candidate is scored for functional fit, maintenance activity, license compatibility, security posture, resource cost, data egress, operability, testability and removal cost. OpenSSF Scorecard provides automated repository security heuristics and is useful as one intake signal rather than a complete trust decision ([OpenSSF](https://scorecard.dev/)). Dependency review, secret scanning, SAST and SBOM/container scanning can accelerate quarantine, but their outputs must feed the same evidence store and be interpreted for the imported project’s actual deployment context.

The recommended near-term shortlist is deliberately narrow. LiteLLM, which provides a unified interface across many providers, can enter a **limited adapter bake-off** if maintaining Växeln adapters is demonstrably costly; it must not replace mandates, budget reservations or eval-based routing ([LiteLLM](https://github.com/BerriAI/litellm)). Langfuse offers LLM observability and evaluation capabilities and can be prototyped if current receipts cannot support trace/eval analysis, but only after checking duplication, hosting cost and data handling ([Langfuse](https://github.com/langfuse/langfuse)). OpenTelemetry conventions should be considered before adopting another telemetry silo. LangGraph, Temporal, CrewAI, AutoGen, OpenHands and a new dashboard platform remain out of the critical path unless a documented failure shows the current chain cannot meet a required acceptance test.

| Candidate | Use now? | Bake-off question | Adoption boundary |
|---|---|---|---|
| OpenSSF Scorecard | Yes, intake signal | Does it find actionable repository risks efficiently? | Never a sole security verdict |
| GitHub dependency review / secret scanning | Yes where available | Which baseline risks block takeover? | Findings enter evidence and remediation tasks |
| Trivy/Syft or equivalent | Yes, selected by stack | Can Zeus produce reproducible dependency/SBOM evidence? | No automatic production trust |
| LiteLLM | Conditional | Does it reduce adapter failures/cost without weakening policy? | Adapter layer only |
| Langfuse / OpenTelemetry | Conditional | What missing trace/eval question cannot current receipts answer? | Observability, not system of record |
| OPA | Later if needed | Is SQL policy no longer safely maintainable? | Policy decision only; enforcement stays local |
| LangGraph/Temporal | Not now | Which recovery requirement failed after current-stack repair? | Requires explicit migration case |
| CrewAI/AutoGen/OpenHands | Not now | What unique accepted outcome justifies another agent runtime? | No core authority or duplicate control plane |

## 9. Dashboards and decision information model

### 9.1 One backlog, multiple evidence projections

Portfolio and project dashboards should be read models over the same tasks, requirements, deployments, external actions, costs and receipts. “Backlog” is not a separately typed list that drifts from execution; it is prioritized work with state, owner/capability, dependency, expected outcome and acceptance criteria. “Upcoming” is the feasible sequence after dependencies and capability grants, not merely the next items a model mentions. “Built” requires an artifact; “verified” requires acceptance evidence; “deployed” requires an environment receipt; “sold” requires a reconciled transaction; “delivered” requires entitlement/fulfillment evidence; and “profitable” requires attributable cost and revenue accounting.

The portfolio page should answer five questions without opening a project: what is earning, what is blocked, what is spending, what needs the owner, and what happens next. Each project page then exposes the baseline, current release, customer journey, active experiment, exceptions and evidence timeline. Missing telemetry is visually distinct from healthy zero. Costs show actual/reserved/estimated/unknown and source. The goal tracker counts only verified monthly net profit under the specification’s definition and separately shows the three-consecutive-month run; forecasts remain in a clearly labeled planning panel ([Zeus specification](Zeus_teknisk_specifikation_2026-10-26.docx — ChatGPT-projektet "Projekt Zeus")).

| Information object | Minimum fields | Primary decision supported |
|---|---|---|
| Project stage | Imported, baselined, controlled write, bounded live, scaling, paused | What autonomy is currently justified? |
| Work item | Outcome, priority, dependency, requirement hash, acceptance, status | What should happen next? |
| Release | Commit, environment, CI, review, deploy and rollback receipts | Is the change actually live and safe? |
| Commercial experiment | Hypothesis, audience, offer, cap, baseline, result, stop condition | Continue, change or stop? |
| Finance snapshot | Revenue, VAT/fees, direct and allocated costs, unknowns, reconciliation | Is verified net profit increasing? |
| Owner exception | Decision needed, consequence, options, recommendation, deadline | Where are five weekly hours best used? |
| Decision outcome | Prediction, actual, variance, calibration lesson | Did the board become measurably smarter? |

### 9.2 Board operating cadence

ChatGPT should prepare a short decision queue rather than a long automatic report. High-impact packets receive a separate challenger pass instructed to find disconfirming evidence, sensitivity and a better reversible option. The board can converse with the packet, request a scenario, or reject its premise. Zeus records the board’s advice and the owner’s decision separately, preserving accountability. Routine project actions inside approved policy do not need board attention; changes to portfolio allocation, risk envelope, major spend and irreversible commitments do.

After the decision horizon, Zeus automatically attaches actual results and asks what was wrong: evidence quality, assumption, execution, timing or random variation. This creates a learning dataset for better decision support without allowing the board or coordinator to rewrite policy. The board’s KPI is not number of reports generated. It is decision latency, percentage of material assumptions tested, forecast calibration, avoided loss, owner hours consumed and realized outcome relative to the chosen option.

## 10. Ordered implementation roadmap

![Dependency-ordered Zeus roadmap](GENOMFORANDEPLAN-roadmap.png)

### Stage 0 — establish truth and freeze avoidable change

Produce an atomic snapshot of production schema/migrations, Edge Function versions, worker versions, queues, schedules, provider configuration and external integrations. Map source commit to deployment and identify every unknown. Reconcile the open PR stack before adding features: the specification indicates that #241 is the control-contract base, #242 handles uncertain cost, #244 stacks Kain hardening, #240 adds atomic budget/dispatch behavior, and #243 needs an atomic snapshot RPC. Validate this live, resolve duplicate migration 166 with one dependency order, and either rebase, replace or explicitly retire older tracks such as #175/#180 after review. The precise merge order must follow actual branch content, not the document alone ([Zeus specification](Zeus_teknisk_specifikation_2026-10-26.docx — ChatGPT-projektet "Projekt Zeus")).

Reconcile reserved, actual and unknown costs, including external costs outside the database cap. Publish a basic truthful status projection immediately: deployed revision, worker health, budget states, open blockers and evidence age. Freeze new orchestration frameworks and nonessential provider additions until the vertical slice passes. **Done when:** one operator can identify exactly what is deployed, one migration graph is authoritative, every active PR has a disposition, cost states reconcile or remain explicitly unknown, and current exact-commit baseline tests pass.

### Stage 1 — build the proof harness and verify coordinator access

Create frozen Zeus-specific evaluation suites for the small initial task classes: intent-to-contract, evidence answer, repository localization, one-file/small-patch implementation, failure summary and grounded support response. Include adversarial imported instructions, missing context, schema failures and cost/latency limits. Human-calibrate a sample so acceptance is not merely model agreement. Implement the full-attempt cost ledger and route registry, then repair and verify the OpenAI API path required for ChatGPT coordination. Anthropic, Vertex/Gemini, Mistral and Moonshot routes remain eligible only where their actual adapter, data policy and eval evidence support the task ([Zeus specification](Zeus_teknisk_specifikation_2026-10-26.docx — ChatGPT-projektet "Projekt Zeus")).

Inject interruption, timeout, redelivery, stale lease, budget exhaustion and unknown-cost failures before commercial actions are enabled. Ensure workflow, provider SDK and transport retries have one clear owner and cannot multiply effects. **Done when:** coordinator output conforms to the contract; deterministic controls cannot be bypassed; task-class route scores and accepted-outcome costs are visible; repeated failure tests produce one coherent final receipt; and global/local stop works without model availability.

### Stage 2 — import and quarantine the selected existing project

Select the pilot using business relevance, reversibility, observable customer/delivery outcomes, manageable integration scope and available ownership evidence. Connect read-only credentials and inventory all assets before executing inherited code. Run dependency, secret, license, configuration and workflow scans in quarantine; issue new scoped credentials rather than placing inherited secrets into prompts. Capture reproducible technical and business baselines, including current deployment, known defects, customer flow, support load, direct costs and owner minutes. Mark unknowns explicitly.

Negotiate the takeover charter with the owner and grant only the capabilities needed for the first change. Choose one small, reversible improvement with measurable value—for example, fixing a verified customer-facing defect or removing a manual delivery step—rather than a redesign. **Done when:** the asset graph and baseline are complete enough to explain every critical dependency, rollback is tested, untrusted content is contained, the charter is approved, and no ungranted credential or webhook can cause an external effect.

### Stage 3 — prove one complete recoverable delivery

Run the selected improvement through requirement freeze, model-route selection, isolated implementation, exact-commit CI, independent review, preview deployment, acceptance, production canary and rollback readiness. Verify that a changed requirement invalidates the old acceptance identity and that a restarted worker cannot produce a duplicate deployment or receipt. The builder and reviewer should be from different providers where the verified paths support it. Capture all attempts and costs, not just the successful diff.

Then demonstrate one owner-chat query over the live evidence and one controlled command with an exact preview and authorization receipt. The dashboard should show the work moving through built, verified and deployed without manual status edits. **Done when:** delivery and rollback both pass, interruption/fencing tests pass, independent review is bound to the exact commit, project isolation holds, cost is reconciled, and the owner can reconstruct what happened from evidence rather than chat narration.

### Stage 4 — enable bounded commercial operation

Integrate payment/provider read models first, then sandbox actions, then narrowly scoped live actions. Implement inbound webhook verification/deduplication, outbound idempotency, business-level uniqueness, entitlement delivery and scheduled reconciliation before recognizing revenue or scaling volume. Add support using an approved knowledge base and escalation matrix. Add growth experiments only with approved audience, channel, claims and spend envelopes. Each new external action type graduates separately from draft to sandbox to bounded live.

Record verified net profit using the specification’s definition: revenue minus VAT, fees and attributable costs, with forecasts excluded. Log owner time and customer exceptions alongside technical reliability. **Done when:** normal payment-to-delivery, duplicate event, failed delivery, support escalation, local/global stop and reconciliation tests pass; routine authorized actions execute without per-instance owner approval; policy exceptions always escalate; and the first real commercial outcomes reconcile technically and financially.

### Stage 5 — compound through controlled self-improvement and selective reuse

Use pilot traces to identify the largest measured constraints: repeated task failure, manual review burden, adapter maintenance, weak observability, deployment time or support escalation. Zeus may then propose its own small improvements through the same PR and assurance process. Core/security/policy changes retain explicit gates; low-risk internal improvements may auto-progress only within granted capability. Any learned routing or support memory must pass frozen regression suites and data-policy checks before promotion. Cache successful patterns as versioned knowledge and eval examples rather than allowing silent behavior drift.

Run narrow GitHub component bake-offs only against these measured gaps. **Done when:** at least one self-proposed improvement is accepted with demonstrably better reliability, accepted-outcome cost or owner time; no safety invariant regresses; rollback works; and any adopted external component has a quantified benefit and viable removal path. If self-improvement produces only more changes without better outcomes, keep it disabled.

### Stage 6 — scale the portfolio only after repeatable economics

Add the second project only when the first has repeatable delivery, bounded commercial safety, positive or clearly improving unit economics and manageable owner exceptions. Reuse the platform and playbook, but repeat import quarantine and business baselining for every asset. Expand toward 5–8 projects according to marginal verified contribution and owner-time capacity, not an arbitrary project count. A concentrated portfolio can meet the target; averaging is arithmetic, not a requirement that every project earn the same amount.

The final business gate is at least **75,000 SEK verified net profit per month before tax for three consecutive calendar months with no more than five owner hours per week**, as defined in the specification. **Done when:** reconciled financial receipts establish the three-month run, owner-time records stay within the cap, no project is hiding unknown material costs, stop/rollback/support remain reliable at portfolio load, and the board’s predicted-versus-actual reviews show that expansion decisions are evidence-based rather than extrapolated enthusiasm ([Zeus specification](Zeus_teknisk_specifikation_2026-10-26.docx — ChatGPT-projektet "Projekt Zeus")).

| Stage | Primary output | Blocking evidence gate |
|---|---|---|
| 0. Truth & freeze | Deployed reality map, ordered PR/migration plan, reconciled cost states | Exact current baseline is known |
| 1. Proof harness | Evals, coordinator adapter, route scores, failure injection | Quality/cost/recovery measured |
| 2. Safe takeover | Asset graph, quarantine, baselines, takeover charter | Authorized and reversible control |
| 3. Vertical slice | One accepted improvement, release and rollback | Recoverable independent delivery |
| 4. Bounded operation | Payment/delivery/support/growth loops and live projections | Safe, reconciled external effects |
| 5. Compounding | Controlled self-change and narrow component reuse | Measured improvement without regression |
| 6. Portfolio scale | Repeatable multi-project operation | Three-month profit and owner-time target |

## 11. Acceptance scorecard and operating KPIs

### 11.1 Release and autonomy acceptance

Every release should pass a compact evidence suite rather than accumulate subjective approvals. Normal delivery, PC independence, interruption/fencing, quota failure, unknown charge, project isolation, requirement changes, missing integration, payment/delivery duplicates, local/global stop, dashboard truthfulness and coherent final receipts are already appropriate scenarios in the specification. The imported-project pilot adds inherited-secret isolation, untrusted workflow/content tests, baseline reproduction and rollback of the original system. Broad commercial autonomy adds policy-denial tests for new channels, claims, audiences, spend and contract-like commitments ([Zeus specification](Zeus_teknisk_specifikation_2026-10-26.docx — ChatGPT-projektet "Projekt Zeus")).

A red or missing critical receipt blocks the relevant transition. A model cannot vote around it, and a reviewer cannot convert missing evidence into success. The acceptance system should also test negative efficiency: if independent review or escalation does not improve acceptance enough to cover its cost, change the route. Conversely, a cheap route with frequent severe failures is not efficient even if its average invoice is low. Release frequency is secondary to recoverable accepted outcomes.

| KPI group | Measures | Desired direction |
|---|---|---|
| Delivery | Accepted lead time, restart success, rollback success, stale-write rejection | Faster; recovery toward 100% |
| Quality | First-pass acceptance, severe defect/escape rate, review finding yield | Higher acceptance; fewer escapes |
| Model economics | Full cost per accepted outcome, attempts, review cost, unknown-cost share | Lower total cost and unknowns |
| Autonomy | Auto-completed eligible actions, policy denials, escalations, unsafe-action count | More eligible automation; zero unsafe effects |
| Owner leverage | Owner minutes per outcome and by exception type | Down toward ≤5 hours/week portfolio-wide |
| Commercial | Conversion, delivery success, support resolution, refunds, contribution margin | Improved verified unit economics |
| Financial truth | Reconciled revenue/cost share, recognized net profit, three-month run | Unknowns down; target sustained |
| Board quality | Decision latency, forecast error, assumptions tested, avoided loss | Faster and better calibrated |

### 11.2 Stop conditions and explicit non-goals

Stop new project onboarding if the current deployed state is unknown, critical migrations conflict, global stop fails, project isolation fails, unknown material costs accumulate, payment/delivery reconciliation fails, or owner time rises for two consecutive review periods without a credible remediation. Pause a model route after severe data/policy failure or sustained accepted-outcome underperformance. Pause a commercial experiment at its predefined spend, customer-harm or evidence threshold. A pause preserves evidence and does not require a model to be available.

For the next critical path, explicit non-goals are a universal agent social network, autonomous corporate/legal commitments, unrestricted self-modification, automatic portfolio expansion, another general dashboard, and model routing based solely on public benchmarks or token prices. Zeus should also not “take over” an existing project by rewriting it before preserving a working baseline. These constraints reduce near-term spectacle but directly increase the probability of achieving the actual business target.

## 12. Final recommendation

Proceed with Zeus, but change the unit of progress from **agents and features added** to **verified business loops completed**. Keep ChatGPT as coordinator and board thought partner, keep Supabase as the authority, make Växeln an evidence-driven model market, and treat every model as replaceable labor behind a contract. Let Zeus command projects by allocating task classes and capability grants—not by giving every project a large autonomous team. Build the owner conversation and evidence views on the same control plane so communication increases control rather than bypassing it.

The ordered decision is therefore: **consolidate truth → prove evaluation and recovery → quarantine and baseline the imported project → deliver one reversible improvement → enable reconciled bounded commercial actions → permit measured self-improvement → scale only with verified economics**. This sequence is the shortest credible route because it prevents later stages from inheriting unknown state, duplicate effects and unproven autonomy. Success is not Zeus saying that a project is complete. Success is a coherent chain of receipts showing what changed, who authorized it, what it cost, what the customer received, what profit was verified, and how little owner time was required.

---

*This report is for general strategic and technical planning only. It is not legal, tax, accounting, investment or regulatory advice; commercial policies, customer terms, AI disclosures and financial recognition should be reviewed by qualified professionals for the actual projects and jurisdictions involved.*
