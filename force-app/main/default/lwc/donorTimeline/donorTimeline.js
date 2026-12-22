import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getTimeline from '@salesforce/apex/Donor360Controller.getTimeline';
import { formatDate, reduceErrors } from 'c/donor360Utils';

// kind -> how it looks. Icons are standard SLDS icons, so no static resources needed.
const KINDS = {
    call: { label: 'Calls', icon: 'standard:log_a_call', accent: '#48c3cc' },
    email: { label: 'Emails', icon: 'standard:email', accent: '#939393' },
    task: { label: 'Tasks', icon: 'standard:task', accent: '#3ba755' },
    case: { label: 'Cases', icon: 'standard:case', accent: '#f2cf5b' },
    gift: { label: 'Gifts', icon: 'standard:opportunity', accent: '#ff5d2d' },
    campaign: { label: 'Campaigns', icon: 'standard:campaign', accent: '#f49756' },
    interaction: { label: 'External', icon: 'standard:messaging_conversation', accent: '#032d60' }
};

// External interactions (Interaction__c) get an icon per type. The color stays the same for all of them.
const INTERACTION_ICONS = {
    Appeal: 'standard:announcement',
    Document: 'standard:document'
};

export default class DonorTimeline extends NavigationMixin(LightningElement) {
    @api recordId;
    @api title = 'Every touchpoint';
    @api maxItems = 40;
    /** Hide the many small recurring gifts so the story stands out. */
    @api hideRecurringGifts = false;

    items = [];
    error;
    loaded = false;
    activeFilter = 'all';

    @wire(getTimeline, { contactId: '$recordId', maxItems: '$maxItems', includeRecurringGifts: '$showRecurringGifts' })
    wired({ data, error }) {
        if (data) {
            this.items = data;
            this.error = undefined;
            this.loaded = true;
        } else if (error) {
            this.error = reduceErrors(error);
            this.loaded = true;
        }
    }

    get isLoading() {
        return !this.loaded;
    }

    get showRecurringGifts() {
        return !this.hideRecurringGifts;
    }

    get visibleItems() {
        return this.items;
    }

    get filters() {
        const counts = {};
        this.visibleItems.forEach((i) => {
            counts[i.kind] = (counts[i.kind] || 0) + 1;
        });
        const all = { key: 'all', label: `All (${this.visibleItems.length})` };
        const kinds = Object.keys(KINDS)
            .filter((k) => counts[k])
            .map((k) => ({ key: k, label: `${KINDS[k].label} (${counts[k]})` }));
        return [all, ...kinds].map((f) => ({
            ...f,
            variant: f.key === this.activeFilter ? 'brand' : 'neutral'
        }));
    }

    get entries() {
        return this.visibleItems
            .filter((i) => this.activeFilter === 'all' || i.kind === this.activeFilter)
            .map((i, idx) => {
                const kind = KINDS[i.kind] || KINDS.task;
                return {
                    key: `${i.recordId}-${idx}`,
                    recordId: i.recordId,
                    icon: INTERACTION_ICONS[i.interactionType] || kind.icon,
                    iconClass: i.isExternal ? 'icon icon_external' : 'icon',
                    title: i.title,
                    body: i.body,
                    meta: [formatDate(i.occurredAt), i.interactionType, i.channel, i.who].filter(Boolean).join(' · '),
                    upcoming: i.upcoming,
                    isExternal: i.isExternal,
                    cls: ['entry', i.upcoming && 'entry_upcoming', i.isExternal && 'entry_external']
                        .filter(Boolean)
                        .join(' '),
                    railStyle: `background: ${kind.accent};`
                };
            });
    }

    get isEmpty() {
        return this.loaded && !this.error && this.entries.length === 0;
    }

    handleFilter(event) {
        this.activeFilter = event.target.dataset.key;
    }

    handleOpen(event) {
        event.preventDefault();
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: event.currentTarget.dataset.id, actionName: 'view' }
        });
    }
}
