import { LightningElement, api, wire } from 'lwc';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import getGivingSummary from '@salesforce/apex/Donor360Controller.getGivingSummary';
import getHousehold from '@salesforce/apex/Donor360HouseholdController.getHousehold';
import { formatCurrency, formatCompactCurrency, formatDate, initials, reduceErrors } from 'c/donor360Utils';

import NAME from '@salesforce/schema/Account.Name';
import PHONE from '@salesforce/schema/Account.Phone';
import CITY from '@salesforce/schema/Account.BillingCity';
import STATE from '@salesforce/schema/Account.BillingState';
import MAIL from '@salesforce/schema/Account.Direct_Mail_Status__c';

const FIELDS = [NAME, PHONE, CITY, STATE, MAIL];

/** Household banner: who lives here and what the household gives together. */
export default class DonorHouseholdHeader extends LightningElement {
    @api recordId;
    @api showKpis = false;

    account;
    summary;
    household;
    error;

    @wire(getRecord, { recordId: '$recordId', fields: FIELDS })
    wiredAccount({ data, error }) {
        if (data) {
            this.account = data;
        } else if (error) {
            this.error = reduceErrors(error);
        }
    }

    @wire(getGivingSummary, { recordId: '$recordId' })
    wiredSummary({ data, error }) {
        if (data) {
            this.summary = data;
        } else if (error) {
            this.error = reduceErrors(error);
        }
    }

    @wire(getHousehold, { accountId: '$recordId' })
    wiredHousehold({ data, error }) {
        if (data) {
            this.household = data;
        } else if (error) {
            this.error = reduceErrors(error);
        }
    }

    field(f) {
        return this.account ? getFieldValue(this.account, f) : null;
    }
    get isLoaded() {
        return !!this.account;
    }
    get isLoading() {
        return !this.account && !this.error;
    }
    get name() {
        return this.field(NAME);
    }
    get initials() {
        return initials(this.name);
    }
    get subtitle() {
        const place = [this.field(CITY), this.field(STATE)].filter(Boolean).join(', ');
        const members = this.household ? `${this.household.members.length} members` : '';
        return [members, place].filter(Boolean).join(' · ');
    }
    get preferredLine() {
        if (!this.household) {
            return '';
        }
        return this.household.members.map((m) => m.name).join(' · ');
    }
    get badges() {
        const mail = this.field(MAIL) || 'Active';
        return [
            { key: 'type', label: 'Household', cls: 'badge' },
            {
                key: 'mail',
                label: `Direct mail: ${mail}`,
                cls: mail === 'Active' ? 'badge badge_promoter' : 'badge badge_passive'
            },
            { key: 'phone', label: this.field(PHONE) ? `Landline ${this.field(PHONE)}` : 'No landline', cls: 'badge' }
        ];
    }

    get kpis() {
        const s = this.summary;
        if (!s) {
            return [];
        }
        return [
            {
                key: 'lifetime',
                label: 'Household giving',
                value: formatCompactCurrency(s.lifetime),
                hint: `${s.giftCount} gifts`
            },
            {
                key: 'ytd',
                label: 'This year',
                value: formatCompactCurrency(s.ytd),
                hint: `avg gift ${formatCurrency(s.averageGift)}`
            },
            {
                key: 'largest',
                label: 'Largest gift',
                value: s.largestGift ? formatCompactCurrency(s.largestGift.amount) : '—',
                hint: s.largestGift ? formatDate(s.largestGift.giftDate) : ''
            },
            {
                key: 'streak',
                label: 'Giving streak',
                value: `${s.consecutiveYears} yrs`,
                hint: s.donorSinceYear ? `giving since ${s.donorSinceYear}` : ''
            }
        ];
    }
    get hasKpis() {
        return this.showKpis && this.kpis.length > 0;
    }
}
