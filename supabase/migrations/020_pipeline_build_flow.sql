-- 020: close the gap between deciding and building.
--
-- "Godkänn BUILD" created a card at stage godkänd and stopped. Nothing was
-- queued; the card's next_action was an instruction to the OWNER to write a
-- build task by hand. That is why an approved find could sit still for days.
--
-- The card now carries its own blueprint and the tasks spawned from it, so
-- the admin can offer exactly two actions in order: write the spec, then —
-- once the spec exists and can be read — build against it.
alter table agent_pipeline add column if not exists blueprint_path text;
alter table agent_pipeline add column if not exists blueprint_task_id uuid;
alter table agent_pipeline add column if not exists build_task_id uuid;

comment on column agent_pipeline.blueprint_path is
  'Repo path the blueprint task was told to write, e.g. docs/blueprints/<slug>.md. Set when the blueprint is queued, so the build button can check whether the blueprint actually exists before offering to build.';
comment on column agent_pipeline.blueprint_task_id is
  'The queued blueprint task, so the card can show its progress.';
comment on column agent_pipeline.build_task_id is
  'The queued build task. Present means building has been authorised for this card.';
