import { createElement } from 'lwc';
import Donor360Programs from 'c/donor360Programs';
import getProgramSummary from '@salesforce/apex/Donor360PanelsController.getProgramSummary';

jest.mock(
    '@salesforce/apex/Donor360PanelsController.getProgramSummary',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

const flush = () => Promise.resolve();

const SUMMARY = {
    volunteerHours: 96,
    eventsAttended: 23,
    eventsHosted: 4,
    racesRun: 5,
    programs: [
        {
            programId: 'a01A',
            name: 'Clean Water',
            role: 'Lead Funder',
            status: 'Active',
            sinceYear: 2014,
            color: '#0176D3',
            totalGiven: 188000
        },
        {
            programId: 'a01B',
            name: 'Capital Campaign',
            role: 'Pledge',
            status: 'Pledged',
            sinceYear: 2022,
            color: null,
            totalGiven: 94000
        }
    ],
    events: [
        {
            campaignId: '701A',
            name: 'Charity Run',
            programName: 'Disaster Relief',
            eventType: 'Run',
            role: 'Runner',
            eventDate: '2026-04-12',
            amountRaised: 3200
        },
        {
            campaignId: '701B',
            name: 'Spring Gala',
            programName: null,
            eventType: 'Gala',
            role: null,
            eventDate: '2026-05-09',
            amountRaised: 0
        }
    ]
};

describe('c-donor360-programs', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    function mount() {
        const el = createElement('c-donor360-programs', { is: Donor360Programs });
        el.recordId = '003000000000001AAA';
        document.body.appendChild(el);
        return el;
    }

    it('shows the four engagement stats', async () => {
        const el = mount();
        getProgramSummary.emit(SUMMARY);
        await flush();
        const values = [...el.shadowRoot.querySelectorAll('.stat-value')].map((n) => n.textContent);
        expect(values).toEqual(['96', '23', '4', '5']);
    });

    it('sizes program bars relative to the top program', async () => {
        const el = mount();
        getProgramSummary.emit(SUMMARY);
        await flush();
        const bars = el.shadowRoot.querySelectorAll('.prog-bar span');
        expect(bars.length).toBe(2);
        expect(bars[0].getAttribute('style')).toContain('width:100%');
        expect(bars[1].getAttribute('style')).toContain('width:50%');
        expect(el.shadowRoot.querySelectorAll('.prog')[0].textContent).toContain('Lead Funder · since 2014');
    });

    it('lists events with a raised badge only when money was raised', async () => {
        const el = mount();
        getProgramSummary.emit(SUMMARY);
        await flush();
        const rows = el.shadowRoot.querySelectorAll('.event-row');
        expect(rows.length).toBe(2);
        expect(rows[0].textContent).toContain('Raised $3.2K');
        expect(rows[1].textContent).not.toContain('Raised');
    });

    it('shows an empty state when there is nothing to show', async () => {
        const el = mount();
        getProgramSummary.emit({
            volunteerHours: 0,
            eventsAttended: 0,
            eventsHosted: 0,
            racesRun: 0,
            programs: [],
            events: []
        });
        await flush();
        expect(el.shadowRoot.querySelector('.empty')).not.toBeNull();
    });

    it('shows an error', async () => {
        const el = mount();
        getProgramSummary.error({ message: 'Boom' });
        await flush();
        expect(el.shadowRoot.querySelector('[role="alert"]').textContent).toContain('Boom');
    });
});
