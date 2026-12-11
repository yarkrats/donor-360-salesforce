@IsTest
private class Donor360PanelsControllerTest {
    @TestSetup
    static void makeData() {
        // The controller queries WITH USER_MODE, so the running user needs the
        // Donor 360 permission set (field-level security) just like a real agent.
        Donor360TestUsers.agent();

        Account household = new Account(Name = 'Panels Household');
        insert household;

        Contact donor = new Contact(
            FirstName = 'Pat',
            LastName = 'Panels',
            AccountId = household.Id,
            MobilePhone = '(415) 555-0100',
            Volunteer_Hours__c = 42
        );
        Contact other = new Contact(
            FirstName = 'Quinn',
            LastName = 'Queue',
            // Contacts without an Account are private to their owner, so the agent user couldn't see this one.
            AccountId = household.Id,
            Phone = '(415) 555-0101'
        );
        insert new List<Contact>{ donor, other };

        Program__c water = new Program__c(Name = 'Clean Water', Color__c = '#0176D3');
        Program__c food = new Program__c(Name = 'Food Security', Color__c = '#06A59A');
        insert new List<Program__c>{ water, food };

        // Enrolled in water; food only appears through a gift.
        insert new Program_Enrollment__c(
            Contact__c = donor.Id,
            Program__c = water.Id,
            Role__c = 'Lead Funder',
            Status__c = 'Active',
            Start_Date__c = Date.newInstance(2014, 3, 1)
        );

        insert new List<Opportunity>{
            gift(donor.Id, household.Id, water.Id, 1000),
            gift(donor.Id, household.Id, water.Id, 500),
            gift(donor.Id, household.Id, food.Id, 4000)
        };

        Campaign run = new Campaign(
            Name = 'Charity Run',
            Event_Type__c = 'Run',
            Program__c = food.Id,
            StartDate = Date.today().addDays(-60),
            IsActive = true
        );
        Campaign dinner = new Campaign(
            Name = 'Salon Dinner',
            Event_Type__c = 'Hosted Event',
            Program__c = water.Id,
            StartDate = Date.today().addDays(-10),
            IsActive = true
        );
        insert new List<Campaign>{ run, dinner };
        insert new List<CampaignMember>{
            new CampaignMember(
                CampaignId = run.Id,
                ContactId = donor.Id,
                Status = 'Responded',
                Event_Role__c = 'Runner',
                Amount_Raised__c = 3200
            ),
            new CampaignMember(
                CampaignId = dinner.Id,
                ContactId = donor.Id,
                Status = 'Responded',
                Event_Role__c = 'Host',
                Is_Host__c = true,
                Amount_Raised__c = 18500
            )
        };

        insert new Case(ContactId = donor.Id, Subject = 'Confirm stock gift', Origin = 'Phone', Status = 'New');
    }

    static Opportunity gift(Id contactId, Id accountId, Id programId, Decimal amount) {
        return new Opportunity(
            Name = 'Gift',
            AccountId = accountId,
            Primary_Contact__c = contactId,
            Program__c = programId,
            Amount = amount,
            StageName = 'Closed Won',
            CloseDate = Date.today().addDays(-5)
        );
    }

    static Contact donor() {
        return [SELECT Id FROM Contact WHERE LastName = 'Panels' LIMIT 1];
    }

    @IsTest
    static void programSummaryRollsUpEnrollmentsGiftsAndEvents() {
        System.runAs(Donor360TestUsers.agent()) {
            Test.startTest();
            Donor360PanelsController.ProgramSummary s = Donor360PanelsController.getProgramSummary(donor().Id);
            Test.stopTest();

            Assert.areEqual(42, s.volunteerHours.intValue());
            Assert.areEqual(2, s.eventsAttended);
            Assert.areEqual(1, s.eventsHosted);
            Assert.areEqual(1, s.racesRun);

            Assert.areEqual(2, s.programs.size(), 'One enrolled program plus one from gifts only');
            // Sorted by total given, largest first.
            Assert.areEqual('Food Security', s.programs[0].name);
            Assert.areEqual(4000, s.programs[0].totalGiven.intValue());
            Assert.areEqual('Donor', s.programs[0].role, 'Gift-only programs default to Donor');
            Assert.areEqual('Clean Water', s.programs[1].name);
            Assert.areEqual(1500, s.programs[1].totalGiven.intValue());
            Assert.areEqual('Lead Funder', s.programs[1].role);
            Assert.areEqual(2014, s.programs[1].sinceYear);

            Assert.areEqual(2, s.events.size());
            Assert.areEqual('Salon Dinner', s.events[0].name, 'Most recent event first');
            Assert.areEqual('Clean Water', s.events[0].programName);
            Assert.isTrue(s.events[0].isHost);
        }
    }

    @IsTest
    static void programSummaryHandlesNullAndEmptyContacts() {
        System.runAs(Donor360TestUsers.agent()) {
            Contact empty = new Contact(LastName = 'Empty');
            insert empty;

            Donor360PanelsController.ProgramSummary none = Donor360PanelsController.getProgramSummary(null);
            Donor360PanelsController.ProgramSummary blank = Donor360PanelsController.getProgramSummary(empty.Id);

            Assert.areEqual(0, none.programs.size());
            Assert.areEqual(0, blank.programs.size());
            Assert.areEqual(0, blank.events.size());
            Assert.areEqual(0, blank.volunteerHours.intValue());
        }
    }

    @IsTest
    static void callQueuePutsPinnedCallerFirstWithOpenCaseReason() {
        System.runAs(Donor360TestUsers.agent()) {
            Contact other = [SELECT Id FROM Contact WHERE LastName = 'Queue' LIMIT 1];
            Id donorId = donor().Id;

            List<Donor360PanelsController.Caller> queue = Donor360PanelsController.getCallQueue(donorId, 2);

            Assert.areEqual(2, queue.size());
            Assert.areEqual(donorId, queue[0].contactId);
            Assert.areEqual('Confirm stock gift', queue[0].reason);
            Assert.areEqual('(415) 555-0100', queue[0].phone, 'Mobile is preferred');
            Assert.areEqual('call', queue[0].channel);
            Assert.areEqual(other.Id, queue[1].contactId);
            Assert.areEqual('General inquiry', queue[1].reason);
        }
    }

    @IsTest
    static void callQueueDefaultsSizeWithoutPinnedCaller() {
        System.runAs(Donor360TestUsers.agent()) {
            List<Donor360PanelsController.Caller> queue = Donor360PanelsController.getCallQueue(null, null);
            Assert.isTrue(queue.size() <= 3);
            Assert.isTrue(queue.size() >= 2, 'Both test contacts have a phone');
        }
    }
}
