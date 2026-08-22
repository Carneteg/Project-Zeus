-- Harden the security definer function: pin search_path so it cannot be
-- influenced by the caller's schema resolution.
alter function claim_next_task(uuid) set search_path = public;
