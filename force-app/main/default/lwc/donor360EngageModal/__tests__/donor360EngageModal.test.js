import { createElement } from 'lwc';
import EngageModal from 'c/donor360EngageModal';
import { closeCalls } from 'lightning/modal';
import { getRecord } from 'lightning/uiRecordApi';
import logEngagement from '@salesforce/apex/Donor360MyWorkController.logEngagement';

jest.mock('@salesforce/apex/Donor360MyWorkController.logEngagement', () => ({ default: jest.fn() }), {
    virtual: true
});

const flush = async () => {
    for (let i = 0; i < 6; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};
const field = (value) => ({ value });
const CONTACT = {
    fields: {
        Name: field('Eleanor Whitfield'),
        FirstName: field('Eleanor'),
        Phone: field('(415) 555-0142'),
        MobilePhone: field(null),
        Email: field('ellie@example.org'),
        DoNotCall: field(true),
        HasOptedOutOfEmail: field(false)
    }
};
const ON_CASE = {
    contactId: '003A',
    caseId: '500A',
    caseNumber: '001',
    caseSubject: 'Receipt',
    caseStatus: 'New',
    message: 'Please resend it.',
    statusOptions: [
        { label: 'New', value: 'New' },
        { label: 'Working', value: 'Working' }
    ]
};

async function mount(props) {
    const el = createElement('c-donor360-engage-modal', { is: EngageModal });
    Object.assign(el, props);
    document.body.appendChild(el);
    if (props.contactId) {
        getRecord.emit(CONTACT);
    }
    await flush();
    return el;
}
const $ = (el, selector) => el.shadowRoot.querySelector(selector);

describe('c-donor360-engage-modal', () => {
    beforeEach(() => {
        jest.useFakeTimers();
        logEngagement.mockResolvedValue('00T1');
    });
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
        closeCalls.length = 0;
        jest.useRealTimers();
    });

    it('places a call, times it and logs it with the case status', async () => {
        const el = await mount({ channel: 'Phone', ...ON_CASE });
        expect($(el, '.warning').textContent).toContain('asked not to be called');
        expect($(el, '.save').disabled).toBe(true);

        $(el, '.call').click();
        jest.advanceTimersByTime(1500); // ringing
        jest.advanceTimersByTime(65000);
        await flush();
        expect($(el, '.timer').textContent).toBe('01:05');
        $(el, '.end').click();
        await flush();
        $(el, '.save').click();
        await flush();

        expect(logEngagement).toHaveBeenCalledWith({
            engagement: expect.objectContaining({
                contactId: '003A',
                caseId: '500A',
                channel: 'Phone',
                inbound: false,
                subject: 'Receipt',
                durationSeconds: 65,
                caseStatus: 'Working'
            })
        });
        expect(closeCalls).toEqual([{ contactId: '003A', caseId: '500A', donorName: 'Eleanor Whitfield' }]);
    });

    it('connects an inbound call straight away', async () => {
        const el = await mount({ channel: 'Phone', inbound: true, ...ON_CASE });
        expect($(el, '.end')).not.toBeNull();
        expect($(el, '.warning')).toBeNull();
    });

    it('starts an email reply with the donor name and the original message', async () => {
        const el = await mount({ channel: 'Email', ...ON_CASE });
        expect($(el, 'lightning-input').value).toBe('Re: Receipt');
        expect($(el, 'lightning-textarea').value).toBe('Hi Eleanor,\n\n');
        expect($(el, '.quote').textContent).toBe('Please resend it.');
    });

    it('says why an email cannot be sent', async () => {
        const el = await mount({ channel: 'Email', inbound: true, ...ON_CASE });
        getRecord.emit({ fields: { ...CONTACT.fields, Email: field(null) } });
        await flush();
        expect($(el, '.warning').textContent).toContain('no email address');
        expect($(el, '.save').disabled).toBe(true);
    });

    it('chats back and forth and saves the transcript', async () => {
        const el = await mount({ channel: 'Chat', inbound: true, ...ON_CASE });
        expect($(el, '.save').disabled).toBe(true);
        $(el, '.chip').click();
        await flush();
        expect($(el, '.typing')).not.toBeNull();
        jest.advanceTimersByTime(1400);
        await flush();
        expect(el.shadowRoot.querySelectorAll('.bubble')).toHaveLength(3);

        $(el, '.save').click();
        await flush();
        const { body } = logEngagement.mock.calls[0][0].engagement;
        expect(body.split('\n')).toEqual([
            'Eleanor Whitfield: Please resend it.',
            'Agent: Happy to help! Let me look that up.',
            'Eleanor Whitfield: Thanks for the quick reply!'
        ]);
    });

    it('asks for a donor when there is no case, and stays open when saving fails', async () => {
        const el = await mount({ channel: 'Email' });
        expect($(el, '.save').disabled).toBe(true);
        expect($(el, '.status')).toBeNull();
        $(el, '.donor-picker').dispatchEvent(new CustomEvent('change', { detail: { recordId: '003A' } }));
        await flush();
        getRecord.emit(CONTACT);
        await flush();
        const subject = $(el, 'lightning-input');
        subject.value = 'Hello';
        subject.dispatchEvent(new CustomEvent('change'));
        await flush();

        logEngagement.mockRejectedValue({ body: { message: 'No access' } });
        $(el, '.save').click();
        await flush();
        expect($(el, '.error').textContent).toBe('No access');
        expect(closeCalls).toHaveLength(0);
    });
});
