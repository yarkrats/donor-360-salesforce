import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getProgramSummary from '@salesforce/apex/Donor360PanelsController.getProgramSummary';
import { formatCompactCurrency, formatDate, reduceErrors, PALETTE } from 'c/donor360Utils';

const EVENT_ICON = {
    Run: 'utility:trail',
    'Volunteer Day': 'utility:like',
    'Hosted Event': 'utility:home',
    Gala: 'utility:event',
    Reception: 'utility:event'
};

const STATUS_BADGE = {
    Active: 'slds-badge slds-theme_success',
    Pledged: 'slds-badge slds-badge_lightest',
    Lapsed: 'slds-badge slds-theme_warning',
    Completed: 'slds-badge'
};

export default class Donor360Programs extends NavigationMixin(LightningElement) {
    @api recordId;

    summary;
    error;

    @wire(getProgramSummary, { contactId: '$recordId' })
    wiredSummary({ data, error }) {
        if (data) {
            this.summary = data;
            this.error = undefined;
        } else if (error) {
            this.summary = undefined;
            this.error = error;
        }
    }

    get isLoading() {
        return !this.summary && !this.error;
    }

    get errorMessage() {
        return reduceErrors(this.error);
    }

    get stats() {
        const s = this.summary || {};
        return [
            { key: 'hours', value: Math.round(s.volunteerHours || 0), label: 'Volunteer Hrs' },
            { key: 'attended', value: s.eventsAttended || 0, label: 'Events Attended' },
            { key: 'hosted', value: s.eventsHosted || 0, label: 'Events Hosted' },
            { key: 'races', value: s.racesRun || 0, label: 'Races Run' }
        ];
    }

    get programs() {
        const rows = (this.summary && this.summary.programs) || [];
        const max = Math.max(1, ...rows.map((p) => p.totalGiven || 0));
        return rows.map((p, i) => {
            const color = p.color || PALETTE[i % PALETTE.length];
            const pct = Math.round(((p.totalGiven || 0) / max) * 100);
            const meta = [p.role, p.sinceYear ? `since ${p.sinceYear}` : null].filter(Boolean).join(' · ');
            return {
                key: p.programId,
                id: p.programId,
                name: p.name,
                meta,
                total: formatCompactCurrency(p.totalGiven || 0),
                status: p.status,
                badgeClass: STATUS_BADGE[p.status] || 'slds-badge',
                iconStyle: `background:${color}`,
                barStyle: `background:${color};width:${pct}%`,
                ariaLabel: `${p.name}: ${pct}% of the top program`
            };
        });
    }

    get hasPrograms() {
        return this.programs.length > 0;
    }

    get events() {
        const rows = (this.summary && this.summary.events) || [];
        return rows.map((e, i) => ({
            key: (e.campaignId || '') + i,
            id: e.campaignId,
            name: e.name,
            meta: [e.programName, e.role].filter(Boolean).join(' · '),
            icon: EVENT_ICON[e.eventType] || 'utility:event',
            raised: e.amountRaised > 0 ? `Raised ${formatCompactCurrency(e.amountRaised)}` : null,
            date: formatDate(e.eventDate)
        }));
    }

    get hasEvents() {
        return this.events.length > 0;
    }

    get showEmpty() {
        return !!this.summary && !this.hasPrograms && !this.hasEvents;
    }

    handleOpen(event) {
        event.preventDefault();
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: event.currentTarget.dataset.id, actionName: 'view' }
        });
    }
}
