/**
 * Where payment transactions come from.
 *
 * Today: Donor360MockTransactionSource builds realistic transactions from the
 * gifts in Salesforce. Later: write a class that calls the payments API
 * (Named Credential + HttpRequest), implement this interface, and point
 * Donor360TransactionService.SOURCE_CLASS at it. The component doesn't change.
 */
public interface Donor360TransactionSource {
    List<Donor360TransactionService.PaymentTransaction> fetch(Id contactId, Integer maxRows);
}
