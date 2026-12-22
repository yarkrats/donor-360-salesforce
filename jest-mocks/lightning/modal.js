// Jest stub for lightning/modal. The one in sfdx-lwc-jest has no close(), so tests
// can't see what a modal returned; here they read it from closeCalls.
import { LightningElement, api } from 'lwc';

export const closeCalls = [];

export default class LightningModal extends LightningElement {
    @api label;
    @api size;
    @api description;
    @api disableClose = false;

    close(result) {
        closeCalls.push(result);
    }
}
