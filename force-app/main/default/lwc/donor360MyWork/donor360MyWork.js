import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable, updateRecord } from 'lightning/uiRecordApi';
import LightningConfirm from 'lightning/confirm';
import EngageModal from 'c/donor360EngageModal';
import getMyWork from '@salesforce/apex/Donor360MyWorkController.getMyWork';
import simulateInbound from '@salesforce/apex/Donor360InboundSimulator.simulateInbound';
import clearSimulated from '@salesforce/apex/Donor360InboundSimulator.clearSimulated';
import { formatDate, initials, reduceErrors } from 'c/donor360Utils';

const CHANNELS = [
    { key: 'All', label: 'All', icon: 'utility:apps' },
    { key: 'Phone', label: 'Phone', icon: 'utility:call' },
    { key: 'Email', label: 'Email', icon: 'utility:email' },
    { key: 'Chat', label: 'Chat', icon: 'utility:chat' }
];
// What each channel is called on buttons.
const ACTIONS = [
    { channel: 'Phone', label: 'Call', icon: 'utility:call' },
    { channel: 'Email', label: 'Email', icon: 'utility:email' },
    { channel: 'Chat', label: 'Chat', icon: 'utility:chat' }
];
const INBOUND = {
    Phone: { heading: 'Incoming call', accept: 'Answer' },
    Email: { heading: 'New email', accept: 'Reply' },
    Chat: { heading: 'Chat request', accept: 'Accept' }
};
const LAYOUTS = [
    { key: 'cards', label: 'Cards', icon: 'utility:rows' },
    { key: 'list', label: 'List', icon: 'utility:table' },
    { key: 'kanban', label: 'Kanban', icon: 'utility:kanban' }
];
const CHANNEL_ICON = { Phone: 'utility:call', Email: 'utility:email', Chat: 'utility:chat' };
const PRIORITY_CLASS = { High: 'pill pill_high', Medium: 'pill pill_med', Low: 'pill' };
const PRIORITY_RANK = { High: 3, Medium: 2, Low: 1 };

const COLUMNS = [
    { label: 'Case', fieldName: 'caseNumber', sortable: true, initialWidth: 110 },
    {
        label: 'Subject',
        fieldName: 'subject',
        type: 'button',
        sortable: true,
        typeAttributes: { label: { fieldName: 'subject' }, name: 'open', variant: 'base' }
    },
    {
        label: 'Donor',
        fieldName: 'contactName',
        type: 'button',
        sortable: true,
        typeAttributes: { label: { fieldName: 'contactName' }, name: 'openDonor', variant: 'base' }
    },
    {
        label: 'Channel',
        fieldName: 'channel',
        sortable: true,
        initialWidth: 110,
        cellAttributes: { iconName: { fieldName: 'icon' } }
    },
    { label: 'Priority', fieldName: 'priority', sortable: true, initialWidth: 100 },
    { label: 'Status', fieldName: 'status', sortable: true, initialWidth: 110 },
    { label: 'Opened', fieldName: 'openedAt', type: 'date', sortable: true, initialWidth: 120 },
    {
        type: 'action',
        typeAttributes: {
            rowActions: [
                ...ACTIONS.map((a) => ({ label: a.label, name: a.channel })),
                { label: 'Open case', name: 'open' }
            ]
        }
    }
];

const TRAFFIC_INTERVAL_MS = 6000;
const TRAFFIC_LIMIT = 8;
const TRAY_SIZE = 3;

/**
 * The agent's home: their phone, email and chat cases as cards, a list or a kanban board, and open
 * tasks. Calls, emails and chats open in a modal. A simulator stands in for the real channels.
 */
export default class Donor360MyWork extends NavigationMixin(LightningElement) {
    /** Set in Lightning App Builder: hide the demo traffic bar. */
    @api hideSimulator = false;

    work;
    error;
    wiredResult;
    layout = 'cards'; // cards | list | kanban
    view = 'open'; // open | completed
    channel = 'All';
    search = '';
    columns = COLUMNS;
    sortedBy = 'openedAt';
    sortDirection = 'desc';

    arrivals = []; // ids of inbound cases nobody has picked up yet, newest first
    simulating = false;
    live = false;
    liveCount = 0;
    _liveTimer;

    movedTo = {}; // case id -> status, while a kanban move is being saved
    dragId;
    dragOver;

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

    disconnectedCallback() {
        this.stopLive();
    }

    get isLoading() {
        return !this.work && !this.error;
    }
    get greeting() {
        const h = new Date().getHours();
        const part = h < 12 ? 'Good morning' : h < 18 ? 'Good afternoon' : 'Good evening';
        return this.work && this.work.firstName ? `${part}, ${this.work.firstName}` : part;
    }
    get actions() {
        return ACTIONS;
    }
    get statuses() {
        return (this.work && this.work.statuses) || [];
    }

