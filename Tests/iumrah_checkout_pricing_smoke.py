#!/usr/bin/env python3
"""Compile the production checkout response and payment rules with Swift Foundation."""
from pathlib import Path
import re
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
models = (root / "Sources/Models/IumrahAccountModels.swift").read_text()
checkout = (root / "Sources/Views/Booking/PilgrimCheckoutView.swift").read_text()
invoice = (root / "Sources/Legal/IumrahInvoiceRenderer.swift").read_text()
assert "fresh.pricing == original.pricing" in checkout
assert "fresh.payment == original.payment" in checkout
assert "pricing.payableUsd" in invoice and "session.booking.totalUsd" not in invoice
source = models[models.index("struct IumrahTravelerForm:"):models.index("struct IumrahSimpleResponse:")]
source += models[models.index("struct IumrahPaymentReview:"):]
wire_key = re.search(r'quotedPricing = ("[^"]+")', source).group(1)
test = r'''
func decode(_ amount: Double? = nil, due: Int? = nil, paid: Int = 0, ok: Bool = true) throws -> IumrahCheckoutResponse {
    var data: [String: Any] = [
        "ok": ok, "iumrahID": "test", "accountActive": true,
        "status": "payment_pending", "travelers": [], "receipts": [], "documents": [],
        "payment": ["visaCardNumber": "", "visaHolder": "", "hasPaymeQR": false,
                    "humoCardNumber": "", "humoHolder": "", "instructions": ""]
    ]
    if let amount {
        data[WIRE_KEY] = ["totalUsd": 1220.75, "totalDiscountUsd": 20.00, "payableUsd": amount]
    }
    if let due {
        data["paymentReview"] = ["dueCents": due, "paidCents": paid, "satisfied": paid >= due]
    }
    return try JSONDecoder().decode(IumrahCheckoutResponse.self, from: JSONSerialization.data(withJSONObject: data))
}
let current = try decode(due: 120075)
let old = try decode(1200.75)
let both = try decode(1200.75, due: 120075)
let changed = try decode(due: 120076)
let conflict = try decode(1200.75, due: 120074)
let partial = try decode(due: 120075, paid: 12025)
precondition(current.pricing?.payableUsd == 1200.75)
precondition(old.pricing == both.pricing && old.pricing?.totalDiscountUsd == 20)
precondition(old.pricing?.payableUsd == 1200.75 && old.pricing?.totalUsd == 1220.75)
precondition(current.pricing != changed.pricing && conflict.pricing == nil)
precondition(partial.paidAmountUsd == 120.25)
let invalid = try [decode(), decode(-1), decode(due: -1), decode(due: 999, ok: false), decode(due: Int.max)]
precondition(invalid.allSatisfy { $0.pricing == nil })
func permits(_ value: IumrahCheckoutResponse) -> Bool {
    IumrahBookingExperiencePolicy.canSubmitReceipt(
        state: IumrahBookingExperiencePolicy.checkoutState(phase: .payment, checkoutStatus: value.status),
        accountMatches: true, hasToken: true, methodAvailable: true,
        hasAuthoritativeAmount: IumrahBookingExperiencePolicy.validMoney(value.pricing?.payableUsd) != nil,
        receiptCount: value.receipts.count, received: (value.paymentReview?.paidCents ?? 0) > 0)
}
precondition(permits(old) && permits(current) && permits(both))
precondition(!permits(conflict) && !permits(partial) && invalid.allSatisfy { !permits($0) })
print("PASS: checkout price compatibility, cent accuracy, amount conflicts and receipt gates")
'''.replace("WIRE_KEY", wire_key)
with tempfile.TemporaryDirectory() as folder:
    path = Path(folder) / "main.swift"
    path.write_text("import Foundation\n" + source + "\n" + test)
    executable = Path(folder) / "checkout"
    subprocess.run(["swiftc", str(path), str(root / "Sources/Core/IumrahJourneyState.swift"),
                    str(root / "Sources/Core/IumrahBookingExperiencePolicy.swift"), "-o", str(executable)], check=True)
    subprocess.run([str(executable)], check=True)
