-- Update the driver contract to reflect HotBite's actual operations: Stripe
-- Connect payouts + KYC, driver ledger (earnings / paid-out / cash float),
-- cash float paid at establishment COST price, driver priority score gating,
-- heartbeat-based online status, and multi-vertical scope (food + grocery;
-- hazardous goods separate). Verified against live schema (drivers.cash_float,
-- total_earnings, total_paid_out, driver_score, acceptance_rate, on_time_rate,
-- priority_standing, last_seen, stripe_account_*; order_items.cost_price).
-- Platform agreement, NOT legal advice.

UPDATE public.app_config
SET value = $$HOTBITE DELIVERY PARTNER AGREEMENT

This Agreement is made between {{company}} ("HotBite", "the Company") and {{driver_name}} ("the Driver", "you").

Registered details on file:
   • Vehicle type: {{vehicle_type}}
   • Plate number: {{plate_number}}
   • Driver's licence: {{license_number}}

1. INTRODUCTION & DEFINITIONS
"Platform" means the HotBite mobile application and supporting systems. "Order" means a delivery job assigned to you through the Platform. "Partner Establishment" means a restaurant, supermarket or other vendor on the Platform. "Non-Partner Establishment" means a vendor HotBite has not onboarded for direct billing. "Customer" means the person receiving an Order.

2. DRIVER REGISTRATION & VERIFICATION
You confirm the details above are accurate and that your driver's licence, vehicle registration and any required insurance are valid and current. You must keep these up to date and provide proof on request. To receive payouts you must complete identity verification (KYC) through our payments provider (Stripe Connect). HotBite may suspend your account if any document or verification lapses.

3. STATUS
You provide delivery services as an independent contractor and are not an employee of HotBite. You may accept or decline Orders and choose when you work, subject to this Agreement and to the priority rules in clause 5. You are responsible for your own taxes, fuel, maintenance and equipment. (This classification is subject to Jamaican law and may be reviewed.)

4. SCOPE OF DELIVERIES
You may be assigned food and grocery Orders. Certain goods — for example cooking gas / LPG and other hazardous items — are handled under separate safety rules and dispatch and are not part of ordinary food delivery. You must only carry Orders the Platform assigns to you.

5. ORDER ACCEPTANCE, ASSIGNMENT & DRIVER PRIORITY
HotBite automatically assigns Orders to the closest available, eligible driver. Your access to Orders is affected by a driver priority score and standing, which is based on factors such as your acceptance rate, on-time rate, ratings and cancellations. Maintaining good performance improves your standing and order access. You may decline an Order before accepting it. Once accepted, an Order should only be cancelled for good reason (Partner Establishment closed, Customer unreachable, wrong address, vehicle breakdown). Improper or excessive cancellations may carry a penalty. You will not be penalised simply because a Partner Establishment has not prepared an Order on time. Where an approved return of goods is required, you may be compensated.

6. DELIVERY RESPONSIBILITIES
Order collection — you will: travel to the assigned establishment; identify yourself as a HotBite delivery partner; confirm the correct order number; check the package is properly sealed; report missing or incorrect items in the app; and confirm collection in the app when the Order is Ready.
During delivery — you will: follow the delivery instructions; handle food and groceries carefully and at a safe temperature; keep Customer information confidential; avoid unnecessary delays; never open or tamper with packages; and keep the Order status updated (e.g. out for delivery).
Order completion — you will: deliver to the correct Customer; confirm delivery using the approved in-app process; obtain a PIN, photograph or other proof of delivery where required; and report any failed delivery immediately.

7. EARNINGS & PAYOUTS
   • You earn a payment for each completed Order, made up of a base amount plus distance-based pay, with time and waiting pay where applicable.
   • Customers may add a tip, which is passed to you in full.
   • A platform service fee or deduction may apply and, where it does, it is shown in your earnings breakdown.
   • Every completed Order shows a clear breakdown in your driver app (base, distance, time, waiting, boost/surge and tip).
   • Your earnings accrue to your driver account. Your payable balance is your total earnings, less amounts already paid out, less any outstanding cash float you hold (see clause 8).
   • Payouts are made to your verified Stripe Connect account on the Company's current payout schedule. HotBite cannot pay you until your verification is complete.
   • Payment disputes should be raised in the app and will be investigated in good faith.

