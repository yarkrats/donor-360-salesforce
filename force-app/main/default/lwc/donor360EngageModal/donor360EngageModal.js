import { api, wire } from 'lwc';
import LightningModal from 'lightning/modal';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import logEngagement from '@salesforce/apex/Donor360MyWorkController.logEngagement';
import { formatDuration, initials, reduceErrors } from 'c/donor360Utils';

import NAME from '@salesforce/schema/Contact.Name';
import FIRST_NAME from '@salesforce/schema/Contact.FirstName';
import PHONE from '@salesforce/schema/Contact.Phone';
import MOBILE from '@salesforce/schema/Contact.MobilePhone';
import EMAIL from '@salesforce/schema/Contact.Email';
import DO_NOT_CALL from '@salesforce/schema/Contact.DoNotCall';
import EMAIL_OPT_OUT from '@salesforce/schema/Contact.HasOptedOutOfEmail';

const TITLE = { Phone: 'Call', Email: 'Email', Chat: 'Chat' };
const RING_MS = 1500;
const REPLY_MS = 1400;

// The donor's side of the simulated chat, in order. The last line repeats.
const DONOR_REPLIES = ['Thanks for the quick reply!', 'That works for me.', 'Great, thank you so much for your help.'];
const QUICK_REPLIES = [
    'Happy to help! Let me look that up.',
    "I've taken care of that for you.",
    'Anything else today?'
];

/**
 * One modal for all three channels. Calls and chats are simulated and emails are not sent,
 * but saving logs a real activity on the donor (and case) and can move the case's status.
 *
 *   const result = await EngageModal.open({ size: 'small', channel: 'Phone', contactId, ... });
 *   // result is { contactId, caseId } once saved, undefined when cancelled
 */
export default class Donor360EngageModal extends LightningModal {
    @api channel; // Phone | Email | Chat
    @api inbound = false;
    @api contactId; // leave empty to let the agent pick a donor
    @api caseId;
    @api caseNumber;
    @api caseSubject;
    @api message; // what the donor wrote or said
    @api caseStatus;
    @api statusOptions = [];

    donorId;
    contact;
    subject = '';
    body = '';
    nextStatus;
    saving = false;
    error;

    callState = 'ready'; // ready | ringing | active | ended
    seconds = 0;

    messages = [];
    draft = '';
    donorTyping = false;
    repliesSent = 0;

    _ticker;
    _timeout;
    _scrollChat = false;

    connectedCallback() {
        this.donorId = this.contactId;
        const hasWorking = this.statusOptions.some((o) => o.value === 'Working');
        this.nextStatus = this.caseStatus === 'New' && hasWorking ? 'Working' : this.caseStatus;
        this.subject = this.caseSubject || '';
        if (this.isEmail && this.caseSubject) {
            this.subject = `Re: ${this.caseSubject}`;
        }
        if (this.isChat && this.opener) {
            this.addMessage('donor', this.opener);
        }
        if (this.isPhone && this.inbound) {
            this.connectCall();
        }
    }

    disconnectedCallback() {
        this.stopTimers();
    }

    renderedCallback() {
        if (this._scrollChat) {
            this._scrollChat = false;
            const log = this.template.querySelector('.chat-log');
            if (log) {
                log.scrollTop = log.scrollHeight;
            }
        }
    }

    @wire(getRecord, {
        recordId: '$donorId',
        fields: [NAME],
        optionalFields: [FIRST_NAME, PHONE, MOBILE, EMAIL, DO_NOT_CALL, EMAIL_OPT_OUT]
    })
    wiredContact({ data, error }) {
        if (data) {
            this.contact = data;
            this.error = undefined;
            if (this.isEmail && !this.body) {
                const name = getFieldValue(data, FIRST_NAME) || getFieldValue(data, NAME);
                this.body = `Hi ${name},\n\n`;
            }
        } else if (error) {
            this.contact = undefined;
            this.error = reduceErrors(error);
        }
    }

    // ---------- what to show ----------
    get isPhone() {
        return this.channel === 'Phone';
    }
    get isEmail() {
        return this.channel === 'Email';
    }
    get isChat() {
        return this.channel === 'Chat';
    }
    get title() {
        return this.donorName
            ? `${TITLE[this.channel]}: ${this.donorName}`
            : `New ${TITLE[this.channel].toLowerCase()}`;
    }
    get opener() {
        return this.message || this.caseSubject;
    }
    get needsDonor() {
        return !this.contactId;
    }
    get hasDonor() {
        return !!this.contact;
    }
    get donorName() {
        return this.contact ? getFieldValue(this.contact, NAME) : '';
    }
    get donorInitials() {
        return initials(this.donorName);
    }
    get phone() {
        return this.contact ? getFieldValue(this.contact, MOBILE) || getFieldValue(this.contact, PHONE) : null;
    }
    get email() {
        return this.contact ? getFieldValue(this.contact, EMAIL) : null;
    }
    get address() {
        if (this.isChat) {
            return 'Web chat';
        }
        return this.isPhone ? this.phone || 'No phone number' : this.email || 'No email address';
    }
    get caseLine() {
        return this.caseId ? `Case ${this.caseNumber}: ${this.caseSubject}` : null;
    }
    get warning() {
        if (!this.contact) {
            return null;
        }
        if (this.isEmail && !this.email) {
            return `${this.donorName} has no email address, so this can't be sent.`;
        }
        if (this.inbound) {
            return null;
        }
        if (this.isPhone && !this.phone) {
            return `${this.donorName} has no phone number to call.`;
        }
        if (this.isPhone && getFieldValue(this.contact, DO_NOT_CALL)) {
            return `${this.donorName} asked not to be called.`;
        }
        if (this.isEmail && getFieldValue(this.contact, EMAIL_OPT_OUT)) {
            return `${this.donorName} opted out of email.`;
        }
        return null;
    }

