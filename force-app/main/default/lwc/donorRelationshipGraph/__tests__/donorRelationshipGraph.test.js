import { createElement } from 'lwc';
import DonorRelationshipGraph from 'c/donorRelationshipGraph';
import getRelationshipGraph from '@salesforce/apex/Donor360Controller.getRelationshipGraph';

jest.mock(
    '@salesforce/apex/Donor360Controller.getRelationshipGraph',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

const flush = () => Promise.resolve();
const GRAPH = {
    nodes: [
        { id: 'c1', label: 'Eleanor Whitfield', sublabel: 'Major Gift', type: 'donor' },
        { id: 'a1', label: 'Whitfield Household', sublabel: 'Household', type: 'household' },
        { id: 'c2', label: 'Arthur Whitfield', sublabel: 'Spouse', type: 'person' },
        { id: 'a2', label: 'Bayview University', sublabel: 'Employer', type: 'organization' }
    ],
    edges: [
        { source: 'c1', target: 'a1', label: 'Member' },
        { source: 'c1', target: 'c2', label: 'Spouse' },
        { source: 'c2', target: 'a1', label: 'Member' },
        { source: 'c1', target: 'a2', label: 'Employer' }
    ]
};

describe('c-donor-relationship-graph', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    function mount() {
        const el = createElement('c-donor-relationship-graph', { is: DonorRelationshipGraph });
        el.recordId = 'c1';
        document.body.appendChild(el);
        return el;
    }

    it('draws every node and edge', async () => {
        const el = mount();
        getRelationshipGraph.emit(GRAPH);
        await flush();
        expect(el.shadowRoot.querySelectorAll('g.node')).toHaveLength(4);
        expect(el.shadowRoot.querySelectorAll('g.edge')).toHaveLength(4);
        expect(el.shadowRoot.querySelector('g.node_donor .badge').textContent).toBe('EW');
    });

    it('highlights the hovered node and its neighbours', async () => {
        const el = mount();
        getRelationshipGraph.emit(GRAPH);
        await flush();

        const spouse = el.shadowRoot.querySelector('g.node_person');
        spouse.dispatchEvent(new CustomEvent('mouseenter'));
        await flush();

        // Spouse is connected to donor + household, not the employer.
        expect(el.shadowRoot.querySelector('g.node_org').classList).toContain('dim');
        expect(el.shadowRoot.querySelector('g.node_household').classList).not.toContain('dim');
        expect(el.shadowRoot.querySelectorAll('g.edge_active')).toHaveLength(2);
    });

    it('explains an empty graph', async () => {
        const el = mount();
        getRelationshipGraph.emit({ nodes: [GRAPH.nodes[0]], edges: [] });
        await flush();
        expect(el.shadowRoot.querySelector('.empty')).not.toBeNull();
    });
});
