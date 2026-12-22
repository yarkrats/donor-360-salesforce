import { createElement } from 'lwc';
import DonorTimeline from 'c/donorTimeline';
import getTimeline from '@salesforce/apex/Donor360Controller.getTimeline';

jest.mock(
    '@salesforce/apex/Donor360Controller.getTimeline',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

const flush = () => Promise.resolve();
const ITEMS = [
    {
        recordId: '00T000000000002',
        kind: 'call',
        title: 'Follow-up call',
        body: '',
        who: 'Dana',
        occurredAt: '2026-12-20T18:00:00.000Z',
        upcoming: true
    },
    {
        recordId: '00T000000000001',
        kind: 'call',
        title: 'Stewardship call',
        body: 'Thanked her',
        who: 'Dana',
        occurredAt: '2026-12-05T18:00:00.000Z',
        upcoming: false
    },
    {
        recordId: '500000000000001',
        kind: 'case',
        title: 'Case 00231',
        body: 'Working',
        who: 'Jon',
        occurredAt: '2026-12-01T18:00:00.000Z',
        upcoming: false
    },
    {
        recordId: '006000000000001',
        kind: 'gift',
        title: 'Major Gift',
        body: 'Securities',
        who: null,
        occurredAt: '2026-11-01T18:00:00.000Z',
        upcoming: false
    }
];

describe('c-donor-timeline', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    function mount() {
        const el = createElement('c-donor-timeline', { is: DonorTimeline });
        el.recordId = '003000000000001AAA';
        document.body.appendChild(el);
        return el;
    }

    it('renders every touchpoint with an upcoming marker', async () => {
        const el = mount();
        getTimeline.emit(ITEMS);
        await flush();
        expect(el.shadowRoot.querySelectorAll('li.entry')).toHaveLength(4);
        expect(el.shadowRoot.querySelectorAll('.upcoming')).toHaveLength(1);
        const icons = [...el.shadowRoot.querySelectorAll('lightning-icon')].map((i) => i.iconName);
        expect(icons).toEqual(['standard:log_a_call', 'standard:log_a_call', 'standard:case', 'standard:opportunity']);
    });

    it('filters by channel', async () => {
        const el = mount();
        getTimeline.emit(ITEMS);
        await flush();

        const buttons = [...el.shadowRoot.querySelectorAll('lightning-button')];
        expect(buttons.map((b) => b.label)).toEqual(['All (4)', 'Calls (2)', 'Cases (1)', 'Gifts (1)']);

        buttons.find((b) => b.dataset.key === 'case').click();
        await flush();
        const entries = el.shadowRoot.querySelectorAll('li.entry');
        expect(entries).toHaveLength(1);
        expect(entries[0].querySelector('.title').textContent).toBe('Case 00231');
    });

    it('marks external interactions and gives each type its icon', async () => {
        const external = (id, interactionType) => ({
            recordId: id,
            kind: 'interaction',
            title: `${interactionType} title`,
            body: '',
            who: 'Marketing Platform',
            occurredAt: '2026-12-10T18:00:00.000Z',
            upcoming: false,
            isExternal: true,
            interactionType,
            channel: 'Email Outbound'
        });
        const el = mount();
        getTimeline.emit([
            ...ITEMS,
            external('a01000000000001', 'Appeal'),
            external('a01000000000002', 'Document'),
            external('a01000000000003', 'Interaction')
        ]);
        await flush();

        expect(el.shadowRoot.querySelectorAll('.external')).toHaveLength(3);
        const entries = [...el.shadowRoot.querySelectorAll('.entry_external')];
        expect(entries.map((e) => e.querySelector('lightning-icon').iconName)).toEqual([
            'standard:announcement',
            'standard:document',
            'standard:messaging_conversation'
        ]);
        expect(entries[0].querySelector('.meta').textContent).toBe(
            'Dec 10, 2026 · Appeal · Email Outbound · Marketing Platform'
        );

        const filter = [...el.shadowRoot.querySelectorAll('lightning-button')].find((b) => b.label === 'External (3)');
        filter.click();
        await flush();
        expect(el.shadowRoot.querySelectorAll('li.entry')).toHaveLength(3);
    });

    it('passes the App Builder settings to Apex', async () => {
        const el = createElement('c-donor-timeline', { is: DonorTimeline });
        el.recordId = '003000000000001AAA';
        el.hideRecurringGifts = true;
        el.maxItems = 25;
        document.body.appendChild(el);
        await flush();
        expect(getTimeline.getLastConfig()).toEqual(
            expect.objectContaining({ maxItems: 25, includeRecurringGifts: false })
        );
    });
});