    // ---------- phone ----------
    get isReady() {
        return this.callState === 'ready';
    }
    get isRinging() {
        return this.callState === 'ringing';
    }
    get isActive() {
        return this.callState === 'active';
    }
    get isEnded() {
        return this.callState === 'ended';
    }
    get inProgress() {
        return this.isRinging || this.isActive;
    }
    get cannotCall() {
        return !this.phone;
    }
    get duration() {
        return formatDuration(this.seconds);
    }
    get callLabel() {
        return { ready: 'Ready to call', ringing: 'Ringing…', active: 'Connected', ended: 'Call ended' }[
            this.callState
        ];
    }
    get avatarClass() {
        return this.isPhone && this.inProgress ? `avatar avatar_${this.callState}` : 'avatar';
    }

    handleCall() {
        this.callState = 'ringing';
        this.disableClose = true;
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this._timeout = setTimeout(() => this.connectCall(), RING_MS);
    }

    connectCall() {
        this.callState = 'active';
        this.disableClose = true;
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this._ticker = setInterval(() => {
            this.seconds += 1;
        }, 1000);
    }

    handleEndCall() {
        this.stopTimers();
        this.callState = 'ended';
        this.disableClose = false;
    }

    stopTimers() {
        clearInterval(this._ticker);
        clearTimeout(this._timeout);
    }

    // ---------- chat ----------
    get quickReplies() {
        return QUICK_REPLIES;
    }
    get cannotChat() {
        return !this.hasDonor;
    }
    get noMessages() {
        return this.messages.length === 0;
    }

    addMessage(from, text) {
        this.messages = [
            ...this.messages,
            { key: this.messages.length, text, from, cls: from === 'agent' ? 'bubble bubble_agent' : 'bubble' }
        ];
        this._scrollChat = true;
    }

    handleDraft(event) {
        this.draft = event.target.value;
    }
    handleDraftKey(event) {
        if (event.key === 'Enter') {
            this.send(this.draft);
        }
    }
    handleSend() {
        this.send(this.draft);
    }
    handleQuickReply(event) {
        this.send(event.currentTarget.dataset.text);
    }

    send(text) {
        if (this.cannotChat || !(text || '').trim()) {
            return;
        }
        this.addMessage('agent', text.trim());
        this.draft = '';
        this.donorTyping = true;
        clearTimeout(this._timeout);
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this._timeout = setTimeout(() => {
            this.donorTyping = false;
            this.addMessage('donor', DONOR_REPLIES[Math.min(this.repliesSent, DONOR_REPLIES.length - 1)]);
            this.repliesSent += 1;
        }, REPLY_MS);
    }

    // ---------- form ----------
    handleDonor(event) {
        this.donorId = event.detail.recordId;
        if (!this.donorId) {
            this.contact = undefined;
        }
    }
    handleSubject(event) {
        this.subject = event.target.value;
    }
    handleBody(event) {
        this.body = event.target.value;
    }
    handleStatus(event) {
        this.nextStatus = event.detail.value;
    }

    get saveLabel() {
        return { Phone: 'Log call', Email: 'Send email', Chat: 'End and log chat' }[this.channel];
    }
    get saveDisabled() {
        if (this.saving || !this.hasDonor) {
            return true;
        }
        if (this.isPhone) {
            return !this.isEnded;
        }
        if (this.isEmail) {
            return !this.email || !this.subject.trim() || !this.body.trim();
        }
        return !this.messages.some((m) => m.from === 'agent');
    }
    get cancelDisabled() {
        return this.saving || (this.isPhone && this.inProgress);
    }

    get transcript() {
        return this.messages.map((m) => `${m.from === 'agent' ? 'Agent' : this.donorName}: ${m.text}`).join('\n');
    }

    handleCancel() {
        this.close();
    }

    async handleSave() {
        this.stopTimers();
        this.saving = true;
        this.error = undefined;
        this.disableClose = true;
        try {
            await logEngagement({
                engagement: {
                    contactId: this.donorId,
                    caseId: this.caseId,
                    channel: this.channel,
                    inbound: this.inbound,
                    subject: this.subject,
                    body: this.isChat ? this.transcript : this.body,
                    durationSeconds: this.isPhone ? this.seconds : null,
                    caseStatus: this.caseId ? this.nextStatus : null
                }
            });
            // A modal can't be closed while disableClose is true.
            this.disableClose = false;
            this.close({ contactId: this.donorId, caseId: this.caseId, donorName: this.donorName });
        } catch (e) {
            this.error = reduceErrors(e);
            this.disableClose = false;
        } finally {
            this.saving = false;
        }
    }
}
