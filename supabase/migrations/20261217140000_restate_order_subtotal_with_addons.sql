-- Data correction: some orders stored orders.subtotal as the BASE item total,
-- excluding paid add-ons (option choices like Fish/Soda), even though the
-- customer's total_amount already included them. Because the admin UI derives
-- the service fee as (total - subtotal - delivery - tax), the add-on money was
-- mis-displayed inside the service fee and made the driver margin look negative.
--
-- Fix: restate orders.subtotal to the sum of the line subtotals (which include
-- add-ons). total_amount is NOT touched — the customer already paid it; this
-- only reclassifies the add-on money from "service fee" back into "subtotal".

UPDATE orders o
SET subtotal = sub.addon_sub
FROM (
  SELECT order_id, SUM(subtotal) AS addon_sub
  FROM order_items
  GROUP BY order_id
) sub
WHERE o.id = sub.order_id
  AND sub.addon_sub IS DISTINCT FROM o.subtotal
  AND sub.addon_sub > o.subtotal;   -- only raise to include add-ons, never lower

NOTIFY pgrst, 'reload schema';
