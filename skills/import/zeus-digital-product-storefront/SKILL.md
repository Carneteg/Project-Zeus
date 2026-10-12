---
name: zeus-digital-product-storefront
description: Use when Project Zeus or its Board evaluates, plans or builds a digital-product storefront (guides, kits, templates, prompt packs) as a revenue project.
---

# Zeus — digital product storefront pattern

A low-touch revenue model: a catalog of downloadable products sold one-time, fed by automated content. Use as a template for a Zeus project, within Zeus's existing rules (demand proof before building, approval gates, budget mandate, cheapest effective model per task).

## Catalog architecture (price ladder)

1. **Entry offers (~10 kr / $1):** small, complete, useful packs that solve one narrow problem. Purpose: turn visitors into buyers and test demand cheaply.
2. **Core products (~300–500 kr):** focused kits with real files (guides, templates, working examples).
3. **Themed bundles (~1 000–1 500 kr):** grouped by audience or outcome.
4. **Everything bundle:** priced well under the sum of parts; show the sum as the anchor (truthfully).

## Hard rules (learned from weak examples)

- **Never list a product that does not exist.** Every product page shows its actual file list before it goes live. Empty "premium" listings destroy trust.
- **Counts and claims must match** across pages (number of products, contents).
- **No placeholder text in production.** Run a check for "SLOT", "TODO", "populates in" before publishing.
- **Demand proof first:** launch the entry offer and measure conversions before building the core product.

## Automated content engines (suits Zeus agents)

- **Weekly numbered issue:** best new finds, what is rising, what was removed, one deep dive. Permanent archive.
- **Rising feed:** rank tracked GitHub repos by star growth over the last 7 days via scheduled sync — code first, AI only for the summaries.
- **Public bench/graveyard:** tested queue and dated removals keep the catalog credible.

## Commerce

- One-time payment, downloads the buyer keeps, versioned re-downloads.
- Clear refund term (e.g. 14 days).
- Payment rail and legal entity per Zeus's existing decisions for that project; publishing only through pre-approved channels; spend above the Board's mandate goes to Tobias for approval.

## Board evaluation questions

- Which niche has buyers who already pay for this and where we have an edge?
- What is the cheapest entry offer that proves demand within 2–4 weeks?
- What is the kill criterion (e.g. < N sales after X visitors)?
- What content can be generated and kept current with minimal tokens?
