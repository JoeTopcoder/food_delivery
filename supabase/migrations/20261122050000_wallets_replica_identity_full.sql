-- ─────────────────────────────────────────────────────────────────────────
-- Make customer wallet balance/debt changes update the app in REAL TIME.
--
-- The customer's wallet stream is filtered on user_id:
--   supabase.from('wallets').stream(primaryKey:['id']).eq('user_id', uid)
-- but `wallets` had the default replica identity (primary key `id` only). For
-- UPDATE events, Realtime evaluates the row filter against the OLD row's replica
-- identity — which did NOT contain user_id — so every balance/debt UPDATE was
-- silently dropped and the customer only saw changes after a manual refresh or
-- relaunch (e.g. an admin wallet charge / its reversal never appeared live).
--
-- REPLICA IDENTITY FULL puts the whole old row in the WAL so the user_id filter
-- matches on UPDATEs → the app's wallet card + outstanding banner update live.
-- ─────────────────────────────────────────────────────────────────────────

ALTER TABLE public.wallets REPLICA IDENTITY FULL;
