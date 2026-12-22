import { createElement } from 'lwc';
import DonorPreferences from 'c/donorPreferences';
import { getPicklistValues } from 'lightning/uiObjectInfoApi';
import { updateRecord } from 'lightning/uiRecordApi';
import { refreshApex } from '@salesforce/apex';
import LightningConfirm from 'lightning/confirm';
import getPreferences from '@salesforce/apex/Donor360PreferencesController.getPreferences';
import savePoint from '@salesforce/apex/Donor360PreferencesController.savePoint';
import deletePoint from '@salesforce/apex/Donor360PreferencesController.deletePoint';

jest.mock(
    '@salesforce/apex/Donor360PreferencesController.getPreferences',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/Donor360PreferencesController.savePoint', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/Donor360PreferencesController.deletePoint', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex', () => ({ refreshApex: jest.fn(() => Promise.resolve()) }), { virtual: true });

const ELLIE = '003000000000001AAA';
const HOUSEHOLD = '001000000000001AAA';
const point = (over) => ({
    key: 'k1',
    type: 'Phone',
    value: '(415) 555-0142',
    label: 'Mobile',
    status: 'Active',
    isPrimary: true,
    okFor: ['Calls'],
    ...over
});
const person = (over) => ({
    id: ELLIE,
    name: 'Eleanor Whitfield',
    isHousehold: false,
    preferredChannel: 'Phone',
    doNotCall: false,
    emailOptOut: false,
    doNotMail: false,
    points: [
        point(),
        point({ key: 'k2', value: '(415) 555-0310', label: 'Work', status: 'Opted Out', isPrimary: false }),
        point({ key: 'k3', type: 'Email', value: 'ellie@example.org', okFor: ['Receipts'] })
    ],
    ...over
});
const STATUSES = ['Active', 'Unverified', 'Opted Out', 'Invalid'];

const flush = async () => {
    for (let i = 0; i < 10; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};

describe('c-donor-preferences', () => {
    let toasts;

    beforeEach(() => {
        savePoint.mockResolvedValue(undefined);
        deletePoint.mockResolvedValue(undefined);
        updateRecord.mockResolvedValue({});
        toasts = [];
    });
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    async function mount(owners = [person()], recordId = ELLIE) {
        const el = createElement('c-donor-preferences', { is: DonorPreferences });
        el.recordId = recordId;
        el.addEventListener('lightning__showtoast', (e) => toasts.push(e.detail));
        document.body.appendChild(el);
        getPicklistValues.emit({ values: STATUSES.map((v) => ({ label: v, value: v })) });
        getPreferences.emit(owners);
        await flush();
        return el.shadowRoot;
    }
    const fire = (node, name, detail) => node.dispatchEvent(new CustomEvent(name, { detail }));

    it('lists every phone and email with its own status', async () => {
        const root = await mount();
        const rows = [...root.querySelectorAll('li')];
        expect(rows).toHaveLength(3);
        expect(rows[0].textContent).toContain('Primary');
        expect(rows[0].textContent).toContain('Active');
        expect(rows[1].textContent).toContain('Opted Out');
        expect(rows[1].className).toContain('point_unusable');
        expect(root.querySelector('a.name')).toBeNull();
    });

    it('shows that Do Not Call overrides every phone', async () => {
        const root = await mount([person({ doNotCall: true })]);
        expect(root.querySelector('.blocked').textContent).toContain('Do Not Call');
        expect(root.querySelectorAll('.point_unusable')).toHaveLength(2);
    });

    it('shows the household first, then its members', async () => {
        const household = { id: HOUSEHOLD, name: 'Whitfield Household', isHousehold: true, points: [point()] };
        const root = await mount([household, person()], HOUSEHOLD);
        expect([...root.querySelectorAll('.name')].map((n) => n.textContent)).toEqual([
            'Whitfield Household',
            'Eleanor Whitfield'
        ]);
        fire(root.querySelector('[data-stored="mailStatusValue"]'), 'change', { value: 'Paused' });
        await flush();
        expect(updateRecord).toHaveBeenCalledWith({ fields: { Id: HOUSEHOLD, Direct_Mail_Status__c: 'Paused' } });
    });

    it('stores the opposite of an "OK to" switch', async () => {
        const root = await mount();
        fire(root.querySelector('[data-stored="phoneAllowed"]'), 'change', { checked: false });
        await flush();
        expect(updateRecord).toHaveBeenCalledWith({ fields: { Id: ELLIE, DoNotCall: true } });
        expect(refreshApex).toHaveBeenCalled();
        expect(toasts[0].variant).toBe('success');
    });

    it('puts a switch back when the save fails', async () => {
        updateRecord.mockRejectedValue({ body: { message: 'No access' } });
        const root = await mount();
        const toggle = root.querySelector('[data-stored="emailAllowed"]');
        toggle.checked = false;
        fire(toggle, 'change', { checked: false });
        await flush();
        expect(toggle.checked).toBe(true);
        expect(toasts[0]).toMatchObject({ variant: 'error', message: 'No access' });
    });

    it('changes one status from the row menu and keeps the rest', async () => {
        const root = await mount();
        fire(root.querySelector('lightning-button-menu[data-key="k1"]'), 'select', { value: 'status:Invalid' });
        await flush();
        const { ownerId, input } = savePoint.mock.calls[0][0];
        expect(ownerId).toBe(ELLIE);
        expect(input).toMatchObject({ key: 'k1', status: 'Invalid', isPrimary: true, okFor: ['Calls'] });
    });

    it('edits in place and closes the form once saved', async () => {
        const root = await mount();
        root.querySelector('lightning-button-icon[data-key="k3"]').click();
        await flush();
        const form = root.querySelector('c-donor-preference-form');
        const inputs = [...form.shadowRoot.querySelectorAll('[data-field]')];
        inputs.forEach((i) => {
            i.reportValidity = () => true;
        });
        expect(inputs.find((i) => i.dataset.field === 'isPrimary').disabled).toBe(true);
        fire(
            inputs.find((i) => i.dataset.field === 'okFor'),
            'change',
            { value: ['Receipts', 'Events'] }
        );
        [...form.shadowRoot.querySelectorAll('lightning-button')].find((b) => b.label === 'Save').click();
        await flush();
        expect(savePoint.mock.calls[0][0].input).toMatchObject({ key: 'k3', okFor: ['Receipts', 'Events'] });
        expect(root.querySelector('c-donor-preference-form')).toBeNull();
    });

    it('does not save an invalid form, and keeps it open when the server says no', async () => {
        savePoint.mockRejectedValue({ body: { message: 'already on the list' } });
        const root = await mount();
        root.querySelector('lightning-button[data-type="Phone"]').click();
        await flush();
        const form = root.querySelector('c-donor-preference-form');
        const save = [...form.shadowRoot.querySelectorAll('lightning-button')].find((b) => b.label === 'Save');
        save.click(); // the stub's reportValidity() returns nothing, which counts as invalid
        await flush();
        expect(savePoint).not.toHaveBeenCalled();

        form.shadowRoot.querySelectorAll('[data-field]').forEach((i) => {
            i.reportValidity = () => true;
        });
        save.click();
        await flush();
        expect(savePoint.mock.calls[0][0].input.key).toBeUndefined();
        expect(toasts[0].message).toBe('already on the list');
        expect(root.querySelector('c-donor-preference-form')).not.toBeNull();
    });

    it('asks before removing', async () => {
        LightningConfirm.open = jest.fn().mockResolvedValueOnce(false).mockResolvedValueOnce(true);
        const root = await mount();
        const menu = root.querySelector('lightning-button-menu[data-key="k2"]');
        fire(menu, 'select', { value: 'delete' });
        await flush();
        expect(deletePoint).not.toHaveBeenCalled();
        fire(menu, 'select', { value: 'delete' });
        await flush();
        expect(deletePoint).toHaveBeenCalledWith({ ownerId: ELLIE, key: 'k2' });
    });
});
