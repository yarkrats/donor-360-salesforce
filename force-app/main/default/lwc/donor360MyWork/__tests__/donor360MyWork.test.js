import { createElement } from 'lwc';
import Donor360MyWork from 'c/donor360MyWork';
import EngageModal from 'c/donor360EngageModal';
import LightningConfirm from 'lightning/confirm';
import { updateRecord } from 'lightning/uiRecordApi';
import { refreshApex } from '@salesforce/apex';
import getMyWork from '@salesforce/apex/Donor360MyWorkController.getMyWork';
import simulateInbound from '@salesforce/apex/Donor360InboundSimulator.simulateInbound';
import clearSimulated from '@salesforce/apex/Donor360InboundSimulator.clearSimulated';

jest.mock(
    '@salesforce/apex/Donor360MyWorkController.getMyWork',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/Donor360InboundSimulator.simulateInbound', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/Donor360InboundSimulator.clearSimulated', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex', () => ({ refreshApex: jest.fn(() => Promise.resolve()) }), { virtual: true });
jest.mock('c/donor360EngageModal', () => ({ __esModule: true, default: { open: jest.fn() } }));
jest.mock('lightning/uiRecordApi', () => ({
    updateRecord: jest.fn(() => Promise.resolve()),
    notifyRecordUpdateAvailable: jest.fn(() => Promise.resolve())
}));

const flush = async () => {
    for (let i = 0; i < 12; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};
const WORK = {
    firstName: 'Ray',
    cases: [
        {
            id: '500A',
            caseNumber: '001',
            subject: 'Receipt',
            description: 'Please resend it.',
            channel: 'Email',
            priority: 'High',
            status: 'New',
            isClosed: false,
            contactId: '003A',
            contactName: 'Eleanor Whitfield',
            openedAt: '2026-12-02T10:00:00.000Z'
        },
        {
            id: '500B',
            caseNumber: '002',
            subject: 'Update card',
            channel: 'Phone',
            priority: 'Low',
            status: 'Working',
            isClosed: false,
            openedAt: '2026-12-01T10:00:00.000Z'
        },
        {
            id: '500C',
            caseNumber: '003',
            subject: 'Chat question',
            channel: 'Chat',
            priority: 'Medium',
            status: 'Closed',
            isClosed: true
        }
    ],
    tasks: [{ id: '00TA', subject: 'Call back', overdue: true, dueDate: '2026-12-01' }],
    statuses: [
        { label: 'New', value: 'New', isClosed: false },
        { label: 'Working', value: 'Working', isClosed: false },
        { label: 'Closed', value: 'Closed', isClosed: true }
    ]
};
const ARRIVAL = {
    id: '500D',
    caseNumber: '004',
    subject: 'Gala tickets',
    channel: 'Phone',
    priority: 'Low',
    status: 'New',
    isClosed: false,
    contactId: '003B',
    contactName: 'Marcus Reyes',
    simulated: true
};

async function mount() {
    const el = createElement('c-donor-360-my-work', { is: Donor360MyWork });
    document.body.appendChild(el);
    getMyWork.emit(WORK);
    await flush();
    return el;
}
const $ = (el, selector) => el.shadowRoot.querySelector(selector);
const $$ = (el, selector) => [...el.shadowRoot.querySelectorAll(selector)];

/** Makes simulated cases arrive, as refreshing the wire would. */
function arriveOnRefresh() {
    const arrived = [];
    simulateInbound.mockImplementation(() => {
        const id = arrived.length ? `${ARRIVAL.id}${arrived.length}` : ARRIVAL.id;
        arrived.unshift({ ...ARRIVAL, id });
        return Promise.resolve(id);
    });
    refreshApex.mockImplementation(() => {
        getMyWork.emit({ ...WORK, cases: [...arrived, ...WORK.cases] });
        return Promise.resolve();
    });
}

describe('c-donor-360-my-work', () => {
    beforeEach(() => {
        EngageModal.open.mockResolvedValue(undefined);
        refreshApex.mockImplementation(() => Promise.resolve());
    });
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
        jest.useRealTimers();
    });

    it('shows open cases, then completed ones, filtered by channel', async () => {
        const el = await mount();
        expect($$(el, 'li.case')).toHaveLength(2);
        expect($$(el, '.kpi-value').map((n) => Number(n.textContent))).toEqual([2, 1, 0, 1]);

        $(el, '.channels lightning-button[data-key="Phone"]').click();
        await flush();
        expect($$(el, 'li.case')).toHaveLength(1);

        $(el, 'lightning-radio-group').dispatchEvent(new CustomEvent('change', { detail: { value: 'completed' } }));
        await flush();
        expect($$(el, 'li.case')).toHaveLength(0);
        expect($(el, '.empty')).not.toBeNull();
    });

    it('opens the modal for a case and refreshes once it is saved', async () => {
        const el = await mount();
        EngageModal.open.mockResolvedValue({ contactId: '003A', caseId: '500A', donorName: 'Eleanor Whitfield' });
        const toast = jest.fn();
        el.addEventListener('lightning__showtoast', toast);

        $(el, '.case-actions [data-id="500A"][data-channel="Email"]').click();
        await flush();
        expect(EngageModal.open).toHaveBeenCalledWith(
            expect.objectContaining({
                channel: 'Email',
                inbound: false,
                caseId: '500A',
                contactId: '003A',
                message: 'Please resend it.'
            })
        );
        expect(refreshApex).toHaveBeenCalledTimes(1);
        expect(toast).toHaveBeenCalledTimes(1);
    });

    it('starts a new chat without a case, and does nothing when cancelled', async () => {
        const el = await mount();
        $(el, '.new-engagement[data-channel="Chat"]').click();
        await flush();
        expect(EngageModal.open.mock.calls[0][0].caseId).toBeUndefined();
        expect(refreshApex).not.toHaveBeenCalled();
    });

    it('sorts the list view and runs row actions', async () => {
        const el = await mount();
        $(el, '.layout[data-key="list"]').click();
        await flush();
        const table = $(el, 'lightning-datatable');
        expect(table.data.map((r) => r.id)).toEqual(['500A', '500B']);

        table.dispatchEvent(new CustomEvent('sort', { detail: { fieldName: 'priority', sortDirection: 'asc' } }));
        await flush();
        expect(table.data.map((r) => r.priority)).toEqual(['Low', 'High']);

        table.dispatchEvent(
            new CustomEvent('rowaction', { detail: { action: { name: 'Phone' }, row: table.data[0] } })
        );
        expect(EngageModal.open).toHaveBeenCalledWith(expect.objectContaining({ channel: 'Phone', caseId: '500B' }));
    });

    const lane = (el, status) => $(el, `.lane[data-status="${status}"]`);
    const cardIds = (el, status) => [...lane(el, status).querySelectorAll('.card')].map((c) => c.dataset.id);
    async function dragTo(el, id, status) {
        const start = new CustomEvent('dragstart');
        start.dataTransfer = {};
        $(el, `.card[data-id="${id}"]`).dispatchEvent(start);
        lane(el, status).dispatchEvent(new CustomEvent('drop'));
        await Promise.resolve();
    }

    it('moves a case by dragging it to another kanban lane', async () => {
        const el = await mount();
        $(el, '.layout[data-key="kanban"]').click();
        await flush();
        expect(cardIds(el, 'Closed')).toEqual(['500C']);

        let saved;
        updateRecord.mockReturnValueOnce(new Promise((resolve) => (saved = resolve)));
        await dragTo(el, '500A', 'Working');
        expect(updateRecord).toHaveBeenCalledWith({ fields: { Id: '500A', Status: 'Working' } });
        expect(cardIds(el, 'Working')).toEqual(['500A', '500B']); // before the save returns
        saved();
        await flush();
        expect(refreshApex).toHaveBeenCalled();
    });

    it('puts the card back when the move fails', async () => {
        const el = await mount();
        $(el, '.layout[data-key="kanban"]').click();
        await flush();
        updateRecord.mockRejectedValueOnce({ body: { message: 'Locked' } });
        const toast = jest.fn();
        el.addEventListener('lightning__showtoast', toast);
        await dragTo(el, '500A', 'Closed');
        await flush();
        expect(cardIds(el, 'New')).toEqual(['500A']);
        expect(toast.mock.calls[0][0].detail.variant).toBe('error');
    });

    it('rings when a simulated call arrives, and answering opens the modal', async () => {
        const el = await mount();
        arriveOnRefresh();
        $(el, '.simulate[data-channel="Phone"]').click();
        await flush();
        expect(simulateInbound).toHaveBeenCalledWith({ channel: 'Phone' });
        expect($(el, '.inbound').textContent).toContain('Marcus Reyes');
        expect($$(el, 'li.case')).toHaveLength(3);

        $(el, '.accept').click();
        await flush();
        expect(EngageModal.open).toHaveBeenCalledWith(expect.objectContaining({ inbound: true, caseId: '500D' }));
        expect($(el, '.inbound')).toBeNull();
        expect($$(el, 'li.case')).toHaveLength(3); // still in the list
    });

    it('live traffic keeps cases coming and stops by itself', async () => {
        const el = await mount();
        arriveOnRefresh();
        jest.useFakeTimers();
        $(el, '.live').click();
        await flush();
        expect(simulateInbound).toHaveBeenCalledTimes(1);
        for (let i = 0; i < 12; i++) {
            jest.advanceTimersByTime(6000);
            // eslint-disable-next-line no-await-in-loop
            await flush();
        }
        expect(simulateInbound).toHaveBeenCalledTimes(8);
        expect($(el, '.live').label).toBe('Start live traffic');
    });

    it('stops live traffic and says why when the org refuses', async () => {
        const el = await mount();
        simulateInbound.mockRejectedValue({ body: { message: 'No donors' } });
        const toast = jest.fn();
        el.addEventListener('lightning__showtoast', toast);
        $(el, '.live').click();
        await flush();
        expect($(el, '.live').label).toBe('Start live traffic');
        expect(toast.mock.calls[0][0].detail.message).toBe('No donors');
    });

    it('clears simulated work only after a confirmation', async () => {
        const el = await mount();
        arriveOnRefresh();
        $(el, '.simulate[data-channel="Phone"]').click();
        await flush();

        LightningConfirm.open = jest.fn().mockResolvedValueOnce(false).mockResolvedValueOnce(true);
        clearSimulated.mockResolvedValue(1);
        $(el, '.clear').click();
        await flush();
        expect(clearSimulated).not.toHaveBeenCalled();
        $(el, '.clear').click();
        await flush();
        expect(clearSimulated).toHaveBeenCalledTimes(1);
        expect($(el, '.inbound')).toBeNull();
    });
});
