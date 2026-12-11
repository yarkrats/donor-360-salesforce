import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getRelationshipGraph from '@salesforce/apex/Donor360Controller.getRelationshipGraph';
import { initials, reduceErrors } from 'c/donor360Utils';

const SIZE = 520;
const CENTER = SIZE / 2;
const ORBIT = 180;

const STYLE = {
    donor: { r: 42, cls: 'node node_donor' },
    household: { r: 30, cls: 'node node_household' },
    person: { r: 28, cls: 'node node_person' },
    organization: { r: 28, cls: 'node node_org' }
};

/**
 * Lays the donor out in the middle and everyone else on a circle around them,
 * household first, then people, then organizations, so related things sit together.
 */
function spread(count, y) {
    // Wide enough that a long label centred on the outer nodes stays inside the SVG.
    const margin = 100;
    const step = count > 1 ? (SIZE - 2 * margin) / (count - 1) : 0;
    return Array.from({ length: count }, (_, i) => ({ x: count > 1 ? margin + i * step : CENTER, y }));
}

/**
 * Household view (no donor in the middle): household on top, members in a row
 * below it, and the organizations they're connected to in a row below that.
 */
function treeLayout(graph) {
    const positions = new Map();
    const household = graph.nodes.find((n) => n.type === 'household');
    const people = graph.nodes.filter((n) => n.type === 'person');
    const orgs = graph.nodes.filter((n) => n.type === 'organization');
    positions.set(household.id, { x: CENTER, y: 70 });
    spread(people.length, 250).forEach((p, i) => positions.set(people[i].id, p));
    // Organisation names are long, so stagger the row: neighbours sit at different heights
    // and their labels can't run into each other.
    spread(orgs.length, 450).forEach((p, i) => positions.set(orgs[i].id, { x: p.x, y: i % 2 ? 380 : 450 }));
    return positions;
}

function layout(graph) {
    if (!graph.nodes.some((n) => n.type === 'donor') && graph.nodes.some((n) => n.type === 'household')) {
        return treeLayout(graph);
    }
    const order = { household: 0, person: 1, organization: 2 };
    const center = graph.nodes.find((n) => n.type === 'donor') || graph.nodes[0];
    const others = graph.nodes.filter((n) => n !== center).sort((a, b) => order[a.type] - order[b.type]);
    const positions = new Map();
    positions.set(center.id, { x: CENTER, y: CENTER });
    others.forEach((n, i) => {
        const angle = -Math.PI / 2 + (2 * Math.PI * i) / Math.max(others.length, 1);
        positions.set(n.id, { x: CENTER + ORBIT * Math.cos(angle), y: CENTER + ORBIT * Math.sin(angle) });
    });
    return positions;
}

export default class DonorRelationshipGraph extends NavigationMixin(LightningElement) {
    @api recordId;
    @api title = 'Relationships';

    graph;
    error;
    hoveredId;
    viewBox = `0 0 ${SIZE} ${SIZE}`;

    @wire(getRelationshipGraph, { recordId: '$recordId' })
    wired({ data, error }) {
        if (data) {
            this.graph = data;
            this.error = undefined;
        } else if (error) {
            this.error = reduceErrors(error);
        }
    }

    get isLoading() {
        return !this.graph && !this.error;
    }
    get hasGraph() {
        return !!this.graph;
    }
    get isAlone() {
        return this.graph && this.graph.nodes.length <= 1;
    }

    get positions() {
        return this.graph ? layout(this.graph) : new Map();
    }

    get nodes() {
        if (!this.graph) {
            return [];
        }
        const pos = this.positions;
        return this.graph.nodes.map((n, i) => {
            const p = pos.get(n.id);
            const style = STYLE[n.type] || STYLE.person;
            const dim = this.hoveredId && !this.isConnected(n.id);
            return {
                key: n.id,
                id: n.id,
                transform: `translate(${p.x}, ${p.y})`,
                r: style.r,
                cls: style.cls + (dim ? ' dim' : ''),
                badge: n.type === 'organization' ? '🏛' : n.type === 'household' ? '🏠' : initials(n.label),
                label: n.label,
                sublabel: n.sublabel || '',
                labelY: style.r + 16,
                sublabelY: style.r + 30,
                style: `animation-delay: ${i * 70}ms`
            };
        });
    }

    get edges() {
        if (!this.graph) {
            return [];
        }
        const pos = this.positions;
        return this.graph.edges.map((e, i) => {
            const a = pos.get(e.source);
            const b = pos.get(e.target);
            const active = this.hoveredId && (e.source === this.hoveredId || e.target === this.hoveredId);
            return {
                key: `${e.source}-${e.target}-${i}`,
                x1: a.x,
                y1: a.y,
                x2: b.x,
                y2: b.y,
                mx: (a.x + b.x) / 2,
                my: (a.y + b.y) / 2 - 4,
                label: e.label,
                cls: active ? 'edge edge_active' : this.hoveredId ? 'edge dim' : 'edge'
            };
        });
    }

    isConnected(id) {
        if (id === this.hoveredId) {
            return true;
        }
        return this.graph.edges.some(
            (e) => (e.source === this.hoveredId && e.target === id) || (e.target === this.hoveredId && e.source === id)
        );
    }

    handleEnter(event) {
        this.hoveredId = event.currentTarget.dataset.id;
    }
    handleLeave() {
        this.hoveredId = undefined;
    }
    handleOpen(event) {
        const id = event.currentTarget.dataset.id;
        if (id === this.recordId) {
            return;
        }
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: id, actionName: 'view' }
        });
    }
    handleKey(event) {
        if (event.key === 'Enter' || event.key === ' ') {
            this.handleOpen(event);
        }
    }
}
