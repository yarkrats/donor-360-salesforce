// Donor 360 demo data
// Run with:  sf apex run --file scripts/apex/seed-demo-data.apex
// Safe to re-run: it deletes the previous demo records first.
// All dates are relative to today, so the demo always looks current.
// States and countries use full names, so this works whether or not the org
// has State and Country/Territory picklists turned on.

Date today = Date.today();
Integer y = today.year();

// ---------- clean up any previous run (found by name) ----------
List<String> demoAccountNames = new List<String>{
    'Whitfield Household',
    'Reyes Household',
    'Whitfield Family Foundation',
    'Bayview University',
    'Northshore Charitable (DAF)'
};
List<Account> oldAccounts = [SELECT Id FROM Account WHERE Name IN :demoAccountNames];
List<Contact> oldContacts = [SELECT Id FROM Contact WHERE AccountId IN :oldAccounts];
delete [SELECT Id FROM Contact_Point__c WHERE Contact__c IN :oldContacts OR Household__c IN :oldAccounts];
delete [SELECT Id FROM Opportunity WHERE AccountId IN :oldAccounts];
delete [SELECT Id FROM Case WHERE ContactId IN :oldContacts];
delete [SELECT Id FROM Task WHERE WhoId IN :oldContacts];
delete [SELECT Id FROM Event WHERE WhoId IN :oldContacts];
delete [SELECT Id FROM Donor_Relationship__c WHERE Contact__c IN :oldContacts];
delete [SELECT Id FROM Campaign WHERE Name IN ('Spring Gala', 'Bay-to-Breakers Charity Run', 'Year-End Appeal')];
delete [
    SELECT Id
    FROM Program__c
    WHERE
        Name IN (
            'Clean Water Initiative',
            'Girls Who Lead: Education',
            'Disaster Relief Fund',
            'Food Security Program',
            'Capital Campaign 2030'
        )
];
delete oldContacts;
delete oldAccounts;

// ---------- programs ----------
Program__c water = new Program__c(Name = 'Clean Water Initiative', Focus_Area__c = 'Water', Color__c = '#0176D3');
Program__c girls = new Program__c(
    Name = 'Girls Who Lead: Education',
    Focus_Area__c = 'Education',
    Color__c = '#9050E9'
);
Program__c relief = new Program__c(
    Name = 'Disaster Relief Fund',
    Focus_Area__c = 'Disaster Relief',
    Color__c = '#FE9339'
);
Program__c food = new Program__c(Name = 'Food Security Program', Focus_Area__c = 'Food Security', Color__c = '#06A59A');
Program__c capital = new Program__c(Name = 'Capital Campaign 2030', Focus_Area__c = 'Capital', Color__c = '#5867E8');
insert new List<Program__c>{ water, girls, relief, food, capital };

// ---------- organizations ----------
Account whitfieldHH = new Account(
    Name = 'Whitfield Household',
    Phone = '(415) 555-0199',
    BillingStreet = '2480 Pacific Avenue',
    BillingCity = 'San Francisco',
    BillingState = 'California',
    BillingCountry = 'United States',
    BillingPostalCode = '94115'
);
Account reyesHH = new Account(
    Name = 'Reyes Household',
    BillingStreet = '77 Mission Bay Blvd',
    BillingCity = 'San Francisco',
    BillingState = 'California',
    BillingCountry = 'United States',
    BillingPostalCode = '94158'
);
Account foundation = new Account(Name = 'Whitfield Family Foundation', Type = 'Other');
Account university = new Account(Name = 'Bayview University', Type = 'Other');
Account daf = new Account(Name = 'Northshore Charitable (DAF)', Type = 'Other');
insert new List<Account>{ whitfieldHH, reyesHH, foundation, university, daf };

