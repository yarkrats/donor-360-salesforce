import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { createRecord, notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { EnclosingUtilityId, updateUtility } from 'lightning/platformUtilityBarApi';
import getCallQueue from '@salesforce/apex/Donor360PanelsController.getCallQueue';
import { initials, reduceErrors } from 'c/donor360Utils';

const IDLE = 'idle';
const RINGING = 'ringing';
const ACTIVE = 'active';
const WRAP_UP = 'wrapup';

const CHANNEL_ICON = { call: 'utility:call', chat: 'utility:chat', email: 'utility:email' };

export function formatDuration(totalSeconds) {
    const s = Math.max(0, Math.floor(totalSeconds || 0));
    return `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`;
}

export default class Donor360Softphone extends NavigationMixin(LightningElement) {
    @api pinnedContactId;
    @api queueSize = 3;

    state = IDLE;
    queue = [];
    caller;
    seconds = 0;
    notes = '';
    saving = false;
    error;

    _timer;

    @wire(EnclosingUtilityId) utilityId;

    @wire(getCallQueue, { pinnedContactId: '$pinnedContactId', queueSize: '$queueSize' })
    wiredQueue({ data, error }) {
        if (data) {
            this.queue = data;
            this.error = undefined;
        } else if (error) {
            this.queue = [];
            this.error = error;
        }
    }

    disconnectedCallback() {
        this.stopTimer();
    }

    // ---------- view state ----------
    get isIdle() {
        return this.state === IDLE;
    }
    get isRinging() {
        return this.state === RINGING;
    }
    get isActive() {
        return this.state === ACTIVE;
    }
    get isWrapUp() {
        return this.state === WRAP_UP;
    }
    get duration() {
        return formatDuration(this.seconds);
    }
    get callerInitials() {
        return this.caller ? initials(this.caller.name) : '';
    }
    get hasQueue() {
        return this.queue.length > 0;
    }
    get noQueue() {
        return !this.error && this.queue.length === 0;
    }
    get queueRows() {
        return this.queue.map((q, i) => ({
            ...q,
            key: q.contactId,
            icon: CHANNEL_ICON[q.channel] || 'utility:call',
            wait: i === 0 ? 'now' : `${i * 3}m`
        }));
    }
    get queueCount() {
        return this.queue.length;
    }
    get errorMessage() {
        return reduceErrors(this.error);
    }
    get saveDisabled() {
        return this.saving;
    }

    // ---------- actions ----------
    handleSimulate() {
        if (!this.hasQueue) {
            return;
        }
        this.ring(this.queue[0]);
    }

    handleAcceptFromQueue(event) {
        const caller = this.queue.find((q) => q.contactId === event.currentTarget.dataset.id);
        if (caller) {
            this.caller = caller;
            this.handleAnswer();
        }
    }

    ring(caller) {
        this.caller = caller;
        this.state = RINGING;
        this.setUtility({ label: `Incoming: ${caller.name}`, icon: 'call', iconVariant: 'warning', highlighted: true });
    }

    handleDecline() {
        this.reset();
    }

    handleAnswer() {
        this.state = ACTIVE;
        this.seconds = 0;
        this.notes = '';
        this.startTimer();
        this.setUtility({ label: `On call 00:00`, icon: 'call', iconVariant: 'success', highlighted: true });
        // Screen pop: open the caller's Donor 360 page.
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: this.caller.contactId, objectApiName: 'Contact', actionName: 'view' }
        });
    }

    handleEnd() {
        this.stopTimer();
        this.state = WRAP_UP;
        this.setUtility({ label: `Wrap-up ${this.duration}`, icon: 'edit', iconVariant: undefined, highlighted: true });
    }

    handleNotes(event) {
        this.notes = event.target.value;
    }

    async handleSave() {
        this.saving = true;
        const contactId = this.caller.contactId;
        try {
            await createRecord({
                apiName: 'Task',
                fields: {
                    WhoId: contactId,
                    Subject: `Call: ${this.caller.reason}`,
                    Description: this.notes,
                    Status: 'Completed',
                    TaskSubtype: 'Call',
                    CallType: 'Inbound',
                    CallDurationInSeconds: this.seconds,
                    ActivityDate: new Date().toISOString().slice(0, 10)
                }
            });
            // Tell every component showing this contact that it changed.
            await notifyRecordUpdateAvailable([{ recordId: contactId }]);
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Call logged',
                    message: `${formatDuration(this.seconds)} call with ${this.caller.name} saved to Activity.`,
                    variant: 'success'
                })
            );
            this.reset();
        } catch (e) {
            this.dispatchEvent(
                new ShowToastEvent({ title: "Couldn't log the call", message: reduceErrors(e), variant: 'error' })
            );
        } finally {
            this.saving = false;
        }
    }

    handleDiscard() {
        this.reset();
    }

    // ---------- helpers ----------
    reset() {
        this.stopTimer();
        this.state = IDLE;
        this.caller = undefined;
        this.seconds = 0;
        this.notes = '';
        this.setUtility({ label: 'Phone', icon: 'call', iconVariant: undefined, highlighted: false });
    }

    startTimer() {
        this.stopTimer();
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this._timer = setInterval(() => {
            this.seconds += 1;
            this.setUtility({
                label: `On call ${this.duration}`,
                icon: 'call',
                iconVariant: 'success',
                highlighted: true
            });
        }, 1000);
    }

    stopTimer() {
        if (this._timer) {
            clearInterval(this._timer);
            this._timer = undefined;
        }
    }

    setUtility(attrs) {
        // Only works inside the utility bar; ignored when previewed elsewhere.
        if (!this.utilityId) {
            return;
        }
        updateUtility(this.utilityId, attrs).catch(() => {});
    }
}
