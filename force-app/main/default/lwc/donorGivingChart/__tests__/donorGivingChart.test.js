import { createElement } from 'lwc';
import DonorGivingChart from 'c/donorGivingChart';
import getGivingSummary from '@salesforce/apex/Donor360Controller.getGivingSummary';

jest.mock(
    '@salesforce/apex/Donor360Controller.getGivingSummary',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

const flush = () => Promise.resolve();

describe('c-donor-giving-chart', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    function mount() {
        const el = createElement('c-donor-giving-chart', { is: DonorGivingChart });
        el.recordId = '003000000000001AAA';
        document.body.appendChild(el);
        return el;
    }

    it('draws one bar per year and highlights the peak', async () => {
        const el = mount();
        getGivingSummary.emit({
            giftCount: 3,
            byYear: [
                { label: '2024', amount: 1000 },
                { label: '2025', amount: 124000 },
                { label: '2026', amount: 0 }
            ],
            byProgram: [
                { label: 'Clean Water', amount: 75000, color: '#0176D3' },
                { label: 'Unrestricted', amount: 25000, color: null }
            ],
            byMethod: [{ label: 'Securities', amount: 100000 }],
            byYearDetail: [
                {
                    label: '2024',
                    byProgram: [{ label: 'Unrestricted', amount: 1000, color: null }],
                    byMethod: [{ label: 'Card', amount: 1000 }]
                },
                {
                    label: '2025',
                    byProgram: [{ label: 'Clean Water', amount: 75000, color: '#0176D3' }],
                    byMethod: [{ label: 'Securities', amount: 100000 }]
                },
                { label: '2026', byProgram: [], byMethod: [] }
            ]
        });
        await flush();

        const columns = el.shadowRoot.querySelectorAll('button.column');
        expect(columns).toHaveLength(3);
        expect(el.shadowRoot.querySelectorAll('.bar_peak')).toHaveLength(1);
        const legend = [...el.shadowRoot.querySelectorAll('.legend-value')].map((n) => n.textContent);
        expect(legend).toEqual(['$75K · 75%', '$25K · 25%']);
        expect(el.shadowRoot.querySelectorAll('.methods li')).toHaveLength(1);

        // Clicking a bar narrows "where it goes" and "how they give" to that year.
        columns[0].click();
        await flush();
        const focused = [...el.shadowRoot.querySelectorAll('.legend-label')].map((n) => n.textContent);
        expect(focused).toEqual(['Unrestricted']);
        expect(el.shadowRoot.querySelector('.method-label').textContent).toBe('Card');
        expect(el.shadowRoot.querySelectorAll('.column_selected')).toHaveLength(1);

        // Clicking it again goes back to all time.
        el.shadowRoot.querySelector('button.column').click();
        await flush();
        expect(el.shadowRoot.querySelectorAll('.legend-label')).toHaveLength(2);
    });

    it('shows an empty state for a donor with no gifts', async () => {
        const el = mount();
        getGivingSummary.emit({ giftCount: 0, byYear: [], byProgram: [], byMethod: [] });
        await flush();
        expect(el.shadowRoot.querySelector('.empty')).not.toBeNull();
        expect(el.shadowRoot.querySelector('.chart')).toBeNull();
    });
});
