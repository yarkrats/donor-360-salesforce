import { LightningElement, api, wire } from 'lwc';
import getGivingSummary from '@salesforce/apex/Donor360Controller.getGivingSummary';
import { formatCurrency, formatCompactCurrency, PALETTE, reduceErrors } from 'c/donor360Utils';

/**
 * Giving by year (click a bar to focus on that year), where the money goes and how they give.
 * Works on a Contact (one donor) or an Account (the whole household).
 * Bars are plain HTML/CSS, so text never stretches when the column is resized.
 */
export default class DonorGivingChart extends LightningElement {
    @api recordId;
    @api title = 'Giving history';

    summary;
    error;
    selectedYear;

    @wire(getGivingSummary, { recordId: '$recordId' })
    wired({ data, error }) {
        if (data) {
            this.summary = data;
            this.error = undefined;
        } else if (error) {
            this.error = reduceErrors(error);
        }
    }

    get isLoading() {
        return !this.summary && !this.error;
    }
    get hasGifts() {
        return this.summary && this.summary.giftCount > 0;
    }
    get isEmpty() {
        return this.summary && this.summary.giftCount === 0;
    }

    get bars() {
        const years = this.summary ? this.summary.byYear : [];
        if (!years.length) {
            return [];
        }
        const max = Math.max(...years.map((y) => y.amount), 1);
        const peak = years.reduce((a, b) => (b.amount > a.amount ? b : a), years[0]);
        return years.map((y, i) => {
            const pct = y.amount > 0 ? Math.max(2, (y.amount / max) * 100) : 0;
            const classes = ['bar'];
            if (y === peak && y.amount > 0) {
                classes.push('bar_peak');
            }
            if (this.selectedYear === y.label) {
                classes.push('bar_selected');
            } else if (this.selectedYear) {
                classes.push('bar_dim');
            }
            return {
                key: y.label,
                year: y.label,
                value: y.amount > 0 ? formatCompactCurrency(y.amount) : '',
                tooltip: `${y.label}: ${formatCurrency(y.amount)}. Click to see this year only.`,
                columnClass: this.selectedYear === y.label ? 'column column_selected' : 'column',
                barClass: classes.join(' '),
                barStyle: `height: ${pct}%; animation-delay: ${i * 50}ms;`,
                pressed: this.selectedYear === y.label ? 'true' : 'false'
            };
        });
    }

    /** Buckets for the selected year, or all time. */
    get detail() {
        if (!this.summary) {
            return { byProgram: [], byMethod: [] };
        }
        if (this.selectedYear) {
            const d = (this.summary.byYearDetail || []).find((x) => x.label === this.selectedYear);
            if (d) {
                return d;
            }
        }
        return this.summary;
    }

    get scopeLabel() {
        return this.selectedYear ? `in ${this.selectedYear}` : 'all time';
    }

    get hasSelection() {
        return !!this.selectedYear;
    }

    get programs() {
        const list = this.detail.byProgram || [];
        const total = list.reduce((sum, p) => sum + p.amount, 0) || 1;
        return list.map((p, i) => {
            const color = p.color || PALETTE[i % PALETTE.length];
            const pct = (p.amount / total) * 100;
            return {
                key: p.label,
                label: p.label,
                amount: formatCompactCurrency(p.amount),
                pct: `${Math.round(pct)}%`,
                segmentStyle: `width: ${pct}%; background: ${color};`,
                dotStyle: `background: ${color};`
            };
        });
    }

    get methods() {
        const list = this.detail.byMethod || [];
        const max = Math.max(...list.map((m) => m.amount), 1);
        return list.map((m) => ({
            key: m.label,
            label: m.label,
            amount: formatCompactCurrency(m.amount),
            barStyle: `width: ${(m.amount / max) * 100}%;`
        }));
    }

    get noDetail() {
        return this.programs.length === 0;
    }

    handleBarClick(event) {
        const year = event.currentTarget.dataset.year;
        this.selectedYear = this.selectedYear === year ? undefined : year;
    }

    handleClear() {
        this.selectedYear = undefined;
    }
}
