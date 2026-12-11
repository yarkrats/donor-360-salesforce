// Service Console Experiment demo data: My Work cases, household mail preferences
// and an extra direct-mail appeal. Run AFTER seed-demo-data.apex and seed-panels-data.apex:
//   sf apex run --file scripts/apex/seed-console-data.apex
// Safe to re-run: it deletes its own records first. Cases are owned by whoever runs it,
// so they show up on that person's My Work page.

Date today = Date.today();
List<Account> households = [SELECT Id, Name FROM Account WHERE Name IN ('Whitfield Household', 'Reyes Household')];
if (households.size() < 2) {
    throw new IllegalArgumentException('Run scripts/apex/seed-demo-data.apex first.');
}
Map<String, Account> hh = new Map<String, Account>();
for (Account a : households) {
    hh.put(a.Name, a);
}
Map<String, Contact> byName = new Map<String, Contact>();
for (Contact c : [SELECT Id, Name, AccountId FROM Contact WHERE AccountId IN :households]) {
    byName.put(c.Name, c);
}

// ---------- clean up a previous run ----------
final String TAG = 'Service Console demo';
delete [SELECT Id FROM Case WHERE SuppliedCompany = :TAG];
delete [SELECT Id FROM Campaign WHERE Name = 'Spring Impact Mailer'];

// ---------- household mail preferences ----------
update new List<Account>{
    new Account(
        Id = hh.get('Whitfield Household').Id,
        Direct_Mail_Status__c = 'Active',
        Mail_Frequency__c = 'Quarterly'
    ),
    new Account(
        Id = hh.get('Reyes Household').Id,
        Direct_Mail_Status__c = 'Paused',
        Mail_Frequency__c = 'Year-end only'
    )
};

// ---------- another direct-mail appeal to the households ----------
Campaign mailer = new Campaign(
    Name = 'Spring Impact Mailer',
    Type = 'Direct Mail',
    Status = 'Completed',
    IsActive = false,
    StartDate = today.addDays(-200)
);
insert mailer;
List<CampaignMember> members = new List<CampaignMember>();
for (String n : new List<String>{ 'Eleanor Whitfield', 'Arthur Whitfield', 'Marcus Reyes' }) {
    if (byName.containsKey(n)) {
        members.add(new CampaignMember(CampaignId = mailer.Id, ContactId = byName.get(n).Id, Status = 'Sent'));
    }
}
// Arthur also got the Year-End Appeal.
for (Campaign c : [SELECT Id FROM Campaign WHERE Name = 'Year-End Appeal' LIMIT 1]) {
    if (byName.containsKey('Arthur Whitfield')) {
        members.add(
            new CampaignMember(CampaignId = c.Id, ContactId = byName.get('Arthur Whitfield').Id, Status = 'Sent')
        );
    }
}
insert members;

// ---------- My Work: cases across phone, email and chat, open and completed ----------
// name, subject, origin, status, priority
List<List<String>> rows = new List<List<String>>{
    new List<String>{ 'Eleanor Whitfield', 'Question about stock gift receipt', 'Email', 'New', 'High' },
    new List<String>{ 'Eleanor Whitfield', 'Wants to add Arthur to monthly gift', 'Phone', 'Working', 'Medium' },
    new List<String>{ 'Marcus Reyes', 'Update card for monthly gift', 'Chat', 'New', 'High' },
    new List<String>{ 'Marcus Reyes', 'Unsubscribe from paper mail', 'Email', 'Working', 'Low' },
    new List<String>{ 'Clara Whitfield', 'Volunteer shift swap', 'Chat', 'New', 'Low' },
    new List<String>{ 'Arthur Whitfield', 'Matching gift form from employer', 'Phone', 'Escalated', 'High' },
    new List<String>{ 'Miles Whitfield', 'How do I give through a DAF?', 'Chat', 'Working', 'Medium' },
    new List<String>{ 'Eleanor Whitfield', 'Gala seating for 10', 'Phone', 'Closed', 'Medium' },
    new List<String>{ 'Eleanor Whitfield', 'Duplicate year-end receipt', 'Email', 'Closed', 'Low' },
    new List<String>{ 'Marcus Reyes', 'Address change', 'Phone', 'Closed', 'Low' },
    new List<String>{ 'Marcus Reyes', 'Refund duplicate gift', 'Chat', 'Closed', 'High' },
    new List<String>{ 'Clara Whitfield', 'Event photo request', 'Email', 'Closed', 'Low' },
    new List<String>{ 'Arthur Whitfield', 'Tax ID for foundation grant', 'Email', 'Closed', 'Medium' }
};
List<Case> cases = new List<Case>();
for (List<String> r : rows) {
    Contact c = byName.get(r[0]);
    if (c == null) {
        continue;
    }
    cases.add(
        new Case(
            ContactId = c.Id,
            AccountId = c.AccountId,
            Subject = r[1],
            SuppliedCompany = TAG,
            Origin = r[2],
            Status = r[3],
            Priority = r[4],
            Description = 'Demo case for the My Work page.'
        )
    );
}
insert cases;

System.debug('Console demo data ready: ' + cases.size() + ' cases, household mail preferences, Spring Impact Mailer.');
