-- Replace the driver contract template with a full HotBite Driver Partner
-- Agreement. Placeholders ({{driver_name}} etc.) are substituted per driver at
-- render time. This is a platform agreement, NOT legal advice — have a Jamaican
-- employment lawyer review the contractor-classification and liability clauses
-- before onboarding.

UPDATE public.app_config
SET value = $$HOTBITE DELIVERY PARTNER AGREEMENT

This Agreement is made between {{company}} ("HotBite", "the Company") and {{driver_name}} ("the Driver", "you").

Registered details on file:
   • Vehicle type: {{vehicle_type}}
   • Plate number: {{plate_number}}
   • Driver's licence: {{license_number}}

1. INTRODUCTION & DEFINITIONS
"Platform" means the HotBite mobile application and supporting systems. "Order" means a food, grocery or other delivery job assigned to you through the Platform. "Partner Establishment" means a restaurant, supermarket or other vendor. "Customer" means the person receiving an Order.

2. DRIVER REGISTRATION & VERIFICATION
You confirm that the details above are accurate and that your driver's licence, vehicle registration and any required insurance are valid and current. You must keep these documents up to date and provide proof on request. HotBite may suspend your account if any document expires.

3. STATUS
You provide delivery services as an independent contractor and are not an employee of HotBite. You are free to accept or decline Orders and to choose when you work, subject to this Agreement. You are responsible for your own taxes, fuel, maintenance and equipment. (This classification is subject to Jamaican law and may be reviewed.)

4. DELIVERY RESPONSIBILITIES
Order collection — you will:
   • Travel to the assigned Partner Establishment.
   • Identify yourself as a HotBite delivery partner.
   • Confirm the correct order number.
   • Check that the package is properly sealed.
   • Report any missing items or incorrect orders through the app.
   • Confirm collection in the app.
During delivery — you will:
   • Follow the assigned delivery instructions.
   • Handle food and groceries carefully and keep them at a safe temperature.
   • Keep customer information confidential.
   • Avoid unnecessary delays.
   • Never open or tamper with customer packages.
   • Keep the Order status updated in the app.
Order completion — you will:
   • Deliver to the correct Customer.
   • Confirm delivery using the approved in-app process.
   • Obtain a PIN, photograph or other proof of delivery where required.
   • Report any failed delivery immediately.

5. ORDER ACCEPTANCE, ASSIGNMENT & CANCELLATION
HotBite automatically assigns the closest available rider or driver. You may decline an Order before accepting it. Once accepted, an Order should only be cancelled for good reason (for example the Partner Establishment is closed, the Customer cannot be contacted, the delivery address is wrong, or your vehicle breaks down). You will not be penalised simply because a Partner Establishment has not prepared an Order on time. Where a return of goods is required and approved by HotBite, you may be compensated for the approved return.

6. DELIVERY FEES, TIPS & PAYMENT
   • You earn a payment for each completed Order, made up of a base amount plus distance-based pay, with time and waiting pay where applicable.
   • Customers may add a tip, which is passed to you in full.
   • A platform service fee or deduction may apply and, where it does, it is shown in your earnings breakdown.
   • Every completed Order shows a clear breakdown in your driver app (base, distance, time, waiting, boost/surge and tip).
   • HotBite pays out your earnings on the Company's current payout schedule.
   • Payment disputes should be raised through the app and will be investigated by HotBite in good faith.

7. CASH HANDLING & RECONCILIATION
Where cash Orders are permitted, cash you collect from Customers belongs to HotBite and/or the Partner Establishment. Where you pay a Partner Establishment on the Company's behalf from a cash float, you must reconcile all such amounts honestly and promptly as required by the Platform. Misuse of customer cash or float is a serious breach.

8. FOOD & GROCERY HANDLING STANDARDS
You will transport Orders in a clean, suitable manner, keep hot and cold items appropriately separated, and take reasonable care to deliver goods undamaged and uncontaminated.

9. CUSTOMER PRIVACY & DATA PROTECTION
Customer names, phone numbers, addresses and order details are confidential. You may use them only to complete the Order and must never share, store, publish or re-use them. Contact details provided through the Platform must not be saved after delivery.

10. DRIVER CONDUCT & CUSTOMER PROTECTION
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
   10. Fraudulent delivery confirmations.

11. DRIVER SAFETY, VEHICLE & INSURANCE
You must keep your vehicle roadworthy, obey all road-traffic laws, and maintain suitable insurance for delivery use. You must report any accident, injury, loss or damage to HotBite promptly. Responsibility for accidents, damage to goods, damage to a Customer's property, injury, or third-party claims will be allocated fairly according to the circumstances, the applicable insurance and Jamaican law.

12. APP USAGE & TECHNOLOGY
   • Your HotBite account is personal to you; you must not share login credentials.
   • Keep your password secure and your login details confidential.
   • You must allow GPS and location access while on duty so Orders can be assigned and tracked.
   • Orders are assigned automatically based on location and availability; keep Order statuses updated.
   • You agree to receive and respond to ratings and customer feedback.
   • You must not manipulate GPS or location data, falsify Order status, or otherwise misuse the Platform.
   • Report technical problems through the app. HotBite may temporarily suspend app access for investigation or maintenance.

13. CUSTOMER COMPLAINTS & DISPUTE RESOLUTION
Customer complaints and delivery disputes will be reviewed by HotBite. You agree to cooperate with reasonable investigations and to provide proof of delivery where requested.

14. SUSPENSION, DEACTIVATION & TERMINATION
HotBite may suspend or terminate your account where there is a legitimate reason, including: theft or fraud (immediate suspension pending investigation); expired licence or insurance (suspended until renewed); customer harassment; repeated fraudulent deliveries; poor delivery performance (warning and review); account sharing; or serious criminal conduct affecting safety (immediate protective action). Except where immediate protective action is necessary, you will be given a chance to respond to allegations and to appeal a decision. Either party may end this engagement at any time, and outstanding balances will be settled on termination.

15. CONFIDENTIALITY & INTELLECTUAL PROPERTY
The Platform, its software, branding and content are the property of HotBite. You may use them only to provide delivery services and must keep confidential any non-public information you learn through the Platform.

16. LIABILITY, INDEMNITY & INSURANCE CLAIMS
Liability for loss, damage or injury will be determined fairly, taking into account fault, the applicable insurance and Jamaican law. You will cooperate with any insurance claim.

17. CHANGES TO PLATFORM POLICIES
HotBite may update rates, policies and these terms from time to time. Material changes will be communicated through the app, and your continued use of the Platform confirms your acceptance.

18. GOVERNING LAW & DISPUTE RESOLUTION
This Agreement is governed by the laws of Jamaica, and any dispute will be dealt with under Jamaican law.

19. DRIVER ACCEPTANCE & SIGNATURE
By signing below, you confirm that you have read, understood and agree to this Agreement.

Signed on {{date}}.$$,
    description = 'HotBite Driver Partner Agreement; {{placeholders}} filled with each driver''s details at render time. Platform agreement, not legal advice.',
    updated_at = now()
WHERE key = 'driver_contract_template';

NOTIFY pgrst, 'reload schema';
