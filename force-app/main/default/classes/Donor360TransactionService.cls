/**
 * Serves payment transactions to the Transactions tab.
 * Picks the source by class name so swapping the mock for the real API is one line.
 */
public with sharing class Donor360TransactionService {
    /** Change to the API-backed class when it exists. */
    @TestVisible
    private static String SOURCE_CLASS = 'Donor360MockTransactionSource';

    public class PaymentTransaction {
        @AuraEnabled
        public String id;
        @AuraEnabled
        public Datetime processedAt;
        @AuraEnabled
        public String type; // Charge | Refund
        @AuraEnabled
        public String status; // Settled | Pending | Failed | Refunded
        @AuraEnabled
        public Decimal amount;
        @AuraEnabled
        public Decimal fee;
        @AuraEnabled
        public Decimal net;
        @AuraEnabled
        public String method;
        @AuraEnabled
        public String instrument; // e.g. "Visa •••• 4242"
        @AuraEnabled
        public String processor;
        @AuraEnabled
        public String reference;
        @AuraEnabled
        public Id giftId;
        @AuraEnabled
        public String giftName;
        @AuraEnabled
        public String note;
    }

    @AuraEnabled(cacheable=true)
    public static List<PaymentTransaction> getTransactions(Id contactId, Integer maxRows) {
        Integer lim = (maxRows == null || maxRows <= 0) ? 100 : Math.min(maxRows, 500);
        Donor360TransactionSource source = (Donor360TransactionSource) Type.forName(SOURCE_CLASS).newInstance();
        return source.fetch(contactId, lim);
    }
}
