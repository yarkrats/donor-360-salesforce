import { createElement } from 'lwc';
import Donor360Cases from 'c/donor360Cases';
import { getRelatedListRecords } from 'lightning/uiRelatedListApi';
import { getNavigateCalledWith } from 'lightning/navigation';

const flush = () => Promise.resolve();

function rec(id, f) {
    const fields = {};
    Object.entries(f).forEach(([k, v]) => {
        fields[k] = { value: v, displayValue: null };
    });
    fields.Owner = { value: { fields: { Name: { value: f.ownerName } } } };
    return { id, fields };
}

const DATA = {
    records: [
        rec('500A', {
            CaseNumber: '00231',
            Subject: 'Confirm securities transfer',
            Description: 'Awaiting brokerage settlement.',
            Origin: 'Phone',
            Priority: 'High',
            Status: 'In Progress',
            IsClosed: false,
            CreatedDate: '2026-03-19T10:00:00.000Z',
            ClosedDate: null,
            ownerName: 'Dana Tran'
        }),
        rec('500B', {
            CaseNumber: '00214',
            Subject: 'Update bank account',
            Description: null,
            Origin: 'Chat',
            Priority: 'Medium',
            Status: 'Closed',
            IsClosed: true,
            CreatedDate: '2026-02-11T10:00:00.000Z',
            ClosedDate: '2026-02-11T12:00:00.000Z',
            ownerName: 'Jon Lee'
        })
    ]
};

describe('c-donor360-cases', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    function mount() {
        const el = createElement('c-donor360-cases', { is: Donor360Cases });
        el.recordId = '003000000000001AAA';
        document.body.appendChild(el);
        return el;
    }

    it('lists every case with its inline summary, owner and counts', async () => {
        const el = mount();
        getRelatedListRecords.emit(DATA);
        await flush();

        const rows = el.shadowRoot.querySelectorAll('tr.case-row');
        expect(rows.length).toBe(2);
        expect(rows[0].textContent).toContain('#00231');
        expect(rows[0].textContent).toContain('Awaiting brokerage settlement.');
        expect(rows[0].textContent).toContain('Dana Tran');
        expect(el.shadowRoot.querySelector('.summary').textContent).toContain('2 cases · 1 open');
    });

    it('filters to open cases only', async () => {
        const el = mount();
        getRelatedListRecords.emit(DATA);
        await flush();

        el.shadowRoot
            .querySelector('lightning-combobox')
            .dispatchEvent(new CustomEvent('change', { detail: { value: 'open' } }));
        await flush();

        const rows = el.shadowRoot.querySelectorAll('tr.case-row');
        expect(rows.length).toBe(1);
        expect(rows[0].textContent).toContain('00231');
    });

    it('opens the standard New Case page prefilled with the contact', async () => {
        const el = mount();
        getRelatedListRecords.emit(DATA);
        await flush();

        el.shadowRoot.querySelector('lightning-button').click();
        const { pageReference } = getNavigateCalledWith();
        expect(pageReference.attributes).toEqual({ objectApiName: 'Case', actionName: 'new' });
        expect(pageReference.state.defaultFieldValues).toBe('ContactId=003000000000001AAA');
    });

    it('shows an empty state and errors', async () => {
        const el = mount();
        getRelatedListRecords.emit({ records: [] });
        await flush();
        expect(el.shadowRoot.querySelector('.empty')).not.toBeNull();

        getRelatedListRecords.error({ message: 'No access' });
        await flush();
        expect(el.shadowRoot.querySelector('[role="alert"]')).not.toBeNull();
    });
});
