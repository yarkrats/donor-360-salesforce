// Donor 360 demo data for the Cases, Programs, Addresses and live-call panels.
// Run AFTER seed-demo-data.apex:
//   sf apex run --file scripts/apex/seed-demo-data.apex
//   sf apex run --file scripts/apex/seed-panels-data.apex
// Safe to re-run: it deletes its own records first.

Date today = Date.today();
Integer y = today.year();

List<Account> households = [SELECT Id FROM Account WHERE Name IN ('Whitfield Household', 'Reyes Household')];
Map<String, Contact> byName = new Map<String, Contact>();
for (Contact c : [SELECT Id, Name FROM Contact WHERE AccountId IN :households]) {
    byName.put(c.Name, c);
}
Contact ellie = byName.get('Eleanor Whitfield');
Contact marcus = byName.get('Marcus Reyes');
Contact clara = byName.get('Clara Whitfield');
if (ellie == null) {
    throw new IllegalArgumentException('Run scripts/apex/seed-demo-data.apex first.');
}

// ---------- clean up any previous run ----------
List<String> extraCampaigns = new List<String>{
    'Food Bank Sort: Volunteer Day',
    'Salon Dinner for Donors',
    'Year-End Donor Reception'
};
delete [SELECT Id FROM Campaign WHERE Name IN :extraCampaigns];
// Enrollments left behind when the main seed deleted their contact or program have empty lookups.
delete [
    SELECT Id
    FROM Program_Enrollment__c
    WHERE Contact__c IN :byName.values() OR Contact__c = NULL OR Program__c = NULL
];

Map<String, Id> program = new Map<String, Id>();
for (Program__c p : [SELECT Id, Name FROM Program__c]) {
    program.put(p.Name, p.Id);
}

// ---------- addresses and mail preferences ----------
update new Contact(
    Id = ellie.Id,
    Do_Not_Mail__c = false,
    Other_Address_Label__c = 'Seasonal — Vineyard',
    Other_Address_Season__c = 'Summer (May–Oct)'
);

// ---------- program enrollments ----------
List<Program_Enrollment__c> enrollments = new List<Program_Enrollment__c>{
    new Program_Enrollment__c(
        Contact__c = ellie.Id,
        Program__c = program.get('Clean Water Initiative'),
        Role__c = 'Lead Funder',
        Status__c = 'Active',
        Start_Date__c = Date.newInstance(y - 12, 3, 1)
    ),
    new Program_Enrollment__c(
        Contact__c = ellie.Id,
        Program__c = program.get('Girls Who Lead: Education'),
        Role__c = 'Sustaining Donor',
        Status__c = 'Active',
        Start_Date__c = Date.newInstance(y - 8, 9, 1)
    ),
    new Program_Enrollment__c(
        Contact__c = ellie.Id,
        Program__c = program.get('Disaster Relief Fund'),
        Role__c = 'Donor',
        Status__c = 'Active',
        Start_Date__c = Date.newInstance(y - 6, 8, 1)
    ),
    new Program_Enrollment__c(
        Contact__c = ellie.Id,
        Program__c = program.get('Food Security Program'),
        Role__c = 'Volunteer + Donor',
        Status__c = 'Active',
        Start_Date__c = Date.newInstance(y - 5, 1, 15)
    ),
    new Program_Enrollment__c(
        Contact__c = ellie.Id,
        Program__c = program.get('Capital Campaign 2030'),
        Role__c = 'Pledge',
        Status__c = 'Pledged',
        Start_Date__c = Date.newInstance(y - 4, 11, 1)
    )
};
if (marcus != null) {
    enrollments.add(
        new Program_Enrollment__c(
            Contact__c = marcus.Id,
            Program__c = program.get('Food Security Program'),
            Role__c = 'Volunteer',
            Status__c = 'Lapsed',
            Start_Date__c = Date.newInstance(y - 3, 4, 1)
        )
    );
}
if (clara != null) {
    enrollments.add(
        new Program_Enrollment__c(
            Contact__c = clara.Id,
            Program__c = program.get('Food Security Program'),
            Role__c = 'Volunteer',
            Status__c = 'Active',
            Start_Date__c = Date.newInstance(y - 2, 6, 1)
        )
    );
}
insert enrollments;

// ---------- events: tag the main seed's campaigns, then add three more ----------
List<Campaign> existing = [
    SELECT Id, Name
    FROM Campaign
    WHERE Name IN ('Spring Gala', 'Bay-to-Breakers Charity Run')
];
for (Campaign c : existing) {
    if (c.Name == 'Spring Gala') {
        c.Event_Type__c = 'Gala';
        c.Program__c = program.get('Clean Water Initiative');
    } else {
        c.Event_Type__c = 'Run';
        c.Program__c = program.get('Disaster Relief Fund');
    }
}
update existing;

List<CampaignMember> existingMembers = [
    SELECT Id, Campaign.Name
    FROM CampaignMember
    WHERE ContactId = :ellie.Id AND CampaignId IN :existing
];
for (CampaignMember m : existingMembers) {
    if (m.Campaign.Name == 'Spring Gala') {
        m.Event_Role__c = 'Head Table · Patron';
    } else {
        m.Event_Role__c = 'Runner';
        m.Amount_Raised__c = 3200;
    }
}
update existingMembers;

Campaign volunteer = new Campaign(
    Name = 'Food Bank Sort: Volunteer Day',
    Type = 'Event',
    Status = 'Completed',
    IsActive = true,
    Event_Type__c = 'Volunteer Day',
    Program__c = program.get('Food Security Program'),
    StartDate = today.addDays(-120)
);
Campaign salon = new Campaign(
    Name = 'Salon Dinner for Donors',
    Type = 'Event',
    Status = 'Completed',
    IsActive = true,
    Event_Type__c = 'Hosted Event',
    Program__c = program.get('Girls Who Lead: Education'),
    StartDate = today.addDays(-150)
);
Campaign reception = new Campaign(
    Name = 'Year-End Donor Reception',
    Type = 'Event',
    Status = 'Completed',
    IsActive = true,
    Event_Type__c = 'Reception',
    Program__c = program.get('Capital Campaign 2030'),
    StartDate = today.addDays(-370)
);
insert new List<Campaign>{ volunteer, salon, reception };

List<CampaignMember> members = new List<CampaignMember>{
    new CampaignMember(
        CampaignId = volunteer.Id,
        ContactId = ellie.Id,
        Status = 'Responded',
        Event_Role__c = 'Volunteer · 8 hrs'
    ),
    new CampaignMember(
        CampaignId = salon.Id,
        ContactId = ellie.Id,
        Status = 'Responded',
        Event_Role__c = 'Host · 14 guests',
        Is_Host__c = true,
        Amount_Raised__c = 18500
    ),
    new CampaignMember(CampaignId = reception.Id, ContactId = ellie.Id, Status = 'Responded', Event_Role__c = 'Guest')
};
if (clara != null) {
    members.add(
        new CampaignMember(
            CampaignId = volunteer.Id,
            ContactId = clara.Id,
            Status = 'Responded',
            Event_Role__c = 'Volunteer · 6 hrs'
        )
    );
}
insert members;

System.debug('Donor 360 panel data ready for ' + ellie.Name + ': /lightning/r/Contact/' + ellie.Id + '/view');