// ---------- people ----------
Contact ellie = new Contact(
    Salutation = 'Dr.',
    FirstName = 'Eleanor',
    LastName = 'Whitfield',
    AccountId = whitfieldHH.Id,
    Title = 'Professor Emerita',
    Preferred_Name__c = 'Ellie',
    Pronouns__c = 'she/her',
    Email = 'ellie.whitfield@example.org',
    MobilePhone = '(415) 555-0142',
    HomePhone = '(415) 555-0199',
    Phone = '(415) 555-0310',
    Birthdate = Date.newInstance(y - 64, 3, 4),
    MailingStreet = '2480 Pacific Avenue',
    MailingCity = 'San Francisco',
    MailingState = 'California',
    MailingCountry = 'United States',
    MailingPostalCode = '94115',
    OtherStreet = '9 Vine Hill Road',
    OtherCity = 'Sonoma',
    OtherState = 'California',
    OtherCountry = 'United States',
    OtherPostalCode = '95476',
    Donor_Status__c = 'Active Donor',
    Donor_Segment__c = 'Major Gift',
    Preferred_Channel__c = 'Phone',
    NPS_Score__c = 9,
    Sentiment_Score__c = 86,
    Recurring_Amount__c = 500,
    Recurring_Cadence__c = 'Monthly',
    Volunteer_Hours__c = 96,
    Income_Band__c = '$250k+',
    LeadSource = 'Event'
);
Contact arthur = new Contact(
    FirstName = 'Arthur',
    LastName = 'Whitfield',
    AccountId = whitfieldHH.Id,
    Birthdate = Date.newInstance(y - 67, 9, 12),
    Donor_Status__c = 'Active Donor',
    Donor_Segment__c = 'Major Gift'
);
Contact clara = new Contact(
    FirstName = 'Clara',
    LastName = 'Whitfield',
    AccountId = whitfieldHH.Id,
    Birthdate = Date.newInstance(y - 34, 5, 20),
    Donor_Status__c = 'Active Donor',
    Donor_Segment__c = 'Annual Fund',
    Volunteer_Hours__c = 40
);
Contact miles = new Contact(
    FirstName = 'Miles',
    LastName = 'Whitfield',
    AccountId = whitfieldHH.Id,
    Birthdate = Date.newInstance(y - 31, 11, 2),
    Donor_Status__c = 'Prospect'
);
Contact priya = new Contact(
    Salutation = 'Dr.',
    FirstName = 'Priya',
    LastName = 'Anand',
    AccountId = university.Id,
    Title = 'Professor, Earth Science',
    Donor_Status__c = 'Prospect'
);
Contact marcus = new Contact(
    FirstName = 'Marcus',
    LastName = 'Reyes',
    AccountId = reyesHH.Id,
    Pronouns__c = 'he/him',
    Email = 'marcus.reyes@example.org',
    MobilePhone = '(415) 555-0777',
    Birthdate = Date.newInstance(y - 38, 7, 14),
    MailingStreet = '77 Mission Bay Blvd',
    MailingCity = 'San Francisco',
    MailingState = 'California',
    MailingCountry = 'United States',
    MailingPostalCode = '94158',
    Donor_Status__c = 'Lapsing',
    Donor_Segment__c = 'Sustainer',
    Preferred_Channel__c = 'Email',
    NPS_Score__c = 6,
    Sentiment_Score__c = 48,
    Recurring_Amount__c = 25,
    Recurring_Cadence__c = 'Monthly',
    Volunteer_Hours__c = 12,
    Income_Band__c = '$100k-$250k'
);
insert new List<Contact>{ ellie, arthur, clara, miles, priya, marcus };

