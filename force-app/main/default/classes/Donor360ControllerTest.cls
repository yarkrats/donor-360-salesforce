@IsTest
private class Donor360ControllerTest {
    @TestSetup
    static void makeData() {
        // The controller queries WITH USER_MODE, so the running user needs the
        // Donor 360 permission set (field-level security) just like a real agent.
        Donor360TestUsers.agent();

        Account household = new Account(Name = 'Test Household');
        Account employer = new Account(Name = 'Test University');
        insert new List<Account>{ household, employer };

        Contact donor = new Contact(
            FirstName = 'Dana',
            LastName = 'Donor',
            AccountId = household.Id,
            Donor_Segment__c = 'Major Gift'
        );
        Contact spouse = new Contact(FirstName = 'Sam', LastName = 'Donor', AccountId = household.Id);
        insert new List<Contact>{ donor, spouse };

        Program__c water = new Program__c(Name = 'Clean Water', Color__c = '#0176D3');
        insert water;

        Integer y = Date.today().year();
        insert new List<Opportunity>{
            gift(donor.Id, household.Id, water.Id, 100, Date.newInstance(y, 1, 15), 'Credit Card'),
            gift(donor.Id, household.Id, water.Id, 5000, Date.newInstance(y - 1, 6, 1), 'Securities'),
            gift(donor.Id, household.Id, null, 250, Date.newInstance(y - 2, 3, 1), null),
            gift(donor.Id, household.Id, null, 75, Date.newInstance(y - 5, 3, 1), 'Check')
        };

        insert new List<Donor_Relationship__c>{
            new Donor_Relationship__c(Contact__c = donor.Id, Related_Contact__c = spouse.Id, Type__c = 'Spouse'),
            new Donor_Relationship__c(Contact__c = donor.Id, Related_Account__c = employer.Id, Type__c = 'Employer')
        };

        insert new Task(
            WhoId = donor.Id,
            Subject = 'Thank-you call',
            TaskSubtype = 'Call',
            ActivityDate = Date.today().addDays(-2),
            Status = 'Completed'
        );
        insert new Task(WhoId = donor.Id, Subject = 'Send report', ActivityDate = null, Status = 'Not Started');
        insert new Event(
            WhoId = donor.Id,
            Subject = 'Lunch',
            StartDateTime = Datetime.now().addDays(7),
            EndDateTime = Datetime.now().addDays(7).addHours(1)
        );
        insert new Case(ContactId = donor.Id, Subject = 'Receipt request', Origin = 'Phone', Status = 'New');

        Campaign gala = new Campaign(
            Name = 'Spring Gala',
            Type = 'Event',
            StartDate = Date.today().addDays(-30),
            IsActive = true
        );
        insert gala;
        insert new CampaignMember(CampaignId = gala.Id, ContactId = donor.Id, Status = 'Sent');

        insert new List<Interaction__c>{
            new Interaction__c(
                Contact__c = donor.Id,
                Name = 'Year-end appeal',
                Type__c = 'Appeal',
                Channel__c = 'Email Outbound',
                Source_System__c = 'Marketing Platform',
                Occurred_At__c = Datetime.now().addDays(-1)
            ),
            new Interaction__c(Contact__c = donor.Id, Name = 'No type or date', Type__c = null)
        };
    }

    static Opportunity gift(Id contactId, Id accountId, Id programId, Decimal amount, Date d, String method) {
        return new Opportunity(
            Name = 'Gift ' + amount,
            AccountId = accountId,
            Primary_Contact__c = contactId,
            Program__c = programId,
            Amount = amount,
            CloseDate = d,
            StageName = 'Closed Won',
            Payment_Method__c = method
        );
    }

    static Id donorId() {
        return [SELECT Id FROM Contact WHERE FirstName = 'Dana' LIMIT 1].Id;
    }

    @IsTest
    static void givingSummaryRollsUpGifts() {
        System.runAs(Donor360TestUsers.agent()) {
            Test.startTest();
            Donor360Controller.GivingSummary s = Donor360Controller.getGivingSummary(donorId());
            Test.stopTest();

            Assert.areEqual(5425, s.lifetime, 'lifetime should sum all won gifts');
            Assert.areEqual(100, s.ytd, 'ytd should only count this year');
            Assert.areEqual(4, s.giftCount);
            Assert.areEqual(3, s.consecutiveYears, 'this year, last year and the year before');
            Assert.areEqual(5000, s.largestGift.amount);
            Assert.areEqual(100, s.lastGift.amount);
            Assert.areEqual('Clean Water', s.lastGift.program);
            Assert.areEqual(Date.today().year() - 5, s.donorSinceYear);
            Assert.areEqual(8, s.byYear.size());
            Assert.areEqual('Securities', s.byMethod[0].label, 'methods sorted largest first');
            Assert.areEqual('Clean Water', s.byProgram[0].label);
            Assert.areEqual('#0176D3', s.byProgram[0].color);
        }
    }

    @IsTest
    static void givingSummaryHandlesNoGifts() {
        System.runAs(Donor360TestUsers.agent()) {
            Contact c = new Contact(LastName = 'Newbie');
            insert c;
            Donor360Controller.GivingSummary s = Donor360Controller.getGivingSummary(c.Id);
            Assert.areEqual(0, s.lifetime);
            Assert.areEqual(0, s.consecutiveYears);
            Assert.isNull(s.lastGift);
        }
    }

