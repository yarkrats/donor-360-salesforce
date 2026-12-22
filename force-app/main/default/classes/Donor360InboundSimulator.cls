/**
 * Stands in for the phone system, the mailbox and the chat widget: each call creates one
 * inbound Case for the current user, about a random donor, as Service Cloud Voice,
 * Email-to-Case or Messaging would. Everything it creates is tagged, so it can be cleared.
 * Delete this class once real channels are connected; My Work itself only reads Cases.
 */
public with sharing class Donor360InboundSimulator {
    /** Stored in Case.SuppliedCompany (Web Company). */
    public static final String TAG = 'Simulated inbound';

    private class Scenario {
        String subject;
        String message;
        String priority;
        Scenario(String subject, String message, String priority) {
            this.subject = subject;
            this.message = message;
            this.priority = priority;
        }
    }

    private static final Map<String, List<Scenario>> SCENARIOS = new Map<String, List<Scenario>>{
        'Phone' => new List<Scenario>{
            new Scenario('Increase monthly gift', 'I would like to raise my monthly gift. Can you help me?', 'Medium'),
            new Scenario(
                'Card declined on last gift',
                'My bank says the last gift was declined. What happened?',
                'High'
            ),
            new Scenario('Gift in memory of a friend', 'I want to make a gift in memory of a friend.', 'Medium'),
            new Scenario('Update mailing address', 'We just moved, so I need to change our address.', 'Low')
        },
        'Email' => new List<Scenario>{
            new Scenario(
                'Year-end tax receipt',
                'Hello, could you send me a receipt for all of my gifts this year? My accountant needs it. Thank you!',
                'Medium'
            ),
            new Scenario(
                'Employer matching gift',
                'Hi, my employer matches donations. Which form do you need from me, and is there a deadline?',
                'Medium'
            ),
            new Scenario(
                'Stock transfer instructions',
                'Hello, I plan to give shares before year-end. Please send your brokerage details as soon as you can.',
                'High'
            ),
            new Scenario('Fewer newsletters', 'Hi, could I get the newsletter quarterly instead of monthly?', 'Low')
        },
        'Chat' => new List<Scenario>{
            new Scenario('Gift charged twice', 'Hi! I think my gift was charged twice today.', 'High'),
            new Scenario('Volunteer sign-up', 'Hey, are there any volunteer shifts open this month?', 'Low'),
            new Scenario('Where does my gift go?', 'Hi, can I choose which program my gift supports?', 'Medium'),
            new Scenario('Gala tickets', 'Hello! Are there still seats for the gala?', 'Low')
        }
    };

    /** Creates one inbound case and returns its Id. */
    @AuraEnabled
    public static Id simulateInbound(String channel) {
        List<Scenario> scenarios = SCENARIOS.get(channel);
        if (scenarios == null) {
            throw error('Channel must be Phone, Email or Chat.');
        }
        // Donors only, so the org's own sample contacts don't call in, and only those the agent
        // can answer: a caller has a phone number and a writer has an email address.
        List<Contact> donors = new List<Contact>();
        for (Contact c : [
            SELECT Id, Phone, MobilePhone, Email
            FROM Contact
            WHERE Donor_Status__c != NULL
            WITH USER_MODE
            LIMIT 100
        ]) {
            if (
                channel == 'Chat' ||
                (channel == 'Phone' && (c.Phone != null || c.MobilePhone != null)) ||
                (channel == 'Email' &&
                c.Email != null)
            ) {
                donors.add(c);
            }
        }
        if (donors.isEmpty()) {
            throw error('No donor has the contact details for this channel. Load the demo data first.');
        }
        Contact donor = donors[random(donors.size())];
        Scenario s = scenarios[random(scenarios.size())];
        Case c = new Case(
            ContactId = donor.Id,
            // No AccountId: Salesforce fills it in from the contact, and agents can't edit it.
            Subject = s.subject,
            Description = s.message,
            Priority = s.priority,
            Origin = channel,
            Status = 'New',
            SuppliedCompany = TAG
        );
        try {
            insert as user c;
        } catch (DmlException e) {
            throw error(e.getDmlMessage(0));
        }
        return c.Id;
    }

    /** Deletes the current user's simulated cases and the activities logged on them. Returns the case count. */
    @AuraEnabled
    public static Integer clearSimulated() {
        List<Case> cases = [
            SELECT Id
            FROM Case
            WHERE OwnerId = :UserInfo.getUserId() AND SuppliedCompany = :TAG
            WITH USER_MODE
            LIMIT 1000
        ];
        List<Task> activities = [SELECT Id FROM Task WHERE WhatId IN :cases WITH USER_MODE];
        // System mode on purpose: agents have no Delete permission on Case, and shouldn't need it
        // to tidy up. The queries above limit this to simulated cases the user owns.
        delete activities;
        delete cases;
        return cases.size();
    }

    private static Integer random(Integer size) {
        return Math.mod(Math.abs(Crypto.getRandomInteger()), size);
    }

    private static AuraHandledException error(String message) {
        AuraHandledException e = new AuraHandledException(message);
        e.setMessage(message);
        return e;
    }
}
