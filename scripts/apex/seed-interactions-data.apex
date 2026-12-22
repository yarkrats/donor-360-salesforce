// External interactions for the Interactions tab: touchpoints that would come from other systems.
// Interaction__c stands in for a Salesforce Connect external object (Interaction__x).
// Run AFTER seed-demo-data.apex:
//   sf apex run --file scripts/apex/seed-interactions-data.apex
// Safe to re-run: it replaces only its own records (External Id starts with DEMO-).

delete [SELECT Id FROM Interaction__c WHERE External_Id__c LIKE 'DEMO-%'];

Map<String, Id> donors = new Map<String, Id>();
for (Contact c : [
    SELECT Id, Name
    FROM Contact
    WHERE Account.Name IN ('Whitfield Household', 'Reyes Household')
]) {
    donors.put(c.Name, c.Id);
}
if (!donors.containsKey('Eleanor Whitfield')) {
    throw new IllegalArgumentException('Run scripts/apex/seed-demo-data.apex first.');
}

// donor, days ago, hour, subject, type, channel, source system, details
List<List<Object>> rows = new List<List<Object>>{
    new List<Object>{
        'Eleanor Whitfield',
        3,
        10,
        'Year-End Appeal email',
        'Appeal',
        'Email Outbound',
        'Marketing Platform',
        'Opened twice and clicked the matching-gift link.'
    },
    new List<Object>{
        'Eleanor Whitfield',
        9,
        14,
        'Asked about wire details',
        'Interaction',
        'Phone Inbound',
        'Contact Center',
        'Called the main line for wire instructions. Transferred to Gift Planning.'
    },
    new List<Object>{
        'Eleanor Whitfield',
        16,
        9,
        'Stock gift receipt',
        'Document',
        'Email Outbound',
        'Document Service',
        'PDF receipt for the securities gift, sent automatically.'
    },
    new List<Object>{
        'Eleanor Whitfield',
        27,
        11,
        'Year-End Appeal letter',
        'Appeal',
        'Direct Mail Outbound',
        'Mail House',
        'Personalized letter with a reply envelope.'
    },
    new List<Object>{
        'Eleanor Whitfield',
        34,
        16,
        'Gala thank-you text',
        'Interaction',
        'SMS Outbound',
        'Marketing Platform',
        'Delivered. She replied with a heart.'
    },
    new List<Object>{
        'Eleanor Whitfield',
        48,
        13,
        'Signed pledge form',
        'Document',
        'Direct Mail Inbound',
        'Document Service',
        'Scanned from paper mail. Sonoma parcel pledge.'
    },
    new List<Object>{
        'Eleanor Whitfield',
        75,
        15,
        'Clean Water update call',
        'Interaction',
        'Phone Outbound',
        'Contact Center',
        'Left a voicemail about the new wells.'
    },
    new List<Object>{
        'Eleanor Whitfield',
        160,
        10,
        'Mid-Year Appeal email',
        'Appeal',
        'Email Outbound',
        'Marketing Platform',
        'Opened once.'
    },
    new List<Object>{
        'Marcus Reyes',
        4,
        10,
        'We miss you appeal',
        'Appeal',
        'Email Outbound',
        'Marketing Platform',
        'Opened. No click.'
    },
    new List<Object>{
        'Marcus Reyes',
        12,
        17,
        'Replied: card expired',
        'Interaction',
        'Email Inbound',
        'Marketing Platform',
        'Wrote back that his card had expired and asked for a link to update it.'
    },
    new List<Object>{
        'Marcus Reyes',
        30,
        12,
        'Card update reminder',
        'Interaction',
        'SMS Outbound',
        'Marketing Platform',
        'Delivered. No reply.'
    },
    new List<Object>{
        'Marcus Reyes',
        58,
        9,
        'Failed payment notice',
        'Document',
        'Email Outbound',
        'Document Service',
        'Automatic notice after the monthly gift was declined.'
    }
};
List<Interaction__c> interactions = new List<Interaction__c>();
for (List<Object> r : rows) {
    interactions.add(
        new Interaction__c(
            Contact__c = donors.get((String) r[0]),
            Occurred_At__c = Datetime.newInstance(
                Date.today().addDays(-(Integer) r[1]),
                Time.newInstance((Integer) r[2], 0, 0, 0)
            ),
            Name = (String) r[3],
            Type__c = (String) r[4],
            Channel__c = (String) r[5],
            Source_System__c = (String) r[6],
            Details__c = (String) r[7],
            External_Id__c = 'DEMO-' + String.valueOf(interactions.size() + 1).leftPad(4, '0')
        )
    );
}
insert interactions;

System.debug('External interactions ready: ' + interactions.size());
