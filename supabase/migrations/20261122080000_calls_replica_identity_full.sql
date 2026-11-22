-- ─────────────────────────────────────────────────────────────────────────
-- Make a call end reach the OTHER phone in real time.
--
-- When one party ends a call, updateCallStatus sets calls.status='ended' and
-- the other device's watchActiveCalls stream is supposed to see it and close
-- the call UI. But Realtime respects RLS, and for UPDATE events it evaluates
-- the calls RLS policy (caller_id/receiver_id = auth.uid()) against the row's
-- REPLICA IDENTITY (the old record). `calls` had the default replica identity
-- (primary key `id` only), so caller_id/receiver_id weren't available → the
-- policy couldn't confirm access → the status→ended UPDATE was dropped, and the
-- other phone stayed stuck on "connecting".
--
-- REPLICA IDENTITY FULL ships the whole old row, so RLS evaluates and the end
-- event is delivered. (The cancel-call push is only a best-effort backup.)
-- ─────────────────────────────────────────────────────────────────────────

ALTER TABLE public.calls REPLICA IDENTITY FULL;
