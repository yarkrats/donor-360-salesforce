import { LightningElement, api } from 'lwc';

const USES = {
    Phone: ['Calls', 'Texts'],
    Email: ['Appeals', 'Newsletters', 'Events', 'Receipts']
};

/** Form for one phone or email. Fires "save" with the edited values, or "cancel". */
export default class DonorPreferenceForm extends LightningElement {
    @api statusOptions = [];
    @api labelOptions = [];
    @api bestTimeOptions = [];

    draft = {};
    wasPrimary = false;

    @api
    get point() {
        return this.draft;
    }
    set point(value) {
        this.draft = { ...value };
        this.wasPrimary = !!value.isPrimary;
    }

    get isPhone() {
        return this.draft.type === 'Phone';
    }
    get inputType() {
        return this.isPhone ? 'tel' : 'email';
    }
    get inputLabel() {
        return this.isPhone ? 'Phone number' : 'Email address';
    }
    get useOptions() {
        return USES[this.draft.type].map((use) => ({ label: use, value: use }));
    }
    get primaryLabel() {
        return this.isPhone ? 'Primary phone' : 'Primary email';
    }
    get primaryHelp() {
        return this.wasPrimary ? 'To change the primary, mark another one as primary.' : undefined;
    }

    handleChange(event) {
        const { field } = event.target.dataset;
        const value = field === 'isPrimary' ? event.detail.checked : event.detail.value;
        this.draft = { ...this.draft, [field]: value };
    }

    handleSave() {
        const inputs = [...this.template.querySelectorAll('[data-field]')];
        // Check every input, so all the problems show at once.
        const invalid = inputs.filter((input) => !input.reportValidity());
        if (invalid.length === 0) {
            this.dispatchEvent(new CustomEvent('save', { detail: { ...this.draft } }));
        }
    }

    handleCancel() {
        this.dispatchEvent(new CustomEvent('cancel'));
    }
}
