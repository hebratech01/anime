# Prepaid subscription billing

My plan offers one PHP 200.00 purchase for 720 hours when the configured PayMongo checkout bridge reports ready. The current and estimated upcoming dates are visible before the customer proceeds to hosted checkout. Each purchase has a stable reference. Customer navigation back to My plan reads the recorded purchase status and receipt.

## Source handoffs

All listed public RPCs require the server service role. Resolve subscriber identity from the signed-in session. Finance and provider operations must have independently verified source authority before calling.

| Operation | Handoff |
| --- | --- |
| Start or recover checkout | Call anime_begin_plan_purchase(actor, request_key). It returns purchase_id, amount_centavos, currency, offer_id, expected_start, expected_end and state. Concurrent pending requests for one subscriber reuse their purchase. Each retry key stays bound to its original purchase. Pass the returned purchase to startPayMongoCheckout. |
| Accept payment | The signed PayMongo callback first checks the original provider checkout mapping. Call anime_confirm_plan_charge(purchase, provider, charge, amount, currency, confirmed_at, verification_ref). Only the first matching PHP 20000-centavo charge can open an access period. The initial period starts on verified confirmation. An early renewal starts at the active period end. The same provider charge must have identical purchase, amount, currency and confirmation time on retry. |
| Unresolved checkout | Retain a pending purchase while the external state is unknown. Once the original provider session is independently reconciled as closed, call anime_close_plan_purchase(purchase, resolution_ref). A later settled charge against the closed purchase enters refund review. |
| Request an unused renewal refund | My plan calls anime_request_unused_refund(actor, purchase). This records the customer's request while the period is still in the future. Duplicate, unfulfillable and mismatched charges create refund requests from their actual verified charge records. |
| Approve a refund | Verify the independent finance review and actual delegated approval, including prior remedies and external disputes. Call anime_approve_plan_refund(charge, reason, effective_at, decision_ref, finance_ref). Approval removes unused scheduled access. For service_ended, refundable centavos are the original applied amount multiplied by remaining seconds over 2592000 seconds, rounded to the nearest centavo. The service returns the refund UUID. |
| Confirm returned cash | After independently confirming actual provider settlement, call anime_confirm_plan_refund(refund, provider, charge, provider_refund, amount, currency, confirmed_at, verification_ref). A confirmed refund matches the original provider and charge, approved amount, and currency. Repeated matching evidence creates one effect. The provider payout instruction and any dispute handling are separate finance operations. |
| Read receipts | anime_plan_receipts(actor, page) returns the subscriber's scheduled renewal, purchases, confirmed service dates and separately labeled refund states. It omits provider secrets and restricted finance references. |

Cash evidence lives in anime_billing.charges and anime_billing.refunds. The period attached to anime_billing.purchases records its original confirmed dates. Only the eligible interval in customer_catalog.paid_periods grants access. A queued period cancelled before service has a zero-length interval and never counts as a started subscription. Use actual provided service evidence and approved finance classifications when calculating earned revenue.
