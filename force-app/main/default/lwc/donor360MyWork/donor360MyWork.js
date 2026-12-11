import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import getMyWork from '@salesforce/apex/Donor360MyWorkController.getMyWork';
import { formatDate, reduceErrors } from 'c/donor360Utils';

const CHANNELS = [
    { key: 'All', label: 'All', icon: 'utility:apps' },
    { key: 'Phone', label: 'Phone', icon: 'utility:call' },
    { key: 'Email', label: 'Email', icon: 'utility:email' },
    { key: 'Chat', label: 'Chat', icon: 'utility:chat' }
];
const CHANNEL_ICON = { Phone: 'utility:call', Email: 'utility:email', Chat: 'utility:chat' };
const PRIORITY_CLASS = { High: 'pill pill_high', Medium: 'pill pill_med', Low: 'pill' };

/** The agent's home: their phone, email and chat cases (open or completed) and open tasks. */
export default class Donor360MyWork extends NavigationMixin(LightningElement) {
    work;
    error;
    wiredResult;
    view = 'open'; // open | completed
    channel = 'All';
    search = '';

    @wire(getMyWork)
    wired(result) {
        this.wiredResult = result;
        if (result.data) {
            this.work = result.data;
            this.error = undefined;
        } else if (result.error) {
            this.error = reduceErrors(result.error);
        }
    }

    get isLoading() {
        return !this.work && !this.error;
    }
    get greeting() {
        const h = new Date().getHours();
        const part = h < 12 ? 'Good morning' : h < 18 ? 'Good afternoon' : 'Good evening';
        return this.work && this.work.firstName ? `${part}, ${this.work.firstName}` : part;
    }

    get cases() {
        return this.work ? this.work.cases : [];
    }
    get openCases() {
        return this.cases.filter((c) => !c.isClosed);
    }

    get kpis() {
        const weekAgo = Date.now() - 7 * 24 * 3600 * 1000;
        const closedThisWeek = this.cases.filter((c) => c.isClosed && c.closedAt && Date.parse(c.closedAt) > weekAgo);
        const tasks = this.work ? this.work.tasks : [];
        return [
            { key: 'open', label: 'Open cases', value: this.openCases.length },
            { key: 'high', label: 'High priority', value: this.openCases.filter((c) => c.priority === 'High').length },
            { key: 'closed', label: 'Closed this week', value: closedThisWeek.length },
            { key: 'tasks', label: 'Overdue tasks', value: tasks.filter((t) => t.overdue).length }
        ];
    }

    get viewOptions() {
        return [
            { label: `Open (${this.openCases.length})`, value: 'open' },
            { label: `Completed (${this.cases.length - this.openCases.length})`, value: 'completed' }
        ];
    }

    get channelButtons() {
        const inView = this.cases.filter((c) => (this.view === 'open' ? !c.isClosed : c.isClosed));
        return CHANNELS.map((ch) => {
            const count = ch.key === 'All' ? inView.length : inView.filter((c) => c.channel === ch.key).length;
            return {
                ...ch,
                label: `${ch.label} (${count})`,
                variant: ch.key === this.channel ? 'brand' : 'neutral'
            };
        });
    }

    get visibleCases() {
        const q = this.search.trim().toLowerCase();
        return this.cases
            .filter((c) => (this.view === 'open' ? !c.isClosed : c.isClosed))
            .filter((c) => this.channel === 'All' || c.channel === this.channel)
            .filter((c) => !q || [c.subject, c.contactName, c.caseNumber].some((v) => v && v.toLowerCase().includes(q)))
            .map((c) => ({
                ...c,
                icon: CHANNEL_ICON[c.channel] || 'utility:case',
                priorityClass: PRIORITY_CLASS[c.priority] || 'pill',
                when: this.view === 'open' ? `Opened ${formatDate(c.openedAt)}` : `Closed ${formatDate(c.closedAt)}`
            }));
    }
    get noCases() {
        return this.work && this.visibleCases.length === 0;
    }

    get tasks() {
        return (this.work ? this.work.tasks : []).map((t) => ({
            ...t,
            due: t.dueDate ? formatDate(t.dueDate) : 'No due date',
            dueClass: t.overdue ? 'meta overdue' : 'meta'
        }));
    }
    get noTasks() {
        return this.work && this.tasks.length === 0;
    }

    handleView(event) {
        this.view = event.detail.value;
    }
    handleChannel(event) {
        this.channel = event.currentTarget.dataset.key;
    }
    handleSearch(event) {
        this.search = event.target.value || '';
    }
    handleRefresh() {
        refreshApex(this.wiredResult);
    }
    handleOpen(event) {
        event.preventDefault();
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: event.currentTarget.dataset.id, actionName: 'view' }
        });
    }
}
