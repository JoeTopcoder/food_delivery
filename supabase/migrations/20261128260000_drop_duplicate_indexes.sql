-- ============================================================================
-- Database linter fix (Supabase advisor 0009_duplicate_index).
-- 16 tables each carry two identical indexes on the same column(s); the
-- duplicate wastes write I/O and storage on every INSERT/UPDATE. Drop one of
-- each pair, keeping the other.
--
-- Verified before writing (pg_get_indexdef + pg_constraint.conindid):
--   * every index dropped here is a plain/standalone index whose definition is
--     byte-identical to the retained partner, and
--   * NONE of them backs a PRIMARY KEY / UNIQUE constraint. In particular for
--     public.loyalty_accounts we drop the plain UNIQUE index
--     idx_loyalty_accounts_user_id and keep the constraint-backed
--     loyalty_accounts_user_id_key, so the uniqueness guarantee is preserved.
--
-- Plain DROP INDEX (not CONCURRENTLY) so it runs inside the migration runner;
-- each takes only a brief lock to unlink an already-redundant index.
-- ============================================================================

DROP INDEX IF EXISTS public.idx_ai_voice_sessions_created;      -- keep idx_ai_voice_sessions_user_id
DROP INDEX IF EXISTS public.idx_chat_messages_order_id;         -- keep chat_messages_order_id_idx
DROP INDEX IF EXISTS public.idx_laundry_bi_booking;             -- keep idx_laundry_booking_items_booking
DROP INDEX IF EXISTS public.idx_laundry_da_booking;             -- keep idx_laundry_driver_assignments_booking
DROP INDEX IF EXISTS public.idx_laundry_da_driver;              -- keep idx_laundry_driver_assignments_driver
DROP INDEX IF EXISTS public.idx_laundry_ps_provider;            -- keep idx_laundry_provider_services_provider
DROP INDEX IF EXISTS public.idx_laundry_sh_booking;             -- keep idx_laundry_status_history_booking
DROP INDEX IF EXISTS public.idx_loyalty_accounts_user_id;       -- keep loyalty_accounts_user_id_key (UNIQUE constraint)
DROP INDEX IF EXISTS public.idx_loyalty_transactions_user_id;   -- keep loyalty_transactions_user_id_idx
DROP INDEX IF EXISTS public.idx_menu_items_restaurant;          -- keep idx_menu_items_restaurant_id
DROP INDEX IF EXISTS public.idx_option_choices_group;           -- keep menu_option_choices_group_id_idx
DROP INDEX IF EXISTS public.idx_option_groups_menu_item;        -- keep menu_option_groups_menu_item_id_idx
DROP INDEX IF EXISTS public.idx_orders_user_history;            -- keep idx_orders_user_created_at
DROP INDEX IF EXISTS public.idx_restaurants_owner;              -- keep idx_restaurants_owner_id
DROP INDEX IF EXISTS public.idx_user_addresses_user_id;         -- keep user_addresses_user_id_idx
DROP INDEX IF EXISTS public.idx_wallet_tx_user_created;         -- keep idx_wallet_transactions_user_created

NOTIFY pgrst, 'reload schema';
