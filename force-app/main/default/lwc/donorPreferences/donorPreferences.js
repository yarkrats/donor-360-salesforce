import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { RefreshEvent } from 'lightning/refresh';
import { getPicklistValues } from 'lightning/uiObjectInfoApi';
import { updateRecord, notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import LightningConfirm from 'lightning/confirm';
import { refreshApex } from '@salesforce/apex';
import getPreferences from '@salesforce/apex/Donor360PreferencesController.getPreferences';
import savePoint from '@salesforce/apex/Donor360PreferencesController.savePoint';
import deletePoint from '@salesforce/apex/Donor360PreferencesController.deletePoint';
import { formatDate, initials, reduceErrors } from 'c/donor360Utils';

import CHANNEL from '@salesforce/schema/Contact.Preferred_Channel__c';
import DO_NOT_CALL from '@salesforce/schema/Contact.DoNotCall';
import EMAIL_OPT_OUT from '@salesforce/schema/Contact.HasOptedOutOfEmail';
import DO_NOT_MAIL from '@salesforce/schema/Contact.Do_Not_Mail__c';
import MAIL_STATUS from '@salesforce/schema/Account.Direct_Mail_Status__c';
import MAIL_FREQUENCY from '@salesforce/schema/Account.Mail_Frequency__c';
import STATUS from '@salesforce/schema/Contact_Point__c.Status__c';
import LABEL from '@salesforce/schema/Contact_Point__c.Label__c';
import BEST_TIME from '@salesforce/schema/Contact_Point__c.Best_Time__c';

// The record type id Salesforce uses when an object has no record types.
const MASTER_RECORD_TYPE = '012000000000000AAA';

const STATUS_CLASS = {
    Active: 'pill pill_ok',
    Unverified: 'pill pill_warn',
    'Opted Out': 'pill pill_off',
    Invalid: 'pill pill_invalid'
};
const USES = {
    Phone: ['Calls', 'Texts'],
    Email: ['Appeals', 'Newsletters', 'Events', 'Receipts']
};
const toOptions = (data) => data.values.map(({ label, value }) => ({ label, value }));

/**
 * Preferences editor for one person (Contact page) or a household and everyone in it (Account page).
 * Person-level switches are standard fields saved with Lightning Data Service.
 * Each phone and email is a Contact_Point__c, saved with Apex so the standard fields stay in step.
 */
export default class DonorPreferences extends NavigationMixin(LightningElement) {
    @api recordId;

    owners;
    error;
    isSaving = false;
    /** The phone or email being added or edited: { ownerId, key, type, value, ... } */
    draft;
    wiredResult;

    channelOptions = [];
    mailStatusOptions = [];
    mailFrequencyOptions = [];
    statusOptions = [];
    labelOptions = [];
    bestTimeOptions = [];

    @wire(getPreferences, { recordId: '$recordId' })
    wiredPreferences(result) {
        this.wiredResult = result;
        if (result.data) {
            this.owners = result.data;
            this.error = undefined;
        } else if (result.error) {
            this.error = reduceErrors(result.error);
        }
    }

    // Choices come from the org, so an admin can add a status or label without a code change.
    @wire(getPicklistValues, { recordTypeId: MASTER_RECORD_TYPE, fieldApiName: CHANNEL })
    wiredChannels({ data }) {
        this.channelOptions = data ? [{ label: 'No preference', value: '' }, ...toOptions(data)] : [];
    }
    @wire(getPicklistValues, { recordTypeId: MASTER_RECORD_TYPE, fieldApiName: MAIL_STATUS })
    wiredMailStatuses({ data }) {
        this.mailStatusOptions = data ? toOptions(data) : [];
    }
    @wire(getPicklistValues, { recordTypeId: MASTER_RECORD_TYPE, fieldApiName: MAIL_FREQUENCY })
    wiredMailFrequencies({ data }) {
        this.mailFrequencyOptions = data ? toOptions(data) : [];
    }
    @wire(getPicklistValues, { recordTypeId: MASTER_RECORD_TYPE, fieldApiName: STATUS })
    wiredStatuses({ data }) {
        this.statusOptions = data ? toOptions(data) : [];
    }
    @wire(getPicklistValues, { recordTypeId: MASTER_RECORD_TYPE, fieldApiName: LABEL })
    wiredLabels({ data }) {
        this.labelOptions = data ? toOptions(data) : [];
    }
    @wire(getPicklistValues, { recordTypeId: MASTER_RECORD_TYPE, fieldApiName: BEST_TIME })
    wiredBestTimes({ data }) {
        this.bestTimeOptions = data ? toOptions(data) : [];
    }

    // ------------------------------------------------------------------
    // View model
    // ------------------------------------------------------------------

    get isLoading() {
        return !this.owners && !this.error;
    }
    get showSpinner() {
        return this.isLoading || this.isSaving;
    }
    get groups() {
        const onHouseholdPage = (this.owners || []).some((o) => o.isHousehold);
        return (this.owners || []).map((o) => ({
            ...o,
            showName: onHouseholdPage,
            initials: initials(o.name),
            avatarClass: o.isHousehold ? 'avatar avatar_household' : 'avatar',
            subtitle: o.isHousehold ? 'Shared by the household' : '',
            channel: o.preferredChannel || '',
            mailStatusValue: o.mailStatus || 'Active',
            phoneAllowed: !o.doNotCall,
            emailAllowed: !o.emailOptOut,
            mailAllowed: !o.doNotMail,
            sections: [
                this.section(
                    o,
                    'Phone',
                    'Phone numbers',
                    o.doNotCall ? 'Do Not Call is on, so none of these can be used.' : null
                ),
                this.section(
                    o,
                    'Email',
                    'Email addresses',
                    o.emailOptOut ? 'Opted out of all email, so none of these can be used.' : null
                )
            ]
        }));
    }

    section(owner, type, title, blockedReason) {
        const points = owner.points.filter((p) => p.type === type);
        const isMine = this.draft && this.draft.ownerId === owner.id && this.draft.type === type;
        return {
            key: `${owner.id}-${type}`,
            ownerId: owner.id,
            type,
            title,
            blockedReason,
            isPhone: type === 'Phone',
            addLabel: type === 'Phone' ? 'Add phone' : 'Add email',
            addTitle: `${type === 'Phone' ? 'Add a phone' : 'Add an email'} for ${owner.name}`,
            emptyText: type === 'Phone' ? 'No phone numbers yet.' : 'No email addresses yet.',
            isEmpty: points.length === 0 && !isMine,
            isAdding: isMine && !this.draft.key,
            points: points.map((p) => this.pointRow(owner, p, blockedReason))
        };
    }

    pointRow(owner, p, blockedReason) {
        const usable = !blockedReason && p.status !== 'Opted Out' && p.status !== 'Invalid';
        return {
            ...p,
            ownerId: owner.id,
            isPhone: p.type === 'Phone',
            isEditing: !!this.draft && this.draft.ownerId === owner.id && this.draft.key === p.key,
            rowClass: usable ? 'point' : 'point point_unusable',
            statusClass: STATUS_CLASS[p.status] || 'pill',
            uses: USES[p.type].map((use) => {
                const on = p.okFor.includes(use);
                return {
                    use,
                    cls: on ? 'use use_on' : 'use',
                    text: `${use}: ${on ? 'yes' : 'no'}`,
                    mark: on ? '✓' : '✕'
                };
            }),
            meta: [p.label, p.bestTime, p.statusChanged ? `status set ${formatDate(p.statusChanged)}` : null]
                .filter(Boolean)
                .join(' · '),
            menuLabel: `More actions for ${p.value}`,
            editLabel: `Edit ${p.value}`,
            canMakePrimary: !p.isPrimary,
            statusActions: this.statusOptions
                .filter((s) => s.value !== p.status)
                .map((s) => ({ value: `status:${s.value}`, label: `Mark ${s.label}` }))
        };
    }

    // ------------------------------------------------------------------
    // Person and household switches (standard fields)
    // ------------------------------------------------------------------

    handleChannel(event) {
        this.saveFields(event, { [CHANNEL.fieldApiName]: event.detail.value || null });
    }
    // The switches read "OK to ...", while the fields store the opposite.
    handlePhoneAllowed(event) {
        this.saveFields(event, { [DO_NOT_CALL.fieldApiName]: !event.detail.checked });
    }
    handleEmailAllowed(event) {
        this.saveFields(event, { [EMAIL_OPT_OUT.fieldApiName]: !event.detail.checked });
    }
    handleMailAllowed(event) {
        this.saveFields(event, { [DO_NOT_MAIL.fieldApiName]: !event.detail.checked });
    }
    handleMailStatus(event) {
        this.saveFields(event, { [MAIL_STATUS.fieldApiName]: event.detail.value });
    }
    handleMailFrequency(event) {
        this.saveFields(event, { [MAIL_FREQUENCY.fieldApiName]: event.detail.value });
    }

    async saveFields(event, fields) {
        const input = event.target;
        const ownerId = input.dataset.owner;
        const action = () => updateRecord({ fields: { Id: ownerId, ...fields } });
        const saved = await this.save(ownerId, action, 'Preference saved');
        if (!saved) {
            // The control already moved, so put it back to what is really stored.
            const stored = this.groups.find((g) => g.id === ownerId)[input.dataset.stored];
            if (input.type === 'toggle') {
                input.checked = stored;
            } else {
                input.value = stored;
            }
        }
    }

    // ------------------------------------------------------------------
    // Phones and emails
    // ------------------------------------------------------------------

    findPoint(ownerId, key) {
        return this.owners.find((o) => o.id === ownerId).points.find((p) => p.key === key);
    }

    handleAdd(event) {
        const { owner, type } = event.target.dataset;
        const isPhone = type === 'Phone';
        this.draft = {
            ownerId: owner,
            type,
            value: '',
            label: isPhone ? 'Mobile' : 'Personal',
            status: 'Active',
            okFor: isPhone ? ['Calls'] : [...USES.Email],
            bestTime: null,
            note: '',
            isPrimary: false
        };
    }

    handleEdit(event) {
        const { owner, key } = event.target.dataset;
        this.draft = { ...this.findPoint(owner, key), ownerId: owner };
    }

    handleCancel() {
        this.draft = undefined;
    }

    async handleSave(event) {
        const point = event.detail;
        const saved = await this.savePointFor(this.draft.ownerId, point, `${point.value} saved`);
        if (saved) {
            this.draft = undefined;
        }
    }

    async handleMenu(event) {
        const { owner, key } = event.target.dataset;
        const action = event.detail.value;
        const point = this.findPoint(owner, key);
        if (action === 'delete') {
            await this.remove(owner, point);
        } else if (action === 'primary') {
            await this.savePointFor(owner, { ...point, isPrimary: true }, `${point.value} is now primary`);
        } else if (action.startsWith('status:')) {
            const status = action.slice('status:'.length);
            await this.savePointFor(owner, { ...point, status }, `${point.value} marked ${status}`);
        }
    }

    async remove(ownerId, point) {
        const confirmed = await LightningConfirm.open({
            label: `Remove ${point.value}?`,
            message:
                'This also deletes its preferences. To keep a record that it should not be used, mark it Opted Out or Invalid instead.',
            theme: 'warning'
        });
        if (confirmed) {
            await this.save(ownerId, () => deletePoint({ ownerId, key: point.key }), `${point.value} removed`);
        }
    }

    savePointFor(ownerId, point, message) {
        const { key, type, value, label, status, isPrimary, okFor, bestTime, note } = point;
        const input = { key, type, value, label, status, isPrimary, okFor, bestTime, note };
        return this.save(ownerId, () => savePoint({ ownerId, input }), message);
    }

    /** Run one save, then refresh this component, the cached record and the rest of the page. */
    async save(ownerId, action, message) {
        this.isSaving = true;
        let saved = false;
        try {
            await action();
            saved = true;
            this.dispatchEvent(new ShowToastEvent({ title: message, variant: 'success' }));
            await notifyRecordUpdateAvailable([{ recordId: ownerId }]);
            this.dispatchEvent(new RefreshEvent());
        } catch (error) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: saved ? 'Saved, but the page could not refresh' : 'Not saved',
                    message: reduceErrors(error),
                    variant: saved ? 'warning' : 'error'
                })
            );
        }
        try {
            await refreshApex(this.wiredResult);
        } finally {
            this.isSaving = false;
        }
        return saved;
    }

    handleOpen(event) {
        event.preventDefault();
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: event.currentTarget.dataset.id, actionName: 'view' }
        });
    }
}
