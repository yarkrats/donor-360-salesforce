/**
 * Mock payments feed: turns each won gift into the transaction(s) a payment
 * processor would report, so the Transactions tab looks real before the API exists.
 * Output is deterministic (seeded from the gift Id), so it doesn't change on refresh.
 */
public with sharing class Donor360MockTransactionSource implements Donor360TransactionSource {
    public List<Donor360TransactionService.PaymentTransaction> fetch(Id contactId, Integer maxRows) {
        List<Donor360TransactionService.PaymentTransaction> rows = new List<Donor360TransactionService.PaymentTransaction>();
        for (Opportunity o : [
            SELECT Id, Name, Amount, CloseDate, Payment_Method__c, Gift_Type__c
            FROM Opportunity
            WHERE Primary_Contact__c = :contactId AND IsWon = TRUE AND Amount != NULL
            WITH USER_MODE
            ORDER BY CloseDate DESC
            LIMIT :maxRows
        ]) {
            Integer seed = Math.abs(String.valueOf(o.Id).hashCode());
            String method = o.Payment_Method__c == null ? 'Credit Card' : o.Payment_Method__c;
            Datetime at = Datetime.newInstance(
                o.CloseDate,
                Time.newInstance(8 + Math.mod(seed, 10), Math.mod(seed, 60), 0, 0)
            );

            // A recurring card or bank charge sometimes fails once and succeeds on retry.
            if (o.Gift_Type__c == 'Recurring' && Math.mod(seed, 9) == 0) {
                Donor360TransactionService.PaymentTransaction failed = build(o, seed + 1, method, at.addDays(-1));
                failed.status = 'Failed';
                failed.fee = 0;
                failed.net = 0;
                failed.note = method == 'Credit Card' ? 'Card declined: insufficient funds' : 'ACH return R01';
                rows.add(failed);
            }

            Donor360TransactionService.PaymentTransaction charge = build(o, seed, method, at);
            Boolean recent = o.CloseDate > Date.today().addDays(-3);
            charge.status = recent && method != 'Credit Card' ? 'Pending' : 'Settled';
            rows.add(charge);

            // An occasional one-time gift was refunded (duplicate gift).
            if (o.Gift_Type__c == 'One-time' && Math.mod(seed, 4) == 0) {
                Donor360TransactionService.PaymentTransaction refund = build(o, seed + 2, method, at.addDays(3));
                refund.type = 'Refund';
                refund.status = 'Refunded';
                refund.amount = -o.Amount;
                refund.fee = 0;
                refund.net = -o.Amount;
                refund.note = 'Duplicate gift refunded at donor request';
                rows.add(refund);
            }
        }
        return rows;
    }

    private static Donor360TransactionService.PaymentTransaction build(
        Opportunity o,
        Integer seed,
        String method,
        Datetime at
    ) {
        Donor360TransactionService.PaymentTransaction t = new Donor360TransactionService.PaymentTransaction();
        t.id = 'txn_' + String.valueOf(seed).leftPad(10, '0');
        t.processedAt = at;
        t.type = 'Charge';
        t.amount = o.Amount;
        t.method = method;
        t.giftId = o.Id;
        t.giftName = o.Name;
        String last4 = String.valueOf(1000 + Math.mod(seed, 9000));
        switch on method {
            when 'Credit Card' {
                t.processor = 'Card processor';
                t.instrument = (Math.mod(seed, 2) == 0 ? 'Visa' : 'Amex') + ' •••• ' + last4;
                t.fee = (o.Amount * 0.022 + 0.30).setScale(2);
            }
            when 'Bank (ACH)' {
                t.processor = 'ACH network';
                t.instrument = 'Checking •••• ' + last4;
                t.fee = Math.min(5, (o.Amount * 0.008).setScale(2));
            }
            when 'Securities' {
                t.processor = 'Brokerage transfer';
                t.instrument = 'DTC account •••• ' + last4;
                t.fee = 0;
            }
            when 'DAF Grant' {
                t.processor = 'DAF grant';
                t.instrument = 'Grant #' + last4;
                t.fee = 0;
            }
            when 'IRA (QCD)' {
                t.processor = 'IRA custodian';
                t.instrument = 'Check #' + last4;
                t.fee = 0;
            }
            when else {
                t.processor = 'Lockbox';
                t.instrument = method == 'In-Kind' ? 'Appraised value' : 'Check #' + last4;
                t.fee = 0;
            }
        }
        t.net = t.amount - t.fee;
        t.reference = 'RCPT-' + o.CloseDate.year() + '-' + String.valueOf(Math.mod(seed, 100000)).leftPad(5, '0');
        return t;
    }
}
