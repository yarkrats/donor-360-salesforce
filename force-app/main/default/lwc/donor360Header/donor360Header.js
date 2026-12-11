import { LightningElement, api, wire } from 'lwc';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import getGivingSummary from '@salesforce/apex/Donor360Controller.getGivingSummary';
import { formatCurrency, formatCompactCurrency, formatDate, initials, reduceErrors } from 'c/donor360Utils';

// Importing fields by reference (instead of strings) lets Salesforce block
// anyone from deleting a field this component depends on.
import NAME from '@salesforce/schema/Contact.Name';
import TITLE from '@salesforce/schema/Contact.Title';
import ACCOUNT_NAME from '@salesforce/schema/Contact.Account.Name';
import PREFERRED_NAME from '@salesforce/schema/Contact.Preferred_Name__c';
import PRONOUNS from '@salesforce/schema/Contact.Pronouns__c';
import STATUS from '@salesforce/schema/Contact.Donor_Status__c';
import SEGMENT from '@salesforce/schema/Contact.Donor_Segment__c';
import CHANNEL from '@salesforce/schema/Contact.Preferred_Channel__c';
import NPS from '@salesforce/schema/Contact.NPS_Score__c';
import NPS_CATEGORY from '@salesforce/schema/Contact.NPS_Category__c';
import SENTIMENT from '@salesforce/schema/Contact.Sentiment_Score__c';
import RECURRING_AMOUNT from '@salesforce/schema/Contact.Recurring_Amount__c';
import RECURRING_CADENCE from '@salesforce/schema/Contact.Recurring_Cadence__c';
import AGE from '@salesforce/schema/Contact.Age__c';

const FIELDS = [
    NAME,
    TITLE,
    ACCOUNT_NAME,
    PREFERRED_NAME,
    PRONOUNS,
    STATUS,
    SEGMENT,
    CHANNEL,
    NPS,
    NPS_CATEGORY,
    SENTIMENT,
    RECURRING_AMOUNT,
    RECURRING_CADENCE,
    AGE
];

const RING_RADIUS = 34;
const RING_CIRCUMFERENCE = 2 * Math.PI * RING_RADIUS;

export default class Donor360Header extends LightningElement {
    @api recordId;
    /** Set in Lightning App Builder: show or hide the KPI strip. */
    @api showKpis = false;

    contact;
    summary;
    error;

    @wire(getRecord, { recordId: '$recordId', fields: FIELDS })
    wiredContact({ data, error }) {
        if (data) {
            this.contact = data;
            this.error = undefined;
        } else if (error) {
            this.error = reduceErrors(error);
        }
    }

    @wire(getGivingSummary, { contactId: '$recordId' })
    wiredSummary({ data, error }) {
        if (data) {
            this.summary = data;
        } else if (error) {
            this.error = reduceErrors(error);
        }
    }

    field(f) {
        return this.contact ? getFieldValue(this.contact, f) : null;
    }

    get isLoaded() {
        return !!this.contact;
    }
    get isLoading() {
        return !this.contact && !this.error;
    }
    get name() {
        return this.field(NAME);
    }
    get initials() {
        return initials(this.name);
    }
    get subtitle() {
        return [this.field(TITLE), this.field(ACCOUNT_NAME)].filter(Boolean).join(' · ');
    }
    get preferredLine() {
        const parts = [];
        if (this.field(PREFERRED_NAME)) {
            parts.push(`Goes by "${this.field(PREFERRED_NAME)}"`);
        }
        if (this.field(PRONOUNS)) {
            parts.push(this.field(PRONOUNS));
        }
        if (this.field(AGE)) {
            parts.push(`${this.field(AGE)} yrs`);
        }
        if (this.field(CHANNEL)) {
            parts.push(`Prefers ${this.field(CHANNEL)}`);
        }
        return parts.join(' · ');
    }
    get badges() {
        const npsCategory = this.field(NPS_CATEGORY);
        return [
            { key: 'status', label: this.field(STATUS), cls: 'badge badge_status' },
            { key: 'segment', label: this.field(SEGMENT), cls: 'badge badge_segment' },
            {
                key: 'nps',
                label: npsCategory ? `${npsCategory} · NPS ${this.field(NPS)}` : null,
                cls: `badge badge_nps badge_${(npsCategory || '').toLowerCase()}`
            },
            {
                key: 'recurring',
                label: this.field(RECURRING_AMOUNT)
                    ? `${formatCurrency(this.field(RECURRING_AMOUNT))} ${this.field(RECURRING_CADENCE) || ''} sustainer`
                    : null,
                cls: 'badge badge_recurring'
            }
        ].filter((b) => b.label);
    }

    // ---- sentiment ring ----
    get sentiment() {
        return this.field(SENTIMENT);
    }
    get hasSentiment() {
        return this.sentiment !== null && this.sentiment !== undefined;
    }
    get ringDasharray() {
        return `${RING_CIRCUMFERENCE} ${RING_CIRCUMFERENCE}`;
    }
    get ringDashoffset() {
        const pct = Math.max(0, Math.min(100, this.sentiment || 0)) / 100;
        return RING_CIRCUMFERENCE * (1 - pct);
    }
    get ringClass() {
        const s = this.sentiment || 0;
        if (s >= 70) {
            return 'ring-value ring_good';
        }
        return s >= 45 ? 'ring-value ring_ok' : 'ring-value ring_risk';
    }
    get sentimentLabel() {
        const s = this.sentiment || 0;
        if (s >= 70) {
            return 'Thriving';
        }
        return s >= 45 ? 'Needs attention' : 'At risk';
    }

    // ---- KPI strip ----
    get kpis() {
        const s = this.summary;
        if (!s) {
            return [];
        }
        return [
            {
                key: 'lifetime',
                label: 'Lifetime giving',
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
                key: 'last',
                label: 'Last gift',
                value: s.lastGift ? formatCompactCurrency(s.lastGift.amount) : '—',
                hint: s.lastGift ? formatDate(s.lastGift.giftDate) : 'No gifts yet'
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
                hint: s.donorSinceYear ? `donor since ${s.donorSinceYear}` : ''
            }
        ];
    }
    get hasKpis() {
        return this.showKpis && this.kpis.length > 0;
    }
}
