import { createElement } from 'lwc';
import DonorTransactions from 'c/donorTransactions';
import getTransactions from '@salesforce/apex/Donor360TransactionService.getTransactions';

jest.mock(
    '@salesforce/apex/Donor360TransactionService.getTransactions',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

const flush = () => Promise.resolve();

describe('c-donor-transactions', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('lists transactions and filters by status', async () => {
        const el = createElement('c-donor-transactions', { is: DonorTransactions });
        el.recordId = '003000000000001AAA';
        document.body.appendChild(el);
        getTransactions.emit([
            { id: 't1', status: 'Settled', amount: 100, fee: 2.5, net: 97.5, giftId: '006A', giftName: 'Gift A' },
            { id: 't2', status: 'Failed', amount: 50, fee: 0, net: 0, giftId: '006B', giftName: 'Gift B' }
        ]);
        await flush();

        const table = el.shadowRoot.querySelector('lightning-datatable');
        expect(table.data).toHaveLength(2);
        expect(table.data[0].giftUrl).toBe('/lightning/r/Opportunity/006A/view');

        el.shadowRoot
            .querySelector('lightning-combobox')
            .dispatchEvent(new CustomEvent('change', { detail: { value: 'Failed' } }));
        await flush();
        expect(el.shadowRoot.querySelector('lightning-datatable').data).toHaveLength(1);
    });
});
