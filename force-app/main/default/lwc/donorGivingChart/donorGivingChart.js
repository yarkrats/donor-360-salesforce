import { LightningElement, api, wire } from 'lwc';
import getGivingSummary from '@salesforce/apex/Donor360Controller.getGivingSummary';
import { formatCurrency, formatCompactCurrency, PALETTE, reduceErrors } from 'c/donor360Utils';

// Chart geometry (SVG user units; the SVG scales to its container).
const WIDTH = 560;
const HEIGHT = 220;
const PAD_TOP = 24;
const PAD_BOTTOM = 28;
const BAR_GAP = 14;

export default class DonorGivingChart extends LightningElement {
    @api recordId;
    @api title = 'Giving history';

    summary;
    error;
    viewBox = `0 0 ${WIDTH} ${HEIGHT}`;

    @wire(getGivingSummary, { contactId: '$recordId' })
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
        const slot = WIDTH / years.length;
        const barWidth = slot - BAR_GAP;
        const plotHeight = HEIGHT - PAD_TOP - PAD_BOTTOM;
        const peak = years.reduce((a, b) => (b.amount > a.amount ? b : a), years[0]);
        return years.map((y, i) => {
            const h = Math.max(y.amount > 0 ? 3 : 0, (y.amount / max) * plotHeight);
            const x = i * slot + BAR_GAP / 2;
            const top = HEIGHT - PAD_BOTTOM - h;
            return {
                key: y.label,
                x,
                y: top,
                width: barWidth,
                height: h,
                cx: x + barWidth / 2,
                labelY: HEIGHT - 8,
                valueY: Math.max(top - 6, 12),
                year: y.label,
                value: y.amount > 0 ? formatCompactCurrency(y.amount) : '',
                tooltip: `${y.label}: ${formatCurrency(y.amount)}`,
                cls: y === peak && y.amount > 0 ? 'bar bar_peak' : 'bar',
                style: `animation-delay: ${i * 60}ms`
            };
        });
    }

    get programs() {
        if (!this.summary) {
            return [];
        }
        const total = this.summary.byProgram.reduce((sum, p) => sum + p.amount, 0) || 1;
        return this.summary.byProgram.map((p, i) => {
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
        if (!this.summary) {
            return [];
        }
        const max = Math.max(...this.summary.byMethod.map((m) => m.amount), 1);
        return this.summary.byMethod.map((m) => ({
            key: m.label,
            label: m.label,
            amount: formatCompactCurrency(m.amount),
            barStyle: `width: ${(m.amount / max) * 100}%;`
        }));
    }
}