    get cases() {
        const cases = this.work ? this.work.cases : [];
        return cases.map((c) => {
            const moved = this.statuses.find((s) => s.value === this.movedTo[c.id]);
            return moved ? { ...c, status: moved.value, isClosed: moved.isClosed } : c;
        });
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

    // ---------- layout and filters ----------
    get layoutButtons() {
        return LAYOUTS.map((l) => ({ ...l, variant: l.key === this.layout ? 'brand' : 'neutral' }));
    }
    get isCards() {
        return this.layout === 'cards';
    }
    get isList() {
        return this.layout === 'list';
    }
    get isKanban() {
        return this.layout === 'kanban';
    }
    get showOpenFilter() {
        return !this.isKanban;
    }
    get columnsClass() {
        // The list and the board need the full width, so tasks move below them.
        return !this.isCards ? 'columns columns_stacked' : 'columns';
    }

    get viewOptions() {
        return [
            { label: `Open (${this.openCases.length})`, value: 'open' },
            { label: `Completed (${this.cases.length - this.openCases.length})`, value: 'completed' }
        ];
    }

    /** Cases for the current layout: the board shows every status, the others open or completed. */
    get casesInView() {
        if (this.isKanban) {
            return this.cases;
        }
        return this.cases.filter((c) => (this.view === 'open' ? !c.isClosed : c.isClosed));
    }

    get channelButtons() {
        const inView = this.casesInView;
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
        return this.casesInView
            .filter((c) => this.channel === 'All' || c.channel === this.channel)
            .filter((c) => !q || [c.subject, c.contactName, c.caseNumber].some((v) => v && v.toLowerCase().includes(q)))
            .map((c) => ({
                ...c,
                icon: CHANNEL_ICON[c.channel] || 'utility:case',
                priorityClass: PRIORITY_CLASS[c.priority] || 'pill',
                rowClass: this.arrivals.includes(c.id) ? 'case case_new' : 'case',
                when: c.isClosed && c.closedAt ? `Closed ${formatDate(c.closedAt)}` : `Opened ${formatDate(c.openedAt)}`
            }));
    }
    get noCases() {
        return this.work && !this.isKanban && this.visibleCases.length === 0;
    }

    get sortedCases() {
        const field = this.sortedBy;
        const sign = this.sortDirection === 'asc' ? 1 : -1;
        const key = (c) => (field === 'priority' ? PRIORITY_RANK[c.priority] || 0 : c[field] || '');
        return [...this.visibleCases].sort((a, b) => {
            const x = key(a);
            const y = key(b);
            return x === y ? 0 : sign * (x > y ? 1 : -1);
        });
    }

    get board() {
        const cases = this.visibleCases;
        return this.statuses.map((s) => {
            const cards = cases
                .filter((c) => c.status === s.value)
                .map((c) => ({
                    ...c,
                    cardClass: this.arrivals.includes(c.id) ? 'card case_new' : 'card',
                    menuLabel: `Actions for case ${c.caseNumber}`,
                    moves: this.statuses
                        .filter((o) => o.value !== c.status)
                        .map((o) => ({ value: `move:${o.value}`, label: `Move to ${o.label}` }))
                }));
            return {
                ...s,
                cards,
                count: cards.length,
                cls: this.dragOver === s.value ? 'lane lane_over' : 'lane'
            };
        });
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

    handleLayout(event) {
        this.layout = event.currentTarget.dataset.key;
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
    handleSort(event) {
        this.sortedBy = event.detail.fieldName;
        this.sortDirection = event.detail.sortDirection;
    }
    handleRefresh() {
        this.refresh();
    }
    refresh() {
        return refreshApex(this.wiredResult);
    }

    handleOpen(event) {
        event.preventDefault();
        this.openRecord(event.currentTarget.dataset.id);
    }
    openRecord(recordId) {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId, actionName: 'view' }
        });
    }
    handleAllCases() {
        // The standard Cases tab, with Salesforce's own list views and kanban.
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: { objectApiName: 'Case', actionName: 'list' }
        });
    }

    // ---------- call, email, chat ----------
    handleNewEngagement(event) {
        this.engage(event.currentTarget.dataset.channel);
    }
    handleCaseEngagement(event) {
        const { id, channel } = event.currentTarget.dataset;
        this.engage(channel, this.findCase(id));
    }
    handleRowAction(event) {
        const { action, row } = event.detail;
        if (action.name === 'open') {
            this.openRecord(row.id);
        } else if (action.name === 'openDonor') {
            this.openRecord(row.contactId);
        } else {
            this.engage(action.name, this.findCase(row.id));
        }
    }

    findCase(id) {
        return this.cases.find((c) => c.id === id);
    }

    async engage(channel, forCase, inbound = false) {
        const props = { size: 'small', label: channel, channel, inbound };
        if (forCase) {
            this.dismiss(forCase.id);
            Object.assign(props, {
                contactId: forCase.contactId,
                caseId: forCase.id,
                caseNumber: forCase.caseNumber,
                caseSubject: forCase.subject,
                caseStatus: forCase.status,
                message: forCase.description,
                statusOptions: this.statuses.map(({ label, value }) => ({ label, value }))
            });
        }
        const result = await EngageModal.open(props);
        if (!result) {
            return;
        }
        this.toast('Saved to Activity', `${channel} with ${result.donorName} was logged.`, 'success');
        // Tell the standard components showing these records that they changed.
        notifyRecordUpdateAvailable(
            [result.contactId, result.caseId].filter(Boolean).map((recordId) => ({ recordId }))
        );
        await this.refresh();
    }

    // ---------- kanban ----------
    handleDragStart(event) {
        this.dragId = event.currentTarget.dataset.id;
        event.dataTransfer.effectAllowed = 'move';
    }
    handleDragOver(event) {
        event.preventDefault(); // allows the drop
        this.dragOver = event.currentTarget.dataset.status;
    }
    handleDragEnd() {
        this.dragId = undefined;
        this.dragOver = undefined;
    }
    handleDrop(event) {
        event.preventDefault();
        const id = this.dragId;
        const status = event.currentTarget.dataset.status;
        this.handleDragEnd();
        if (id) {
            this.moveCase(id, status);
        }
    }
    handleCardMenu(event) {
        const { id } = event.currentTarget.dataset;
        const action = event.detail.value;
        if (action.startsWith('move:')) {
            this.moveCase(id, action.slice('move:'.length));
        } else {
            this.engage(action, this.findCase(id));
        }
    }

    async moveCase(id, status) {
        if (this.findCase(id).status === status) {
            return;
        }
        this.dismiss(id);
        // Move the card right away; put it back if the save fails.
        this.movedTo = { ...this.movedTo, [id]: status };
        try {
            await updateRecord({ fields: { Id: id, Status: status } });
            await this.refresh();
        } catch (e) {
            this.toast("Couldn't move the case", reduceErrors(e), 'error');
        } finally {
            const { [id]: _done, ...rest } = this.movedTo;
            this.movedTo = rest;
        }
    }

    // ---------- inbound tray ----------
    get inboundItems() {
        return this.arrivals
            .map((id) => this.findCase(id))
            .filter(Boolean)
            .slice(0, TRAY_SIZE)
            .map((c) => ({
                ...c,
                ...INBOUND[c.channel],
                icon: CHANNEL_ICON[c.channel],
                initials: initials(c.contactName),
                cls: `inbound inbound_${c.channel.toLowerCase()}`
            }));
    }
    get hasInbound() {
        return this.inboundItems.length > 0;
    }
    get moreInbound() {
        const more = this.arrivals.length - TRAY_SIZE;
        return more > 0 ? `+${more} more waiting in My cases` : null;
    }
    handleAccept(event) {
        const c = this.findCase(event.currentTarget.dataset.id);
        this.engage(c.channel, c, true);
    }
    handleLater(event) {
        this.dismiss(event.currentTarget.dataset.id);
    }
    dismiss(id) {
        this.arrivals = this.arrivals.filter((a) => a !== id);
    }

    // ---------- demo traffic ----------
    get showSimulator() {
        return !this.hideSimulator;
    }
    get liveLabel() {
        return this.live ? `Stop live traffic (${this.liveCount} of ${TRAFFIC_LIMIT})` : 'Start live traffic';
    }
    get liveIcon() {
        return this.live ? 'utility:stop' : 'utility:play';
    }
    get simulatedCount() {
        return this.cases.filter((c) => c.simulated).length;
    }
    get clearLabel() {
        return `Clear simulated (${this.simulatedCount})`;
    }
    get cannotClear() {
        return this.simulatedCount === 0;
    }

    handleSimulate(event) {
        this.simulate(event.currentTarget.dataset.channel);
    }

    async simulate(channel) {
        if (this.simulating) {
            return false;
        }
        this.simulating = true;
        try {
            const id = await simulateInbound({ channel });
            await this.refresh();
            this.arrivals = [id, ...this.arrivals];
            return true;
        } catch (e) {
            this.stopLive();
            this.toast("Couldn't simulate inbound work", reduceErrors(e), 'error');
            return false;
        } finally {
            this.simulating = false;
        }
    }

    handleLive() {
        if (this.live) {
            this.stopLive();
            return;
        }
        this.live = true;
        this.liveCount = 0;
        this.liveTick();
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this._liveTimer = setInterval(() => this.liveTick(), TRAFFIC_INTERVAL_MS);
    }
    async liveTick() {
        const { channel } = ACTIONS[Math.floor(Math.random() * ACTIONS.length)];
        const arrived = await this.simulate(channel);
        if (arrived && this.live) {
            this.liveCount += 1;
            if (this.liveCount >= TRAFFIC_LIMIT) {
                this.stopLive();
            }
        }
    }
    stopLive() {
        clearInterval(this._liveTimer);
        this.live = false;
    }

    async handleClear() {
        this.stopLive();
        const ok = await LightningConfirm.open({
            label: 'Clear simulated work?',
            message: `This deletes ${this.simulatedCount} simulated cases and the activities logged on them. Your other cases stay.`,
            theme: 'warning'
        });
        if (!ok) {
            return;
        }
        try {
            const count = await clearSimulated();
            this.arrivals = [];
            await this.refresh();
            this.toast('Simulated work cleared', `${count} cases deleted.`, 'success');
        } catch (e) {
            this.toast("Couldn't clear simulated work", reduceErrors(e), 'error');
        }
    }

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}
