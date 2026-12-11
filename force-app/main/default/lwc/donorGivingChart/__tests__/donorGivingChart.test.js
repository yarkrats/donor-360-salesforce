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
            byMethod: [{ label: 'Securities', amount: 100000 }]
        });
        await flush();

        const bars = el.shadowRoot.querySelectorAll('rect.bar');
        expect(bars).toHaveLength(3);
        expect(el.shadowRoot.querySelectorAll('rect.bar_peak')).toHaveLength(1);
        const legend = [...el.shadowRoot.querySelectorAll('.legend-value')].map((n) => n.textContent);
        expect(legend).toEqual(['$75K · 75%', '$25K · 25%']);
        expect(el.shadowRoot.querySelectorAll('.methods li')).toHaveLength(1);
    });

    it('shows an empty state for a donor with no gifts', async () => {
        const el = mount();
        getGivingSummary.emit({ giftCount: 0, byYear: [], byProgram: [], byMethod: [] });
        await flush();
        expect(el.shadowRoot.querySelector('.empty')).not.toBeNull();
        expect(el.shadowRoot.querySelector('svg')).toBeNull();
    });
});
