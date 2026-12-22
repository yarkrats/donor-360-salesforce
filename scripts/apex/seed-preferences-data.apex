// Contact preferences demo data: a status and preferences for each phone and email.
// Run AFTER seed-demo-data.apex:
//   sf apex run --file scripts/apex/seed-preferences-data.apex
// Safe to re-run: it replaces only its own contact points. It does not recreate contacts,
// so record ids stay the same.

Date today = Date.today();
List<Account> households = [
    SELECT Id, Name, Phone
    FROM Account
    WHERE Name IN ('Whitfield Household', 'Reyes Household')
];
if (households.size() < 2) {
    throw new IllegalArgumentException('Run scripts/apex/seed-demo-data.apex first.');
}
Map<String, Id> ids = new Map<String, Id>();
for (Account a : households) {
    ids.put(a.Name, a.Id);
}
Map<String, Contact> people = new Map<String, Contact>();
for (Contact c : [SELECT Id, Name, Email, MobilePhone FROM Contact WHERE AccountId IN :households]) {
    people.put(c.Name, c);
    ids.put(c.Name, c.Id);
}

// ---------- the rest of the family needs a way to be reached ----------
Map<String, List<String>> reach = new Map<String, List<String>>{
    'Arthur Whitfield' => new List<String>{ 'arthur.whitfield@example.org', '(415) 555-0143' },
    'Clara Whitfield' => new List<String>{ 'clara.whitfield@example.org', '(415) 555-0144' },
    'Miles Whitfield' => new List<String>{ 'miles.whitfield@example.org', '(415) 555-0145' }
};
List<Contact> updates = new List<Contact>();
for (String name : reach.keySet()) {
    Contact c = people.get(name);
    if (c != null && c.Email == null && c.MobilePhone == null) {
        updates.add(new Contact(Id = c.Id, Email = reach.get(name)[0], MobilePhone = reach.get(name)[1]));
    }
}
update updates;

// ---------- one record per phone and email ----------
delete [SELECT Id FROM Contact_Point__c WHERE Contact__c IN :ids.values() OR Household__c IN :ids.values()];
// owner, type, value, label, status, primary, ok for, best time, days since the status changed, note
List<List<Object>> rows = new List<List<Object>>{
    new List<Object>{
        'Whitfield Household',
        'Phone',
        '(415) 555-0199',
        'Home',
        'Active',
        true,
        'Calls',
        'Evenings',
        210,
        'Shared landline. Arthur usually answers.'
    },
    new List<Object>{
        'Whitfield Household',
        'Email',
        'family@whitfield.example.org',
        'Home',
        'Active',
        true,
        'Events;Newsletters',
        null,
        95,
        null
    },
    new List<Object>{
        'Eleanor Whitfield',
        'Phone',
        '(415) 555-0142',
        'Mobile',
        'Active',
        true,
        'Calls;Texts',
        'Mornings',
        40,
        'Said yes to event reminders by text.'
    },
    new List<Object>{
        'Eleanor Whitfield',
        'Phone',
        '(415) 555-0310',
        'Work',
        'Opted Out',
        false,
        null,
        null,
        12,
        'Retired from Bayview. Asked us to stop calling the office.'
    },
    new List<Object>{
        'Eleanor Whitfield',
        'Phone',
        '(415) 555-0199',
        'Home',
        'Active',
        false,
        'Calls',
        'Evenings',
        210,
        null
    },
    new List<Object>{
        'Eleanor Whitfield',
        'Email',
        'ellie.whitfield@example.org',
        'Personal',
        'Active',
        true,
        'Events;Newsletters;Receipts',
        null,
        40,
        'No appeals by email. She prefers a call.'
    },
    new List<Object>{
        'Eleanor Whitfield',
        'Email',
        'ewhitfield@bayview.example.edu',
        'Work',
        'Invalid',
        false,
        null,
        null,
        60,
        'Bounced: mailbox closed.'
    },
    new List<Object>{
        'Arthur Whitfield',
        'Phone',
        '(415) 555-0143',
        'Mobile',
        'Active',
        true,
        'Calls',
        'Afternoons',
        120,
        null
    },
    new List<Object>{
        'Arthur Whitfield',
        'Email',
        'arthur.whitfield@example.org',
        'Personal',
        'Active',
        true,
        'Receipts',
        null,
        120,
        null
    },
    new List<Object>{
        'Clara Whitfield',
        'Phone',
        '(415) 555-0144',
        'Mobile',
        'Active',
        true,
        'Texts',
        'Any time',
        30,
        'Text only, please.'
    },
    new List<Object>{
        'Clara Whitfield',
        'Email',
        'clara.whitfield@example.org',
        'Personal',
        'Active',
        true,
        'Appeals;Events;Newsletters;Receipts',
        null,
        30,
        null
    },
    // Miles has none on purpose: his phone and email show as Unverified until someone saves one.
    new List<Object>{
        'Marcus Reyes',
        'Phone',
        '(415) 555-0777',
        'Mobile',
        'Active',
        true,
        'Texts',
        'Evenings',
        25,
        'Works days. Do not call before 6 pm.'
    },
    new List<Object>{
        'Marcus Reyes',
        'Email',
        'marcus.reyes@example.org',
        'Personal',
        'Active',
        true,
        'Receipts;Newsletters',
        null,
        25,
        null
    },
    new List<Object>{
        'Marcus Reyes',
        'Email',
        'mreyes@oldjob.example.com',
        'Work',
        'Invalid',
        false,
        null,
        null,
        300,
        'Bounced: changed jobs.'
    }
};
List<Contact_Point__c> points = new List<Contact_Point__c>();
for (List<Object> r : rows) {
    String owner = (String) r[0];
    if (!ids.containsKey(owner)) {
        continue;
    }
    Boolean isPhone = r[1] == 'Phone';
    Boolean isHousehold = owner.endsWith('Household');
    points.add(
        new Contact_Point__c(
            Contact__c = isHousehold ? null : ids.get(owner),
            Household__c = isHousehold ? ids.get(owner) : null,
            Type__c = (String) r[1],
            Phone__c = isPhone ? (String) r[2] : null,
            Email__c = isPhone ? null : (String) r[2],
            Label__c = (String) r[3],
            Status__c = (String) r[4],
            Is_Primary__c = (Boolean) r[5],
            OK_For__c = (String) r[6],
            Best_Time__c = (String) r[7],
            Status_Changed__c = today.addDays(-(Integer) r[8]),
            Note__c = (String) r[9]
        )
    );
}
insert points;

System.debug('Preferences demo data ready: ' + points.size() + ' phones and emails.');
