@IsTest
private class Donor360ConsoleTest {
    @TestSetup
    static void makeData() {
        Donor360TestUsers.agent();

        Account household = new Account(
            Name = 'Test Household',
            Phone = '(555) 555-0100',
            Direct_Mail_Status__c = 'Active',
            Mail_Frequency__c = 'Quarterly',
            BillingStreet = '1 Main St',
            BillingCity = 'Springfield',
            BillingPostalCode = '11111'
        );
        insert household;
        Contact pat = new Contact(
            FirstName = 'Pat',
            LastName = 'Giver',
            AccountId = household.Id,
            MailingStreet = '1 Main St',
            MailingCity = 'Springfield',
            MailingPostalCode = '11111',
            OtherStreet = '9 Lake Rd',
            OtherCity = 'Lakeside',
            OtherPostalCode = '22222',
            Other_Address_Label__c = 'Seasonal',
            Other_Address_Season__c = 'Summer',
            Preferred_Channel__c = 'Phone'
        );
        Contact sam = new Contact(
            FirstName = 'Sam',
            LastName = 'Giver',
            AccountId = household.Id,
            Do_Not_Mail__c = true,
            MailingStreet = '5 College Ave',
            MailingCity = 'Springfield',
            MailingPostalCode = '11112'
        );
        insert new List<Contact>{ pat, sam };

        List<Opportunity> gifts = new List<Opportunity>();
        for (Integer i = 0; i < 12; i++) {
            gifts.add(gift(pat, household, 25, Date.today().addMonths(-i), 'Credit Card', 'Recurring'));
        }
        gifts.add(gift(pat, household, 5000, Date.today().addDays(-1), 'Securities', 'Major Gift'));
        gifts.add(gift(pat, household, 100, Date.today().addDays(-40), 'Bank (ACH)', 'One-time'));
        gifts.add(gift(sam, household, 250, Date.today().addDays(-90), 'DAF Grant', 'One-time'));
        gifts.add(gift(sam, household, 15000, Date.today().addDays(-100), 'IRA (QCD)', 'One-time'));
        gifts.add(gift(sam, household, 300, Date.today().addDays(-120), 'Check', 'One-time'));
        insert gifts;

        Campaign appeal = new Campaign(
            Name = 'Year-End Appeal',
            Type = 'Direct Mail',
            StartDate = Date.today().addDays(-10)
        );
        Campaign gala = new Campaign(Name = 'Gala', Type = 'Event', StartDate = Date.today().addDays(-20));
        insert new List<Campaign>{ appeal, gala };
        insert new List<CampaignMember>{
            new CampaignMember(CampaignId = appeal.Id, ContactId = pat.Id, Status = 'Sent'),
            new CampaignMember(CampaignId = appeal.Id, ContactId = sam.Id, Status = 'Sent'),
            new CampaignMember(CampaignId = gala.Id, ContactId = pat.Id, Status = 'Sent')
        };
        insert new Task(
            WhoId = pat.Id,
            WhatId = household.Id,
            Subject = 'Thank-you call',
            TaskSubtype = 'Call',
            Status = 'Completed',
            ActivityDate = Date.today().addDays(-3)
        );
    }

    static Opportunity gift(Contact c, Account a, Decimal amount, Date d, String method, String giftType) {
        return new Opportunity(
            Name = giftType + ' ' + amount,
            AccountId = a.Id,
            Primary_Contact__c = c.Id,
            Amount = amount,
            CloseDate = d,
            StageName = 'Closed Won',
            Payment_Method__c = method,
            Gift_Type__c = giftType
        );
    }

    static Account household() {
        return [SELECT Id FROM Account WHERE Name = 'Test Household' LIMIT 1];
    }
    static Contact pat() {
        return [SELECT Id, AccountId FROM Contact WHERE FirstName = 'Pat' LIMIT 1];
    }

