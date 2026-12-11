import { createElement } from 'lwc';
import Donor360Header from 'c/donor360Header';
import { getRecord } from 'lightning/uiRecordApi';
import getGivingSummary from '@salesforce/apex/Donor360Controller.getGivingSummary';

const field = (value) => ({ value, displayValue: null });
const CONTACT = {
    apiName: 'Contact',
    id: '003000000000001AAA',
    fields: {
        Name: field('Eleanor Whitfield'),
        Title: field('Professor Emerita'),
        Account: { value: { fields: { Name: field('Whitfield Household') } }, displayValue: null },
        Preferred_Name__c: field('Ellie'),
        Pronouns__c: field('she/her'),
        Donor_Status__c: field('Active Donor'),
        Donor_Segment__c: field('Major Gift'),
        Preferred_Channel__c: field('Phone'),
        NPS_Score__c: field(9),
        NPS_Category__c: field('Promoter'),
        Sentiment_Score__c: field(86),
        Recurring_Amount__c: field(500),
        Recurring_Cadence__c: field('Monthly'),
        Age__c: field(64)
    }
};
const SUMMARY = {
    lifetime: 342500,
    ytd: 27500,
    giftCount: 160,
    averageGift: 2140,
    consecutiveYears: 12,
    donorSinceYear: 2014,
    lastGift: { amount: 25000, giftDate: '2026-03-18' },
    largestGift: { amount: 100000, giftDate: '2022-12-12' },
    byYear: [],
    byMethod: [],
    byProgram: []
};

jest.mock(
    '@salesforce/apex/Donor360Controller.getGivingSummary',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

const flush = () => Promise.resolve();

describe('c-donor360-header', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    function mount() {
        const el = createElement('c-donor360-header', { is: Donor360Header });
        el.recordId = CONTACT.id;
        el.showKpis = true;
        document.body.appendChild(el);
        return el;
    }

    it('shows a spinner until data arrives', () => {
        const el = mount();
        expect(el.shadowRoot.querySelector('lightning-spinner')).not.toBeNull();
    });

    it('renders identity, badges, sentiment and KPIs', async () => {
        const el = mount();
        getRecord.emit(CONTACT);
        getGivingSummary.emit(SUMMARY);
        await flush();

        const root = el.shadowRoot;
        expect(root.querySelector('.name').textContent).toBe('Eleanor Whitfield');
        expect(root.querySelector('.avatar').textContent).toBe('EW');
        expect(root.querySelector('.subtitle').textContent).toBe('Professor Emerita · Whitfield Household');
        expect(root.querySelector('.preferred').textContent).toContain('Goes by "Ellie"');

        const badges = [...root.querySelectorAll('.badge')].map((b) => b.textContent);
        expect(badges).toEqual(['Active Donor', 'Major Gift', 'Promoter · NPS 9', '$500 Monthly sustainer']);
        expect(root.querySelector('.badge_promoter')).not.toBeNull();

        expect(root.querySelector('.ring-score').textContent).toBe('86');
        expect(root.querySelector('.sentiment-label').textContent).toBe('Thriving');

        const kpis = [...root.querySelectorAll('.kpi-value')].map((k) => k.textContent);
        expect(kpis).toEqual(['$342.5K', '$27.5K', '$25K', '$100K', '12 yrs']);
    });

    it('hides KPIs when turned off in App Builder', async () => {
        const el = mount();
        el.showKpis = false;
        getRecord.emit(CONTACT);
        getGivingSummary.emit(SUMMARY);
        await flush();
        expect(el.shadowRoot.querySelector('.kpis')).toBeNull();
    });

    it('shows an error message', async () => {
        const el = mount();
        getRecord.error({ message: 'No access' });
        await flush();
        expect(el.shadowRoot.querySelector('.slds-text-color_error')).not.toBeNull();
    });
});
