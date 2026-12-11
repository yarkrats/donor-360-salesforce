import { LightningElement, api, wire } from 'lwc';
import { getRecord } from 'lightning/uiRecordApi';
import { reduceErrors } from 'c/donor360Utils';

const FIELDS = [
    'Contact.Name',
    'Contact.MailingStreet',
    'Contact.MailingCity',
    'Contact.MailingState',
    'Contact.MailingPostalCode',
    'Contact.MailingCountry',
    'Contact.OtherStreet',
    'Contact.OtherCity',
    'Contact.OtherState',
    'Contact.OtherPostalCode',
    'Contact.OtherCountry'
];
// Custom and cross-object fields are optional so the card still works if a field is hidden.
const OPTIONAL_FIELDS = [
    'Contact.Do_Not_Mail__c',
    'Contact.Other_Address_Label__c',
    'Contact.Other_Address_Season__c',
    'Contact.Account.Name',
    'Contact.Account.BillingStreet',
    'Contact.Account.BillingCity',
    'Contact.Account.BillingState',
    'Contact.Account.BillingPostalCode',
    'Contact.Account.BillingCountry'
];

function v(fields, name) {
    return fields[name] ? fields[name].value : null;
}

function buildAddress(street, city, state, postalCode, country) {
    if (!street && !city && !postalCode) {
        return null;
    }
    return { Street: street, City: city, State: state, PostalCode: postalCode, Country: country };
}

export default class Donor360Addresses extends LightningElement {
    @api recordId;
    @api showHousehold = false;

    record;
    error;
    selectedKey;

    @wire(getRecord, { recordId: '$recordId', fields: FIELDS, optionalFields: OPTIONAL_FIELDS })
    wiredRecord({ data, error }) {
        if (data) {
            this.record = data;
            this.error = undefined;
        } else if (error) {
            this.record = undefined;
            this.error = error;
        }
    }

    get doNotMail() {
        return this.record ? v(this.record.fields, 'Do_Not_Mail__c') === true : false;
    }

    get addresses() {
        if (!this.record) {
            return [];
        }
        const f = this.record.fields;
        const list = [];
        const mailing = buildAddress(
            v(f, 'MailingStreet'),
            v(f, 'MailingCity'),
            v(f, 'MailingState'),
            v(f, 'MailingPostalCode'),
            v(f, 'MailingCountry')
        );
        if (mailing) {
            list.push({
                key: 'mailing',
                kind: 'Primary — Mailing',
                isDefault: true,
                season: 'Year-round',
                location: mailing,
                mailActive: true
            });
        }
        const other = buildAddress(
            v(f, 'OtherStreet'),
            v(f, 'OtherCity'),
            v(f, 'OtherState'),
            v(f, 'OtherPostalCode'),
            v(f, 'OtherCountry')
        );
        if (other) {
            const season = v(f, 'Other_Address_Season__c');
            list.push({
                key: 'other',
                kind: v(f, 'Other_Address_Label__c') || 'Other',
                isDefault: false,
                season: season || 'Alternate',
                location: other,
                // A seasonal address only gets mail in season, so show it as paused.
                mailActive: !season
            });
        }
        const account = f.Account && f.Account.value;
        if (this.showHousehold && account) {
            const af = account.fields;
            const billing = buildAddress(
                v(af, 'BillingStreet'),
                v(af, 'BillingCity'),
                v(af, 'BillingState'),
                v(af, 'BillingPostalCode'),
                v(af, 'BillingCountry')
            );
            // Skip the household address when it's the same place as one already shown.
            const same = (a) => a.location.Street === billing.Street && a.location.PostalCode === billing.PostalCode;
            if (billing && !list.some(same)) {
                list.push({
                    key: 'household',
                    kind: `Household — ${v(af, 'Name')}`,
                    isDefault: false,
                    season: 'Household',
                    location: billing,
                    mailActive: true
                });
            }
        }
        return list.map((a) => {
            const active = a.mailActive && !this.doNotMail;
            const loc = a.location;
            return {
                ...a,
                line1: loc.Street,
                line2: [loc.City, [loc.State, loc.PostalCode].filter(Boolean).join(' ')].filter(Boolean).join(', '),
                mailLabel: `Direct mail ${active ? 'Active' : 'Paused'}`,
                mailClass: 'slds-badge ' + (active ? 'slds-theme_success' : 'slds-theme_warning'),
                cardClass: 'addr slds-box slds-box_x-small' + (a.key === this.selectedKey ? ' addr_selected' : '')
            };
        });
    }

    get hasAddresses() {
        return this.addresses.length > 0;
    }

    get mapMarkers() {
        return this.addresses.map((a) => ({
            location: a.location,
            value: a.key,
            title: a.kind,
            description: [a.line1, a.line2].filter(Boolean).join(', '),
            icon: a.key === 'household' ? 'standard:household' : 'standard:address'
        }));
    }

    get zoomLevel() {
        // One pin: zoom to the street. Several: let the map fit them all.
        return this.addresses.length === 1 ? 14 : undefined;
    }

    get mailNote() {
        if (this.doNotMail) {
            return 'Do-not-mail flag is ON for this donor. No direct mail goes to any address.';
        }
        const paused = this.addresses.filter((a) => a.mailLabel.endsWith('Paused'));
        return paused.length
            ? `Donor accepts direct mail at active addresses. ${paused.map((a) => `${a.kind} (${a.season})`).join(', ')} is paused out of season.`
            : 'Donor accepts direct mail at every address on file.';
    }

    get showEmpty() {
        return !!this.record && !this.hasAddresses;
    }

    get errorMessage() {
        return reduceErrors(this.error);
    }

    handleMarkerSelect(event) {
        this.selectedKey = event.target.selectedMarkerValue;
    }

    handleCardClick(event) {
        this.selectedKey = event.currentTarget.dataset.key;
    }
}