    @IsTest
    static void householdBringsMembersAddressesAndInteractions() {
        System.runAs(Donor360TestUsers.agent()) {
            Donor360HouseholdController.Household h = Donor360HouseholdController.getHousehold(household().Id);

            Assert.areEqual(2, h.members.size());
            Decimal total = 0;
            for (Donor360HouseholdController.Member m : h.members) {
                total += m.lifetimeGiving;
            }
            Assert.areEqual(12 * 25 + 5000 + 100 + 250 + 15000 + 300, total);

            // Primary (billing = Pat's mailing), Sam's own address, Pat's seasonal address.
            Assert.areEqual(3, h.addresses.size());
            Map<String, Donor360HouseholdController.HouseholdAddress> byStreet = new Map<String, Donor360HouseholdController.HouseholdAddress>();
            for (Donor360HouseholdController.HouseholdAddress a : h.addresses) {
                byStreet.put(a.street, a);
            }
            Assert.isTrue(byStreet.get('1 Main St').isPrimary);
            Assert.areEqual('Active', byStreet.get('1 Main St').mailStatus);
            Assert.isTrue(byStreet.get('1 Main St').residents.contains('Pat Giver'));
            Assert.areEqual('Opted Out', byStreet.get('5 College Ave').mailStatus);
            Assert.areEqual('Paused', byStreet.get('9 Lake Rd').mailStatus);
            Assert.areEqual('Quarterly', h.mailFrequency);

            // One direct-mail appeal (not the event) plus the landline call.
            Set<String> kinds = new Set<String>();
            for (Donor360HouseholdController.Interaction i : h.interactions) {
                kinds.add(i.kind);
                if (i.kind == 'mail') {
                    Assert.areEqual('Year-End Appeal', i.title);
                    Assert.isTrue(i.body.contains('Sam Giver'));
                }
            }
            Assert.areEqual(2, h.interactions.size());
            Assert.isTrue(kinds.containsAll(new Set<String>{ 'mail', 'call' }));
        }
    }

    @IsTest
    static void householdWithoutLandlineShowsOnlyMail() {
        Account a = household();
        a.Phone = null;
        update a;
        System.runAs(Donor360TestUsers.agent()) {
            Donor360HouseholdController.Household h = Donor360HouseholdController.getHousehold(a.Id);
            for (Donor360HouseholdController.Interaction i : h.interactions) {
                Assert.areEqual('mail', i.kind, 'no landline, no calls');
            }
        }
    }

    @IsTest
    static void myWorkShowsOnlyMyPhoneEmailAndChatCases() {
        User agent = Donor360TestUsers.agent();
        System.runAs(agent) {
            Contact c = pat();
            insert new List<Case>{
                new Case(ContactId = c.Id, Subject = 'Phone case', Origin = 'Phone', Status = 'New', Priority = 'High'),
                new Case(ContactId = c.Id, Subject = 'Chat case', Origin = 'Chat', Status = 'Closed'),
                new Case(ContactId = c.Id, Subject = 'Web case', Origin = 'Web', Status = 'New')
            };
            insert new Task(
                Subject = 'Overdue follow-up',
                WhoId = c.Id,
                ActivityDate = Date.today().addDays(-1),
                Status = 'Not Started'
            );

            Donor360MyWorkController.MyWork w = Donor360MyWorkController.getMyWork();
            Assert.areEqual(2, w.cases.size(), 'web cases are not part of My Work');
            Assert.isFalse(w.cases[0].isClosed, 'open cases come first');
            Assert.areEqual('Pat Giver', w.cases[0].contactName);
            Assert.areEqual(1, w.tasks.size());
            Assert.isTrue(w.tasks[0].overdue);
        }
    }

    @IsTest
    static void mockTransactionsMirrorGifts() {
        System.runAs(Donor360TestUsers.agent()) {
            List<Donor360TransactionService.PaymentTransaction> rows = Donor360TransactionService.getTransactions(
                pat().Id,
                null
            );
            Integer charges = 0;
            Set<String> processors = new Set<String>();
            for (Donor360TransactionService.PaymentTransaction t : rows) {
                if (t.type == 'Charge' && t.status != 'Failed') {
                    charges++;
                }
                processors.add(t.processor);
                if (t.status != 'Failed') {
                    Assert.areEqual(t.amount - t.fee, t.net, 'net is amount minus fee');
                } else {
                    Assert.areEqual(0, t.net, 'a failed charge moves no money');
                }
                Assert.isTrue(t.reference.startsWith('RCPT-'));
            }
            Assert.areEqual(14, charges, 'one successful charge per gift');
            Assert.isTrue(
                processors.containsAll(new Set<String>{ 'Card processor', 'Brokerage transfer', 'ACH network' })
            );

            List<Donor360TransactionService.PaymentTransaction> again = Donor360TransactionService.getTransactions(
                pat().Id,
                null
            );
            Assert.areEqual(rows.size(), again.size(), 'mock data is deterministic');
        }
    }

    @IsTest
    static void mockTransactionsCoverEveryMethod() {
        // Sam's gifts hit the DAF, IRA and check branches.
        Contact sam = [SELECT Id FROM Contact WHERE FirstName = 'Sam' LIMIT 1];
        System.runAs(Donor360TestUsers.agent()) {
            Set<String> processors = new Set<String>();
            for (
                Donor360TransactionService.PaymentTransaction t : Donor360TransactionService.getTransactions(sam.Id, 5)
            ) {
                processors.add(t.processor);
            }
            Assert.isTrue(processors.containsAll(new Set<String>{ 'DAF grant', 'IRA custodian', 'Lockbox' }));
        }
    }
}
