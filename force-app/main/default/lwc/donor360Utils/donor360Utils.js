// Shared helpers for the Donor 360 components.

const CURRENCY = new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 0 });
const COMPACT = new Intl.NumberFormat('en-US', { notation: 'compact', maximumFractionDigits: 1 });
const DATE = new Intl.DateTimeFormat('en-US', { month: 'short', day: 'numeric', year: 'numeric' });

export function formatCurrency(value) {
    return value === null || value === undefined ? '—' : CURRENCY.format(value);
}

export function formatCompactCurrency(value) {
    return value === null || value === undefined ? '—' : '$' + COMPACT.format(value);
}

export function formatDate(value) {
    if (!value) {
        return '';
    }
    // Apex Date comes through as "YYYY-MM-DD"; parse it as a local date, not UTC.
    const d = typeof value === 'string' && value.length === 10 ? new Date(value + 'T00:00:00') : new Date(value);
    return DATE.format(d);
}

/** 75 -> "01:15" */
export function formatDuration(totalSeconds) {
    const s = Math.max(0, Math.floor(totalSeconds || 0));
    return `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`;
}

export function initials(name) {
    return (name || '')
        .split(' ')
        .filter((part) => part && !part.endsWith('.'))
        .slice(0, 2)
        .map((part) => part[0].toUpperCase())
        .join('');
}

// Brand-neutral fallback palette (SLDS-friendly) for charts without a configured color.
export const PALETTE = ['#0176D3', '#9050E9', '#06A59A', '#FE9339', '#5867E8', '#BA0517', '#2E844A'];

export function reduceErrors(error) {
    if (!error) {
        return '';
    }
    if (Array.isArray(error.body)) {
        return error.body.map((e) => e.message).join(', ');
    }
    return (error.body && error.body.message) || error.message || 'Unknown error';
}
