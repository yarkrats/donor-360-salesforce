import { createElement } from 'lwc';
import Donor360Addresses from 'c/donor360Addresses';
import { getRecord } from 'lightning/uiRecordApi';

const flush = () => Promise.resolve();

function fields(obj) {
    const out = {};
    Object.entries(obj).forEach(([k, v]) => {
        out[k] = { value: v };
    });
    return out;
}

function contact(extra = {}) {
    return {
        id: '003000000000001AAA',
        fields: {
            ...fields({
                Name: 'Eleanor Whitfield',
                MailingStreet: '2480 Pacific Avenue',
                MailingCity: 'San Francisco',
                MailingState: 'CA',
                MailingPostalCode: '94115',
                MailingCountry: null,
                OtherStreet: '9 Vine Hill Road',
                OtherCity: 'Sonoma',
                OtherState: 'CA',
                OtherPostalCode: '95476',
                OtherCountry: null,
                Do_Not_Mail__c: false,
                Other_Address_Label__c: 'Seasonal — Vineyard',
                Other_Address_Season__c: 'Summer (May–Oct)',
                ...extra
            }),
            Account: {
                value: {
                    fields: fields({
                        Name: 'Whitfield Household',
                        BillingStreet: 'PO Box 1140',
                        BillingCity: 'San Francisco',
                        BillingState: 'CA',
                        BillingPostalCode: '94104',
                        BillingCountry: null
                    })
                }
            }
        }
    };
}

describe('c-donor360-addresses', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    function mount(showHousehold = true) {
        const el = createElement('c-donor360-addresses', { is: Donor360Addresses });
        el.recordId = '003000000000001AAA';
        el.showHousehold = showHousehold;
        document.body.appendChild(el);
        return el;
    }

    it('pins every address on the map and shows one card each', async () => {
        const el = mount();
        getRecord.emit(contact());
        await flush();

        const map = el.shadowRoot.querySelector('lightning-map');
        expect(map.mapMarkers.length).toBe(3);
        expect(map.mapMarkers[0].location).toEqual({
            Street: '2480 Pacific Avenue',
            City: 'San Francisco',
            State: 'CA',
            PostalCode: '94115',
            Country: null
        });
        const cards = el.shadowRoot.querySelectorAll('.addr');
        expect(cards.length).toBe(3);
        // Label and Default badge are separate elements, so they never run together.
        expect(cards[0].querySelector('.addr-kind-label').textContent).toBe('Primary — Mailing');
        expect(cards[0].querySelector('.default-badge').textContent).toBe('Default');
        expect(cards[1].textContent).toContain('Seasonal — Vineyard');
        expect(cards[1].textContent).toContain('Direct mail Paused');
        expect(cards[2].textContent).toContain('Household — Whitfield Household');
    });

    it('leaves out the household address when the setting is off', async () => {
        const el = mount(false);
        getRecord.emit(contact());
        await flush();
        expect(el.shadowRoot.querySelectorAll('.addr').length).toBe(2);
    });

    it('pauses mail everywhere when Do Not Mail is on', async () => {
        const el = mount();
        getRecord.emit(contact({ Do_Not_Mail__c: true }));
        await flush();
        const labels = [...el.shadowRoot.querySelectorAll('.addr')].map((c) => c.textContent);
        labels.forEach((t) => expect(t).toContain('Direct mail Paused'));
        expect(el.shadowRoot.querySelector('.mail-note').textContent).toContain('Do-not-mail flag is ON');
    });

    it('highlights a card when it is clicked', async () => {
        const el = mount();
        getRecord.emit(contact());
        await flush();
        el.shadowRoot.querySelectorAll('.addr')[1].click();
        await flush();
        expect(el.shadowRoot.querySelectorAll('.addr')[1].className).toContain('addr_selected');
        expect(el.shadowRoot.querySelector('lightning-map').selectedMarkerValue).toBe('other');
    });

    it('skips the household address when it matches the mailing address', async () => {
        const el = mount();
        const record = contact();
        record.fields.Account.value.fields.BillingStreet.value = '2480 Pacific Avenue';
        record.fields.Account.value.fields.BillingPostalCode.value = '94115';
        getRecord.emit(record);
        await flush();
        expect(el.shadowRoot.querySelectorAll('.addr').length).toBe(2);
    });

    it('shows an empty state with no addresses', async () => {
        const el = mount(false);
        getRecord.emit({ id: '003', fields: fields({ Name: 'Nobody' }) });
        await flush();
        expect(el.shadowRoot.querySelector('.empty')).not.toBeNull();
    });
});
