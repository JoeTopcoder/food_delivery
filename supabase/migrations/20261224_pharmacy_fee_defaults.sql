-- Pharmacy delivery/service fee defaults were 0, so every prescription delivery
-- was free and the driver (paid driver_payout_bps of the delivery fee) earned
-- nothing. Set the intended Jamaica values: delivery J$500, service fee J$250
-- (stored as cents = hundredths, matching the customer UI which divides by 100).
UPDATE public.pharmacy_settings
   SET default_delivery_cents = 50000,   -- J$500.00
       service_fee_cents      = 25000    -- J$250.00
 WHERE id = 1;

NOTIFY pgrst, 'reload schema';