8. CASH HANDLING & FLOAT RECONCILIATION
Where cash Orders are permitted, cash you collect from Customers belongs to HotBite and/or the establishment.
For Orders at a Non-Partner Establishment, you may be required to pay the establishment in cash from a cash float. You pay the establishment's COST price for the goods (not the price the Customer pays); the difference is accounted for in your driver account. Your cash float is tracked and reconciled on the Platform:
   • A positive float you are holding as HotBite's cash must be settled as required.
   • A negative float means HotBite owes you, and is settled through your payouts.
You must reconcile all float and cash honestly and promptly. Misuse of customer cash or float is a serious breach.

9. FOOD & GROCERY HANDLING STANDARDS
You will transport Orders cleanly and suitably, keep hot and cold items appropriately separated, and take reasonable care to deliver goods undamaged and uncontaminated.

10. CUSTOMER PRIVACY & DATA PROTECTION
Customer names, phone numbers, addresses and order details are confidential. Use them only to complete the Order; never share, store, publish or re-use them, and do not retain contact details after delivery.

11. DRIVER CONDUCT & CUSTOMER PROTECTION
The following are strictly prohibited and may lead to immediate suspension or termination:
   1. Theft of customer orders.
   2. Misuse of customer cash or float.
   3. Harassment or inappropriate behaviour.
   4. Sharing customer phone numbers or addresses.
   5. Asking customers for additional unauthorised payments.
   6. Using another person's HotBite driver account.
   7. Delivering while under the influence of alcohol or drugs.
   8. Abusive behaviour towards restaurant or store staff.
   9. Discrimination against customers.
   10. Fraudulent delivery confirmations (including falsifying proof of delivery or location).

12. DRIVER SAFETY, VEHICLE & INSURANCE
You must keep your vehicle roadworthy, obey all road-traffic laws, and maintain suitable insurance for delivery use. Report any accident, injury, loss or damage to HotBite promptly. Responsibility for accidents, damage to goods or a Customer's property, injury, or third-party claims is allocated fairly according to the circumstances, the applicable insurance and Jamaican law.

13. APP USAGE & TECHNOLOGY
   • Your HotBite account is personal to you; never share login credentials.
   • Keep your password secure and login details confidential.
   • You must allow GPS and location access while on duty. Your online/available status is maintained by regular location and activity signals ("heartbeat"); if your app stops reporting, you are automatically marked offline. HotBite may adjust availability for operational reasons.
   • Orders are assigned automatically based on location, eligibility and priority; keep Order statuses updated.
   • You agree to receive customer ratings and feedback, which affect your standing.
   • You must not manipulate GPS or location data, falsify Order status or proof of delivery, or otherwise misuse the Platform.
   • Report technical problems in the app. HotBite may temporarily suspend app access for investigation or maintenance.

14. CUSTOMER COMPLAINTS & DISPUTE RESOLUTION
Customer complaints and delivery disputes will be reviewed by HotBite. You agree to cooperate with reasonable investigations and to provide proof of delivery where requested.

15. SUSPENSION, DEACTIVATION & TERMINATION
HotBite may suspend or terminate your account for a legitimate reason, including: theft or fraud (immediate suspension pending investigation); expired licence or insurance (suspended until renewed); customer harassment; repeated fraudulent deliveries; poor delivery performance (warning and review); account sharing; or serious criminal conduct affecting safety (immediate protective action). Except where immediate protective action is necessary, you will have a chance to respond to allegations and to appeal. Either party may end this engagement at any time; outstanding balances and float will be settled on termination.

16. CONFIDENTIALITY & INTELLECTUAL PROPERTY
The Platform, its software, branding and content are HotBite's property. Use them only to provide delivery services and keep confidential any non-public information you learn through the Platform.

17. LIABILITY, INDEMNITY & INSURANCE CLAIMS
Liability for loss, damage or injury is determined fairly, taking into account fault, the applicable insurance and Jamaican law. You will cooperate with any insurance claim.

18. CHANGES TO PLATFORM POLICIES
HotBite may update rates, priority rules, policies and these terms from time to time. Material changes will be communicated through the app, and your continued use of the Platform confirms your acceptance.

19. GOVERNING LAW & DRIVER ACCEPTANCE
This Agreement is governed by the laws of Jamaica, and any dispute will be dealt with under Jamaican law. By signing below, you confirm you have read, understood and agree to this Agreement.

Signed on {{date}}.$$,
    description = 'HotBite Driver Partner Agreement reflecting live operations (Stripe payouts/KYC, driver ledger + cash float at cost, priority gating, heartbeat status, food+grocery scope). {{placeholders}} filled per driver. Platform agreement, not legal advice.',
    updated_at = now()
WHERE key = 'driver_contract_template';

NOTIFY pgrst, 'reload schema';
