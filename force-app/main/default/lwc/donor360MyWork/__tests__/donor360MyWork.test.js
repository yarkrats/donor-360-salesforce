import { createElement } from 'lwc';
import Donor360MyWork from 'c/donor360MyWork';
import getMyWork from '@salesforce/apex/Donor360MyWorkController.getMyWork';

jest.mock(
    '@salesforce/apex/Donor360MyWorkController.getMyWork',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

const flush = () => Promise.resolve();
const WORK = {
    firstName: 'Ray',
    cases: [
        { id: '500A', caseNumber: '001', subject: 'Receipt', channel: 'Email', priority: 'High', isClosed: false },
        { id: '500B', caseNumber: '002', subject: 'Update card', channel: 'Phone', priority: 'Low', isClosed: false },
        { id: '500C', caseNumber: '003', subject: 'Chat question', channel: 'Chat', priority: 'Medium', isClosed: true }
    ],
    tasks: [{ id: '00TA', subject: 'Call back', overdue: true, dueDate: '2026-12-01' }]
};

describe('c-donor-360-my-work', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('shows open cases, then completed ones, filtered by channel', async () => {
        const el = createElement('c-donor-360-my-work', { is: Donor360MyWork });
        document.body.appendChild(el);
        getMyWork.emit(WORK);
        await flush();

        expect(el.shadowRoot.querySelectorAll('li.case')).toHaveLength(2);
        const kpis = [...el.shadowRoot.querySelectorAll('.kpi-value')].map((n) => Number(n.textContent));
        expect(kpis).toEqual([2, 1, 0, 1]);

        const phone = [...el.shadowRoot.querySelectorAll('lightning-button')].find((b) => b.dataset.key === 'Phone');
        phone.click();
        await flush();
        expect(el.shadowRoot.querySelectorAll('li.case')).toHaveLength(1);

        const radio = el.shadowRoot.querySelector('lightning-radio-group');
        radio.dispatchEvent(new CustomEvent('change', { detail: { value: 'completed' } }));
        await flush();
        expect(el.shadowRoot.querySelectorAll('li.case')).toHaveLength(0);
        expect(el.shadowRoot.querySelector('.empty')).not.toBeNull();
    });
});
