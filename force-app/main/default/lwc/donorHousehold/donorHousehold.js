import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getHousehold from '@salesforce/apex/Donor360HouseholdController.getHousehold';
import { formatCompactCurrency, formatDate, initials, reduceErrors } from 'c/donor360Utils';

const VIEWS = {
    addresses: { title: 'Addresses', icon: 'standard:address' },
    individuals: { title: 'Individuals', icon: 'standard:contact' },
    interactions: { title: 'Interactions', icon: 'standard:log_a_call' },
    preferences: { title: 'Mail preferences', icon: 'standard:email_chatter' }
};
const MAIL_CLASS = { Active: 'pill pill_ok', Paused: 'pill pill_warn', 'Opted Out': 'pill pill_off' };

/**
 * One component, four household views (picked in App Builder), all from one cached Apex call:
 * addresses, individuals, interactions (direct mail + landline calls) and mail preferences.
 */
export default class DonorHousehold extends NavigationMixin(LightningElement) {
    @api recordId;
    /** addresses | individuals | interactions | preferences */
    @api view = 'addresses';

    household;
    error;

    @wire(getHousehold, { accountId: '$recordId' })
    wired({ data, error }) {
        if (data) {
            this.household = data;
            this.error = undefined;
        } else if (error) {
            this.error = reduceErrors(error);
        }
    }

    get config() {
        return VIEWS[this.view] || VIEWS.addresses;
    }
    get isLoading() {
        return !this.household && !this.error;
    }
    get showAddresses() {
        return this.household && this.view === 'addresses';
    }
    get showIndividuals() {
        return this.household && this.view === 'individuals';
    }
    get showInteractions() {
        return this.household && this.view === 'interactions';
    }
    get showPreferences() {
        return this.household && this.view === 'preferences';
    }

    // ---- addresses ----
    get addresses() {
        return (this.household ? this.household.addresses : []).map((a) => ({
            ...a,
            lines: [a.street, [a.city, a.state, a.postalCode].filter(Boolean).join(', ')].filter(Boolean),
            title: a.isPrimary ? 'Primary' : a.label,
            subtitle: a.isPrimary ? a.label.replace('Primary: ', '') : '',
            residentsText: a.residents.length ? a.residents.join(', ') : 'Household',
            mailClass: MAIL_CLASS[a.mailStatus] || 'pill',
            cardClass: a.isPrimary ? 'address address_primary' : 'address'
        }));
    }
    get mapMarkers() {
        return this.addresses.map((a) => ({
            location: { Street: a.street, City: a.city, State: a.state, PostalCode: a.postalCode, Country: a.country },
            title: a.title,
            description: a.residentsText
        }));
    }
    get hasMap() {
        return this.mapMarkers.length > 0;
    }

    // ---- individuals ----
    get members() {
        return (this.household ? this.household.members : []).map((m) => ({
            ...m,
            initials: initials(m.name),
            line: [m.title, m.age ? `${m.age} yrs` : null].filter(Boolean).join(' · '),
            badges: [m.status, m.segment, m.npsCategory].filter(Boolean),
            giving: m.lifetimeGiving ? formatCompactCurrency(m.lifetimeGiving) : '$0',
            lastGift: m.lastGiftDate ? `last gift ${formatDate(m.lastGiftDate)}` : 'no gifts yet'
        }));
    }

    // ---- interactions ----
    get hasLandline() {
        return this.household && !!this.household.landline;
    }
    get interactions() {
        return (this.household ? this.household.interactions : []).map((i) => ({
            ...i,
            icon: i.kind === 'call' ? 'standard:log_a_call' : 'standard:campaign',
            kindLabel: i.kind === 'call' ? 'Landline call' : 'Direct mail',
            date: formatDate(i.occurredOn)
        }));
    }
    get noInteractions() {
        return this.household && this.interactions.length === 0;
    }

    // ---- preferences ----
    get householdMail() {
        return this.household ? this.household.directMailStatus : '';
    }
    get householdMailClass() {
        return MAIL_CLASS[this.householdMail] || 'pill';
    }
    get mailFrequency() {
        return (this.household && this.household.mailFrequency) || 'All appeals';
    }
    get memberPrefs() {
        return (this.household ? this.household.members : []).map((m) => ({
            id: m.id,
            name: m.name,
            channel: m.preferredChannel || 'Not set',
            mail: m.doNotMail ? 'Opted out' : 'Yes',
            mailClass: m.doNotMail ? 'pill pill_off' : 'pill pill_ok',
            email: m.emailOptOut ? 'Opted out' : 'Yes',
            emailClass: m.emailOptOut ? 'pill pill_off' : 'pill pill_ok',
            phone: m.doNotCall ? 'Do not call' : 'Yes',
            phoneClass: m.doNotCall ? 'pill pill_off' : 'pill pill_ok'
        }));
    }

    handleOpen(event) {
        event.preventDefault();
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: event.currentTarget.dataset.id, actionName: 'view' }
        });
    }
}