// ---------- gifts (Opportunities) ----------
List<Opportunity> gifts = new List<Opportunity>();
// helper-free style keeps this script readable in a lesson
// Ellie: $500/month sustainer for the last 8 years
for (Integer m = 0; m < 96; m++) {
    Date d = today.toStartOfMonth().addMonths(-m);
    gifts.add(
        new Opportunity(
            Name = 'Sustainer Circle - ' + d.format(),
            Amount = 500,
            CloseDate = d,
            StageName = 'Closed Won',
            Primary_Contact__c = ellie.Id,
            AccountId = whitfieldHH.Id,
            Gift_Type__c = 'Recurring',
            Payment_Method__c = 'Bank (ACH)'
        )
    );
}
// Ellie: major and special gifts
List<List<Object>> ellieMajor = new List<List<Object>>{
    // years ago, month, amount, method, type, program
    new List<Object>{ 0, 3, 25000, 'Securities', 'Major Gift', water },
    new List<Object>{ 1, 12, 15000, 'IRA (QCD)', 'Major Gift', girls },
    new List<Object>{ 1, 11, 5000, 'DAF Grant', 'One-time', relief },
    new List<Object>{ 2, 5, 12000, 'Securities', 'Major Gift', water },
    new List<Object>{ 3, 12, 100000, 'Securities', 'Major Gift', capital },
    new List<Object>{ 3, 8, 21000, 'In-Kind', 'In-Kind', relief },
    new List<Object>{ 4, 6, 8000, 'Check', 'Major Gift', food },
    new List<Object>{ 5, 4, 10000, 'Credit Card', 'Major Gift', water },
    new List<Object>{ 6, 10, 6000, 'DAF Grant', 'One-time', girls },
    new List<Object>{ 7, 2, 5000, 'Check', 'One-time', water },
    new List<Object>{ 9, 11, 100, 'Credit Card', 'One-time', water }
};
for (List<Object> g : ellieMajor) {
    Date d = Date.newInstance(y - (Integer) g[0], (Integer) g[1], 15);
    if (d > today) {
        d = today.addDays(-20);
    }
    Program__c p = (Program__c) g[5];
    gifts.add(
        new Opportunity(
            Name = (String) g[4] + ' - ' + p.Name,
            Amount = (Integer) g[2],
            CloseDate = d,
            StageName = 'Closed Won',
            Primary_Contact__c = ellie.Id,
            AccountId = whitfieldHH.Id,
            Gift_Type__c = (String) g[4],
            Payment_Method__c = (String) g[3],
            Program__c = p.Id
        )
    );
}
// Ellie: open pledge (not won, so it does not count toward totals)
gifts.add(
    new Opportunity(
        Name = 'Real-estate pledge - Sonoma parcel',
        Amount = 250000,
        CloseDate = today.addMonths(6),
        StageName = 'Prospecting',
        Primary_Contact__c = ellie.Id,
        AccountId = whitfieldHH.Id,
        Gift_Type__c = 'Planned Gift',
        Payment_Method__c = 'In-Kind',
        Program__c = capital.Id
    )
);
// Arthur and Clara: a few gifts so the household looks real
gifts.add(
    new Opportunity(
        Name = 'Major Gift - Capital',
        Amount = 50000,
        CloseDate = Date.newInstance(y - 3, 12, 10),
        StageName = 'Closed Won',
        Primary_Contact__c = arthur.Id,
        AccountId = whitfieldHH.Id,
        Gift_Type__c = 'Major Gift',
        Payment_Method__c = 'Securities',
        Program__c = capital.Id
    )
);
gifts.add(
    new Opportunity(
        Name = 'Giving Tuesday',
        Amount = 250,
        CloseDate = Date.newInstance(y - 1, 12, 2),
        StageName = 'Closed Won',
        Primary_Contact__c = clara.Id,
        AccountId = whitfieldHH.Id,
        Gift_Type__c = 'One-time',
        Payment_Method__c = 'Credit Card',
        Program__c = food.Id
    )
);
// Marcus: $25/month sustainer that stopped 4 months ago (lapsing)
for (Integer m = 4; m < 40; m++) {
    Date d = today.toStartOfMonth().addMonths(-m);
    gifts.add(
        new Opportunity(
            Name = 'Monthly gift - ' + d.format(),
            Amount = 25,
            CloseDate = d,
            StageName = 'Closed Won',
            Primary_Contact__c = marcus.Id,
            AccountId = reyesHH.Id,
            Gift_Type__c = 'Recurring',
            Payment_Method__c = 'Credit Card',
            Program__c = food.Id
        )
    );
}
insert gifts;

// ---------- relationships ----------
insert new List<Donor_Relationship__c>{
    new Donor_Relationship__c(
        Contact__c = ellie.Id,
        Related_Contact__c = arthur.Id,
        Type__c = 'Spouse',
        Notes__c = 'Co-trustee of the family foundation'
    ),
    new Donor_Relationship__c(
        Contact__c = ellie.Id,
        Related_Contact__c = clara.Id,
        Type__c = 'Child',
        Notes__c = 'Volunteers at the food bank'
    ),
    new Donor_Relationship__c(
        Contact__c = ellie.Id,
        Related_Contact__c = miles.Id,
        Type__c = 'Child',
        Notes__c = 'Prospect'
    ),
    new Donor_Relationship__c(
        Contact__c = ellie.Id,
        Related_Contact__c = priya.Id,
        Type__c = 'Colleague',
        Notes__c = 'Introduced at the Spring Gala'
    ),
    new Donor_Relationship__c(
        Contact__c = ellie.Id,
        Related_Account__c = foundation.Id,
        Type__c = 'Foundation Trustee'
    ),
    new Donor_Relationship__c(
        Contact__c = ellie.Id,
        Related_Account__c = university.Id,
        Type__c = 'Employer',
        Notes__c = 'Emerita; matching gifts eligible'
    ),
    new Donor_Relationship__c(Contact__c = ellie.Id, Related_Account__c = daf.Id, Type__c = 'DAF Advisor'),
    new Donor_Relationship__c(Contact__c = arthur.Id, Related_Contact__c = ellie.Id, Type__c = 'Spouse')
};

// ---------- cases (service touchpoints) ----------
insert new List<Case>{
    new Case(
        ContactId = ellie.Id,
        AccountId = whitfieldHH.Id,
        Subject = 'Confirm securities transfer received',
        Status = 'Working',
        Priority = 'High',
        Origin = 'Phone',
        Description = 'Donor confirming her 220 share gift posted; awaiting brokerage settlement.'
    ),
    new Case(
        ContactId = ellie.Id,
        AccountId = whitfieldHH.Id,
        Subject = 'Update recurring gift bank account',
        Status = 'Closed',
        Priority = 'Medium',
        Origin = 'Web',
        Description = 'Switched ACH to a new account; verified micro-deposits.'
    ),
    new Case(
        ContactId = ellie.Id,
        AccountId = whitfieldHH.Id,
        Subject = 'Real-estate gift: appraisal question',
        Status = 'Closed',
        Priority = 'High',
        Origin = 'Email',
        Description = 'Routed to Gift Planning; appraisal scheduled.'
    ),
    new Case(
        ContactId = marcus.Id,
        AccountId = reyesHH.Id,
        Subject = 'Card declined on monthly gift',
        Status = 'New',
        Priority = 'Medium',
        Origin = 'Email',
        Description = 'Monthly gift failing since card expired.'
    )
};

