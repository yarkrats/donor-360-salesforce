import { createElement } from 'lwc';
import Donor360Softphone from 'c/donor360Softphone';
import { formatDuration } from 'c/donor360Utils';
import getCallQueue from '@salesforce/apex/Donor360PanelsController.getCallQueue';
import { createRecord, notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { getNavigateCalledWith } from 'lightning/navigation';
import { EnclosingUtilityId, updateUtility } from 'lightning/platformUtilityBarApi';

jest.mock(
    '@salesforce/apex/Donor360PanelsController.getCallQueue',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

jest.mock(
    'lightning/uiRecordApi',
    () => ({
        createRecord: jest.fn(() => Promise.resolve({ id: '00T000000000001AAA' })),
        notifyRecordUpdateAvailable: jest.fn(() => Promise.resolve())
    }),
    { virtual: true }
);

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

const QUEUE = [
    {
        contactId: '003A',
        name: 'Eleanor Whitfield',
        phone: '(415) 555-0142',
        reason: 'Confirm stock gift',
        channel: 'call'
    },
    { contactId: '003B', name: 'Marcus Reyes', phone: '(415) 555-0777', reason: 'General inquiry', channel: 'chat' }
];

describe('c-donor360-softphone', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
        jest.useRealTimers();
    });

    async function mount() {
        const el = createElement('c-donor360-softphone', { is: Donor360Softphone });
        document.body.appendChild(el);
        getCallQueue.emit(QUEUE);
        EnclosingUtilityId.emit('utility-1');
        await flush();
        return el;
    }

    const button = (el, label) =>
        [...el.shadowRoot.querySelectorAll('lightning-button')].find((b) => b.label === label);

    it('formats durations as mm:ss', () => {
        expect(formatDuration(0)).toBe('00:00');
        expect(formatDuration(75)).toBe('01:15');
        expect(formatDuration(-3)).toBe('00:00');
    });

    it('shows the queue while idle', async () => {
        const el = await mount();
        expect(el.shadowRoot.querySelectorAll('.queue-row').length).toBe(2);
        expect(el.shadowRoot.textContent).toContain('Inbound queue 2');
    });

    it('rings, answers with a screen pop, times the call and logs a call Task', async () => {
        const el = await mount();

        button(el, 'Simulate incoming call').click();
        await flush();
        expect(el.shadowRoot.querySelector('.incoming').textContent).toContain('Eleanor Whitfield');
        expect(updateUtility).toHaveBeenLastCalledWith(
            'utility-1',
            expect.objectContaining({ highlighted: true, iconVariant: 'warning' })
        );

        jest.useFakeTimers();
        button(el, 'Answer').click();
        expect(getNavigateCalledWith().pageReference.attributes.recordId).toBe('003A');

        jest.advanceTimersByTime(65000);
        jest.useRealTimers();
        await flush();
        expect(el.shadowRoot.querySelector('.timer').textContent).toBe('01:05');
        expect(updateUtility).toHaveBeenLastCalledWith(
            'utility-1',
            expect.objectContaining({ label: 'On call 01:05' })
        );

        const notes = el.shadowRoot.querySelector('lightning-textarea');
        notes.value = 'Confirmed the gift posted.';
        notes.dispatchEvent(new CustomEvent('change'));

        button(el, 'End call').click();
        await flush();
        expect(el.shadowRoot.querySelector('.wrapup').textContent).toContain('01:05');

        button(el, 'Save Activity').click();
        await flush();

        expect(createRecord).toHaveBeenCalledWith({
            apiName: 'Task',
            fields: expect.objectContaining({
                WhoId: '003A',
                Subject: 'Call: Confirm stock gift',
                Description: 'Confirmed the gift posted.',
                TaskSubtype: 'Call',
                CallType: 'Inbound',
                CallDurationInSeconds: 65,
                Status: 'Completed'
            })
        });
        expect(notifyRecordUpdateAvailable).toHaveBeenCalledWith([{ recordId: '003A' }]);
        expect(el.shadowRoot.querySelector('.queue')).not.toBeNull();
        expect(updateUtility).toHaveBeenLastCalledWith(
            'utility-1',
            expect.objectContaining({ label: 'Phone', highlighted: false })
        );
    });

    it('accepts a caller straight from the queue', async () => {
        const el = await mount();
        el.shadowRoot.querySelectorAll('.queue-row lightning-button')[1].click();
        await flush();
        expect(getNavigateCalledWith().pageReference.attributes.recordId).toBe('003B');
        expect(el.shadowRoot.querySelector('.timer')).not.toBeNull();
    });

    it('declining returns to idle without logging', async () => {
        const el = await mount();
        button(el, 'Simulate incoming call').click();
        await flush();
        button(el, 'Decline').click();
        await flush();
        expect(el.shadowRoot.querySelector('.incoming')).toBeNull();
        expect(createRecord).not.toHaveBeenCalled();
    });

    it('keeps the wrap-up open and shows a toast when saving fails', async () => {
        createRecord.mockImplementationOnce(() => Promise.reject({ body: { message: 'No access to Task' } }));
        const el = await mount();
        const toast = jest.fn();
        el.addEventListener('lightning__showtoast', toast);

        button(el, 'Simulate incoming call').click();
        await flush();
        button(el, 'Answer').click();
        await flush();
        button(el, 'End call').click();
        await flush();
        button(el, 'Save Activity').click();
        await flush();

        expect(toast).toHaveBeenCalled();
        expect(toast.mock.calls[0][0].detail.variant).toBe('error');
        expect(el.shadowRoot.querySelector('.wrapup')).not.toBeNull();
    });
});
