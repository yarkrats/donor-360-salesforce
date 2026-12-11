import { LightningElement, api, wire } from 'lwc';
import getTransactions from '@salesforce/apex/Donor360TransactionService.getTransactions';
import { formatCompactCurrency, reduceErrors } from 'c/donor360Utils';

const STATUS_CLASS = {
    Settled: 'slds-text-color_success',
    Pending: 'slds-text-color_weak',
    Failed: 'slds-text-color_error',
    Refunded: 'slds-text-color_error'
};

const COLUMNS = [
    {
        label: 'Date',
        fieldName: 'processedAt',
        type: 'date',
        typeAttributes: { year: 'numeric', month: 'short', day: '2-digit' },
        initialWidth: 120
    },
    {
        label: 'Status',
        fieldName: 'status',
        cellAttributes: { class: { fieldName: 'statusClass' } },
        initialWidth: 100
    },
    { label: 'Type', fieldName: 'type', initialWidth: 90 },
    { label: 'Amount', fieldName: 'amount', type: 'currency', initialWidth: 120 },
    { label: 'Fee', fieldName: 'fee', type: 'currency', initialWidth: 90 },
    { label: 'Net', fieldName: 'net', type: 'currency', initialWidth: 120 },
    { label: 'Method', fieldName: 'method' },
    { label: 'Instrument', fieldName: 'instrument' },
    { label: 'Processor', fieldName: 'processor' },
    { label: 'Receipt', fieldName: 'reference', initialWidth: 140 },
    {
        label: 'Gift',
        fieldName: 'giftUrl',
        type: 'url',
        typeAttributes: { label: { fieldName: 'giftName' }, target: '_self' }
    },
    { label: 'Note', fieldName: 'note' }
];

/**
 * Payment transactions for a donor. Today the data is mocked from the donor's gifts
 * (Donor360MockTransactionSource); the payments API will replace it without changes here.
 */
export default class DonorTransactions extends LightningElement {
    @api recordId;
    @api maxRows = 100;

    columns = COLUMNS;
    rows = [];
    error;
    loaded = false;
    statusFilter = 'All';

    @wire(getTransactions, { contactId: '$recordId', maxRows: '$maxRows' })
    wired({ data, error }) {
        if (data) {
            this.rows = data.map((t) => ({
                ...t,
                statusClass: STATUS_CLASS[t.status] || '',
                giftUrl: t.giftId ? `/lightning/r/Opportunity/${t.giftId}/view` : null
            }));
            this.error = undefined;
            this.loaded = true;
        } else if (error) {
            this.error = reduceErrors(error);
            this.loaded = true;
        }
    }

    get isLoading() {
        return !this.loaded;
    }

    get statusOptions() {
        return ['All', 'Settled', 'Pending', 'Failed', 'Refunded'].map((s) => ({ label: s, value: s }));
    }

    get visibleRows() {
        return this.statusFilter === 'All' ? this.rows : this.rows.filter((r) => r.status === this.statusFilter);
    }

    get tiles() {
        const settled = this.rows.filter((r) => r.status === 'Settled' || r.status === 'Refunded');
        const sum = (list, f) => list.reduce((a, r) => a + (r[f] || 0), 0);
        const failed = this.rows.filter((r) => r.status === 'Failed').length;
        return [
            { key: 'gross', label: 'Processed', value: formatCompactCurrency(sum(settled, 'amount')) },
            { key: 'fees', label: 'Fees', value: formatCompactCurrency(sum(settled, 'fee')) },
            { key: 'net', label: 'Net to mission', value: formatCompactCurrency(sum(settled, 'net')) },
            { key: 'failed', label: 'Failed attempts', value: String(failed) }
        ];
    }

    handleStatus(event) {
        this.statusFilter = event.detail.value;
    }
}
