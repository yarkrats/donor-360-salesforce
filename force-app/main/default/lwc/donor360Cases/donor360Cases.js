import { LightningElement, api, wire } from 'lwc';
import { getRelatedListRecords } from 'lightning/uiRelatedListApi';
import { NavigationMixin } from 'lightning/navigation';
import { reduceErrors } from 'c/donor360Utils';

const FIELDS = [
    'Case.Id',
    'Case.CaseNumber',
    'Case.Subject',
    'Case.Description',
    'Case.Origin',
    'Case.Priority',
    'Case.Status',
    'Case.IsClosed',
    'Case.CreatedDate',
    'Case.ClosedDate'
];
// Relationship fields go in optionalFields so the list still loads if the user can't see them.
const OPTIONAL_FIELDS = ['Case.Owner.Name'];

const STATUS_CLASS = {
    New: 'slds-theme_warning',
    'In Progress': 'slds-theme_warning',
    Working: 'slds-theme_warning',
    Escalated: 'slds-theme_error',
    Closed: ''
};

const CHANNEL_ICON = {
    Phone: 'utility:call',
    Email: 'utility:email',
    Web: 'utility:world',
    Chat: 'utility:chat'
};

const FILTERS = [
    { label: 'All cases', value: 'all' },
    { label: 'Open only', value: 'open' }
];

function value(record, field) {
    const f = record.fields[field];
    return f ? (f.displayValue ?? f.value) : null;
}

function rawValue(record, field) {
    const f = record.fields[field];
    return f ? f.value : null;
}

export default class Donor360Cases extends NavigationMixin(LightningElement) {
    @api recordId;
    @api maxRows = 10;

    filter = 'all';
    filterOptions = FILTERS;
    records = [];
    error;
    loaded = false;

    @wire(getRelatedListRecords, {
        parentRecordId: '$recordId',
        relatedListId: 'Cases',
        fields: FIELDS,
        optionalFields: OPTIONAL_FIELDS,
        sortBy: ['-Case.CreatedDate'],
        pageSize: '$maxRows'
    })
    wiredCases({ data, error }) {
        if (data) {
            this.records = data.records;
            this.error = undefined;
            this.loaded = true;
        } else if (error) {
            this.records = [];
            this.error = error;
            this.loaded = true;
        }
    }

    get cases() {
        return this.records
            .map((r) => {
                const status = rawValue(r, 'Status');
                const priority = rawValue(r, 'Priority');
                const channel = rawValue(r, 'Origin');
                const owner = r.fields.Owner?.value?.fields?.Name?.value;
                return {
                    id: r.id,
                    number: rawValue(r, 'CaseNumber'),
                    subject: rawValue(r, 'Subject') || '(no subject)',
                    summary: rawValue(r, 'Description'),
                    channel: value(r, 'Origin') || '—',
                    channelIcon: CHANNEL_ICON[channel] || 'utility:case',
                    priority: value(r, 'Priority'),
                    priorityClass: 'slds-badge' + (priority === 'High' ? ' slds-theme_error' : ''),
                    status: value(r, 'Status'),
                    statusClass: 'slds-badge ' + (STATUS_CLASS[status] ?? 'slds-theme_warning'),
                    isClosed: rawValue(r, 'IsClosed') === true,
                    opened: rawValue(r, 'CreatedDate'),
                    closed: rawValue(r, 'ClosedDate'),
                    owner: owner || '—'
                };
            })
            .filter((c) => this.filter === 'all' || !c.isClosed);
    }

    get totalCount() {
        return this.records.length;
    }

    get openCount() {
        return this.records.filter((r) => rawValue(r, 'IsClosed') !== true).length;
    }

    get summaryText() {
        const total = this.totalCount;
        return `${total} ${total === 1 ? 'case' : 'cases'} · ${this.openCount} open · summaries inline, no need to open each`;
    }

    get hasCases() {
        return this.cases.length > 0;
    }

    get showEmpty() {
        return this.loaded && !this.error && !this.hasCases;
    }

    get errorMessage() {
        return reduceErrors(this.error);
    }

    handleFilter(event) {
        this.filter = event.detail.value;
    }

    handleOpen(event) {
        event.preventDefault();
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: event.currentTarget.dataset.id,
                objectApiName: 'Case',
                actionName: 'view'
            }
        });
    }

    handleNew() {
        // Standard "New Case" page, prefilled with this contact. No custom form needed.
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: { objectApiName: 'Case', actionName: 'new' },
            state: {
                defaultFieldValues: `ContactId=${this.recordId}`,
                useRecordTypeCheck: 1
            }
        });
    }
}
