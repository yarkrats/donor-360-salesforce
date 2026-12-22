/** My Work: logging a call, email or chat, and the inbound simulator. */
@IsTest
private class Donor360MyWorkTest {
    @TestSetup
    static void makeData() {
        Donor360TestUsers.agent();
        Account a = new Account(Name = 'Test Household');
        insert a;
        insert new List<Contact>{
            new Contact(
                FirstName = 'Pat',
                LastName = 'Giver',
                AccountId = a.Id,
                Donor_Status__c = 'Active Donor',
                Phone = '(555) 555-0101',
                Email = 'pat@example.com'
            ),
            // Not a donor, so never picked.
            new Contact(LastName = 'Sample', Phone = '(555) 555-0102', Email = 'sample@example.com')
        };
    }

    static Donor360MyWorkController.Engagement engagement(String channel, Id caseId) {
        Donor360MyWorkController.Engagement e = new Donor360MyWorkController.Engagement();
        e.contactId = [SELECT Id FROM Contact WHERE LastName = 'Giver' LIMIT 1].Id;
        e.caseId = caseId;
        e.channel = channel;
        e.inbound = true;
        e.subject = 'Receipt';
        e.body = 'Sent it again.';
        e.durationSeconds = 65;
        return e;
    }

    @IsTest
    static void inboundCaseShowsUpInMyWork() {
        System.runAs(Donor360TestUsers.agent()) {
            for (String channel : new List<String>{ 'Phone', 'Email', 'Chat' }) {
                Donor360InboundSimulator.simulateInbound(channel);
            }
            Donor360MyWorkController.MyWork w = Donor360MyWorkController.getMyWork();
            Set<String> channels = new Set<String>();
            for (Donor360MyWorkController.CaseRow r : w.cases) {
                channels.add(r.channel);
                Assert.isTrue(r.simulated);
                Assert.areEqual('New', r.status);
                Assert.areEqual('Pat Giver', r.contactName);
                Assert.isTrue(String.isNotBlank(r.description), 'the donor says something');
            }
            Assert.areEqual(Donor360MyWorkController.CHANNELS, channels);
            Assert.isFalse(w.statuses.isEmpty(), 'kanban needs columns');
        }
    }

    @IsTest
    static void onlyReachableDonorsCallOrWrite() {
        Contact pat = [SELECT Id FROM Contact WHERE LastName = 'Giver'];
        pat.Phone = null;
        update pat;
        System.runAs(Donor360TestUsers.agent()) {
            Assert.isNotNull(Donor360InboundSimulator.simulateInbound('Email'));
            try {
                Donor360InboundSimulator.simulateInbound('Phone');
                Assert.fail('Nobody has a phone number');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('contact details'));
            }
        }
    }

    @IsTest
    static void savingACallLogsItAndClosesTheCase() {
        System.runAs(Donor360TestUsers.agent()) {
            Id caseId = Donor360InboundSimulator.simulateInbound('Phone');
            Donor360MyWorkController.Engagement e = engagement('Phone', caseId);
            e.caseStatus = 'Closed';
            Id taskId = Donor360MyWorkController.logEngagement(e);

            Task t = [
                SELECT Subject, WhatId, TaskSubtype, CallType, CallDurationInSeconds, IsClosed
                FROM Task
                WHERE Id = :taskId
            ];
            Assert.areEqual('Call: Receipt', t.Subject);
            Assert.areEqual(caseId, t.WhatId);
            Assert.areEqual('Call', t.TaskSubtype);
            Assert.areEqual('Inbound', t.CallType);
            Assert.areEqual(65, t.CallDurationInSeconds);
            Assert.isTrue(t.IsClosed);
            Assert.isTrue([SELECT IsClosed FROM Case WHERE Id = :caseId].IsClosed);
        }
    }

    @IsTest
    static void emailAndChatWorkWithoutACase() {
        System.runAs(Donor360TestUsers.agent()) {
            Id email = Donor360MyWorkController.logEngagement(engagement('Email', null));
            Id chat = Donor360MyWorkController.logEngagement(engagement('Chat', null));
            Assert.areEqual('Email', [SELECT TaskSubtype FROM Task WHERE Id = :email].TaskSubtype);
            Assert.areEqual('Chat: Receipt', [SELECT Subject FROM Task WHERE Id = :chat].Subject);
        }
    }

    @IsTest
    static void clearingRemovesOnlySimulatedCases() {
        System.runAs(Donor360TestUsers.agent()) {
            Id simulated = Donor360InboundSimulator.simulateInbound('Chat');
            Donor360MyWorkController.logEngagement(engagement('Chat', simulated));
            insert new Case(Subject = 'Real case', Origin = 'Phone', Status = 'New');

            Assert.areEqual(1, Donor360InboundSimulator.clearSimulated());
            Assert.areEqual('Real case', [SELECT Subject FROM Case].Subject);
            Assert.areEqual(0, [SELECT COUNT() FROM Task]);
        }
    }

    @IsTest
    static void badInputGivesAReadableError() {
        System.runAs(Donor360TestUsers.agent()) {
            try {
                Donor360InboundSimulator.simulateInbound('Fax');
                Assert.fail('Expected an error');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Phone, Email or Chat'));
            }
            try {
                Donor360MyWorkController.logEngagement(engagement('Fax', null));
                Assert.fail('Expected an error');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Pick a donor'));
            }
        }
    }
}
