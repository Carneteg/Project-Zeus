-- 129: cachekolumnerna i växelns logg, som de kördes i drift. Filnamnet följer driftens namn repair_vaxel_cache_columns_129, så att driftstatusen (107, zeus_drift_migrationer_saknas) hittar den.
--
-- Den ursprungliga 129 (supabase/migrations/strukna/129_vaxel_cache_tokens.sql) installerades
-- aldrig. Kolumnerna lades i stället till i drift 2026-10-26 som Supabase-migration
-- 20261026051246 / repair_vaxel_cache_columns_129, utan 129:s uppdateringsgrind (146, 163 och 164
-- har ersatt den) och utan vyn zeus_vaxel_cache. Satserna nedan är identiska med den lagrade körtexten (bara driftens kommentarsrad skiljer). Kör inte filen igen: kolumnerna finns.
ALTER TABLE public.zeus_vaxel_log ADD COLUMN cache_las_tokens integer CHECK (cache_las_tokens IS NULL OR cache_las_tokens >= 0);
ALTER TABLE public.zeus_vaxel_log ADD COLUMN cache_skriv_tokens integer CHECK (cache_skriv_tokens IS NULL OR cache_skriv_tokens >= 0);
COMMENT ON COLUMN public.zeus_vaxel_log.cache_las_tokens IS 'Indatatokens som lästes från leverantörens cache (129). Ingår i tokens_in.';
COMMENT ON COLUMN public.zeus_vaxel_log.cache_skriv_tokens IS 'Indatatokens som skrevs till leverantörens cache (129). Ingår i tokens_in.';
NOTIFY pgrst, 'reload schema';