    @IsTest
    static void timelineMergesAllChannelsNewestFirst() {
        System.runAs(Donor360TestUsers.agent()) {
            List<Donor360Controller.TimelineItem> items = Donor360Controller.getTimeline(donorId(), null, true);

            Set<String> kinds = new Set<String>();
            for (Donor360Controller.TimelineItem i : items) {
                kinds.add(i.kind);
            }
            Assert.isTrue(
                kinds.containsAll(new Set<String>{ 'call', 'task', 'case', 'gift', 'campaign', 'interaction' }),
                'got ' + kinds
            );
            Assert.isFalse(kinds.contains('event'), 'meetings are left out of the timeline');
            for (Integer i = 1; i < items.size(); i++) {
                if (items[i].occurredAt != null && items[i - 1].occurredAt != null) {
                    Assert.isTrue(items[i - 1].occurredAt >= items[i].occurredAt, 'not sorted');
                }
            }

            List<Donor360Controller.TimelineItem> trimmed = Donor360Controller.getTimeline(donorId(), 3, false);
            Assert.areEqual(3, trimmed.size());
        }
    }

    @IsTest
    static void timelineMarksExternalInteractions() {
        System.runAs(Donor360TestUsers.agent()) {
            Map<String, Donor360Controller.TimelineItem> external = new Map<String, Donor360Controller.TimelineItem>();
            for (Donor360Controller.TimelineItem i : Donor360Controller.getTimeline(donorId(), null, true)) {
                Assert.areEqual(i.kind == 'interaction', i.isExternal, 'only Interaction__c records are external');
                if (i.isExternal) {
                    external.put(i.title, i);
                }
            }
            Assert.areEqual(2, external.size());

            Donor360Controller.TimelineItem appeal = external.get('Year-end appeal');
            Assert.areEqual('Appeal', appeal.interactionType);
            Assert.areEqual('Email Outbound', appeal.channel);
            Assert.areEqual('Marketing Platform', appeal.who);

            Donor360Controller.TimelineItem bare = external.get('No type or date');
            Assert.areEqual('Interaction', bare.interactionType, 'Interaction is the default type');
            Assert.isNotNull(bare.occurredAt, 'falls back to the created date');
        }
    }

    @IsTest
    static void timelineFormulasDriveTimeWarp() {
        Map<String, Interaction__c> byName = new Map<String, Interaction__c>();
        for (Interaction__c x : [SELECT Name, Timeline_Label__c, Timeline_Icon__c FROM Interaction__c]) {
            byName.put(x.Name, x);
        }
        Assert.areEqual('/resource/Interaction_Appeal', byName.get('Year-end appeal').Timeline_Icon__c);
        Assert.areEqual('/resource/Interaction_Default', byName.get('No type or date').Timeline_Icon__c);
        Assert.isTrue(byName.get('Year-end appeal').Timeline_Label__c.endsWith(' Year-end appeal'));
    }

    @IsTest
    static void graphIncludesHouseholdAndRelationships() {
        System.runAs(Donor360TestUsers.agent()) {
            Donor360Controller.Graph g = Donor360Controller.getRelationshipGraph(donorId());

            Map<String, Integer> byType = new Map<String, Integer>();
            for (Donor360Controller.GraphNode n : g.nodes) {
                byType.put(n.type, (byType.containsKey(n.type) ? byType.get(n.type) : 0) + 1);
            }
            Assert.areEqual(1, byType.get('donor'));
            Assert.areEqual(1, byType.get('household'));
            Assert.areEqual(1, byType.get('person'));
            Assert.areEqual(1, byType.get('organization'));
            // donor->household, donor->spouse, spouse->household, donor->employer
            Assert.areEqual(4, g.edges.size());
        }
    }

    static Id householdId() {
        return [SELECT Id FROM Account WHERE Name = 'Test Household' LIMIT 1].Id;
    }

    @IsTest
    static void givingSummaryRollsUpWholeHousehold() {
        System.runAs(Donor360TestUsers.agent()) {
            Donor360Controller.GivingSummary s = Donor360Controller.getGivingSummary(householdId());
            Assert.areEqual(5425, s.lifetime, 'household total is every gift on the household');
            Assert.areEqual(8, s.byYearDetail.size(), 'one detail per year in the chart');
            Donor360Controller.YearDetail lastYear = s.byYearDetail[6];
            Assert.areEqual(String.valueOf(Date.today().year() - 1), lastYear.label);
            Assert.areEqual('Securities', lastYear.byMethod[0].label);
            Assert.areEqual(5000, lastYear.byProgram[0].amount);
        }
    }

    @IsTest
    static void householdGraphPutsMembersUnderHousehold() {
        System.runAs(Donor360TestUsers.agent()) {
            Donor360Controller.Graph g = Donor360Controller.getRelationshipGraph(householdId());
            Map<String, Integer> byType = new Map<String, Integer>();
            for (Donor360Controller.GraphNode n : g.nodes) {
                byType.put(n.type, (byType.containsKey(n.type) ? byType.get(n.type) : 0) + 1);
            }
            Assert.areEqual(1, byType.get('household'));
            Assert.areEqual(2, byType.get('person'));
            Assert.areEqual(1, byType.get('organization'), 'the employer of a member');
            Assert.isNull(byType.get('donor'));
            // household->2 members, member->employer
            Assert.areEqual(3, g.edges.size());
        }
    }
}
