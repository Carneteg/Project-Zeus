---
name: contract-ui-review
description: Update the Zeus Sites client against current contracts on a review branch, without publishing.
---

Read current SAMARBETE, LESSONS and contracts before editing. Use main as the source of truth and reapply only the PR changes; preserve concurrent provider logic. Copy embedded RPC/view schemas and provider metadata exactly from contracts. A field built in Sites must change only its sites status in installningar.json and the matching checksum in the same commit. Do not invent server contracts or activate providers.

Test actual save/retry paths with synthetic keys, double clicks, logout, ambiguous acknowledgements and workspace allowlists. Keys are sent only to the write RPC and cleared before awaiting it. Key checks contain only metadata IDs. A check failure never repeats a confirmed save. Endpoint settings reject hosts outside the server pattern. Pending migrations keep affected actions disabled.

Run contract, client and both dashboard tests. Push only the authorized PR branch with an expected-head lease. Check all four CI jobs and mergeability on the final commit. Do not merge, deploy, resume synchronization or change budgets during a review-only task. Record the result in SAMARBETE.