// ---------- activities (these also feed the standard Activity timeline) ----------
insert new List<Task>{
    new Task(
        WhoId = ellie.Id,
        WhatId = whitfieldHH.Id,
        Subject = 'Stewardship call: thanked for $25k gift',
        TaskSubtype = 'Call',
        Status = 'Completed',
        ActivityDate = today.addDays(-6),
        Description = 'Thanked Ellie for the spring securities gift. Discussed the Sonoma land pledge; she wants to finalize before year-end. Very warm.'
    ),
    new Task(
        WhoId = ellie.Id,
        WhatId = whitfieldHH.Id,
        Subject = 'Spring Impact Report opened 3x',
        TaskSubtype = 'Email',
        Status = 'Completed',
        ActivityDate = today.addDays(-15),
        Description = 'Clicked the Clean Water wells story.'
    ),
    new Task(
        WhoId = ellie.Id,
        WhatId = whitfieldHH.Id,
        Subject = 'Note: mentioned estate plans',
        Status = 'Completed',
        ActivityDate = today.addDays(-40),
        Description = 'Ellie said the foundation is in her will. Flag for planned giving.'
    ),
    new Task(
        WhoId = ellie.Id,
        WhatId = whitfieldHH.Id,
        Subject = 'Send Sonoma land-gift agreement',
        Status = 'Not Started',
        Priority = 'High',
        ActivityDate = today.addDays(5),
        Description = 'Gift Planning to deliver final bargain-sale paperwork.'
    ),
    new Task(
        WhoId = marcus.Id,
        WhatId = reyesHH.Id,
        Subject = 'Call to update card details',
        TaskSubtype = 'Call',
        Status = 'Not Started',
        ActivityDate = today.addDays(1)
    )
};
Datetime lunch = Datetime.newInstance(today.addDays(12), Time.newInstance(12, 30, 0, 0));
insert new List<Event>{
    new Event(
        WhoId = ellie.Id,
        WhatId = whitfieldHH.Id,
        Subject = 'Lunch: Capital Campaign naming opportunity',
        StartDateTime = lunch,
        EndDateTime = lunch.addMinutes(90),
        Location = 'Harbor Street Bistro',
        Description = 'Discuss naming the new water lab.'
    ),
    new Event(
        WhoId = ellie.Id,
        WhatId = whitfieldHH.Id,
        Subject = 'Hosted salon dinner for Girls Who Lead',
        StartDateTime = Datetime.newInstance(today.addDays(-60), Time.newInstance(18, 0, 0, 0)),
        EndDateTime = Datetime.newInstance(today.addDays(-60), Time.newInstance(21, 0, 0, 0)),
        Description = 'Hosted 14 prospective donors at home; raised $18,500 in pledges.'
    )
};

// ---------- campaigns (events and appeals) ----------
Campaign gala = new Campaign(
    Name = 'Spring Gala',
    Type = 'Event',
    Status = 'Completed',
    IsActive = true,
    StartDate = today.addDays(-30)
);
Campaign run = new Campaign(
    Name = 'Bay-to-Breakers Charity Run',
    Type = 'Event',
    Status = 'Completed',
    IsActive = true,
    StartDate = today.addDays(-90)
);
Campaign yearEnd = new Campaign(
    Name = 'Year-End Appeal',
    Type = 'Direct Mail',
    Status = 'In Progress',
    IsActive = true,
    StartDate = today.addDays(-10)
);
insert new List<Campaign>{ gala, run, yearEnd };
insert new List<CampaignMember>{
    new CampaignMember(CampaignId = gala.Id, ContactId = ellie.Id, Status = 'Responded'),
    new CampaignMember(CampaignId = run.Id, ContactId = ellie.Id, Status = 'Responded'),
    new CampaignMember(CampaignId = yearEnd.Id, ContactId = ellie.Id, Status = 'Sent'),
    new CampaignMember(CampaignId = yearEnd.Id, ContactId = marcus.Id, Status = 'Sent')
};

System.debug('Donor 360 demo data ready. Open Eleanor Whitfield: /lightning/r/Contact/' + ellie.Id + '/view');
