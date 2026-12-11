/**
 * Read-only data for the Donor 360 Programs panel and the live-call utility bar.
 * Everything else on the page reads through Lightning Data Service; Apex is used only
 * where we need aggregates (gift totals per program) or a cross-record query (call queue).
 * All queries run WITH USER_MODE so field and object security are enforced.
 */
public with sharing class Donor360PanelsController {
    public class ProgramRow {
        @AuraEnabled
        public Id programId;
        @AuraEnabled
        public String name;
        @AuraEnabled
        public String role;
        @AuraEnabled
        public String status;
        @AuraEnabled
        public Integer sinceYear;
        @AuraEnabled
        public String color;
        @AuraEnabled
        public Decimal totalGiven = 0;
    }

    public class EventRow {
        @AuraEnabled
        public Id campaignId;
        @AuraEnabled
        public String name;
        @AuraEnabled
        public String programName;
        @AuraEnabled
        public String eventType;
        @AuraEnabled
        public String role;
        @AuraEnabled
        public Date eventDate;
        @AuraEnabled
        public Decimal amountRaised;
        @AuraEnabled
        public Boolean isHost;
    }

    public class ProgramSummary {
        @AuraEnabled
        public Decimal volunteerHours = 0;
        @AuraEnabled
        public Integer eventsAttended = 0;
        @AuraEnabled
        public Integer eventsHosted = 0;
        @AuraEnabled
        public Integer racesRun = 0;
        @AuraEnabled
        public List<ProgramRow> programs = new List<ProgramRow>();
        @AuraEnabled
        public List<EventRow> events = new List<EventRow>();
    }

    public class Caller {
        @AuraEnabled
        public Id contactId;
        @AuraEnabled
        public String name;
        @AuraEnabled
        public String phone;
        @AuraEnabled
        public String reason;
        @AuraEnabled
        public String channel;
    }

    @AuraEnabled(cacheable=true)
    public static ProgramSummary getProgramSummary(Id contactId) {
        ProgramSummary summary = new ProgramSummary();
        if (contactId == null) {
            return summary;
        }

        List<Contact> contacts = [SELECT Volunteer_Hours__c FROM Contact WHERE Id = :contactId WITH USER_MODE LIMIT 1];
        if (!contacts.isEmpty() && contacts[0].Volunteer_Hours__c != null) {
            summary.volunteerHours = contacts[0].Volunteer_Hours__c;
        }

        // Programs the donor is enrolled in, keyed by program.
        Map<Id, ProgramRow> byProgram = new Map<Id, ProgramRow>();
        for (Program_Enrollment__c e : [
            SELECT Program__c, Program__r.Name, Program__r.Color__c, Role__c, Status__c, Start_Date__c
            FROM Program_Enrollment__c
            WHERE Contact__c = :contactId AND Program__c != NULL
            WITH USER_MODE
            ORDER BY Start_Date__c ASC NULLS LAST
        ]) {
            if (byProgram.containsKey(e.Program__c)) {
                continue;
            }
            ProgramRow row = new ProgramRow();
            row.programId = e.Program__c;
            row.name = e.Program__r.Name;
            row.color = e.Program__r.Color__c;
            row.role = e.Role__c;
            row.status = e.Status__c;
            row.sinceYear = e.Start_Date__c == null ? null : e.Start_Date__c.year();
            byProgram.put(e.Program__c, row);
        }

        // Won gift totals per program. Programs with gifts but no enrollment still show, as "Donor".
        for (AggregateResult ar : [
            SELECT
                Program__c programId,
                Program__r.Name programName,
                Program__r.Color__c color,
                SUM(Amount) total,
                MIN(CloseDate) firstGift
            FROM Opportunity
            WHERE Primary_Contact__c = :contactId AND IsWon = TRUE AND Program__c != NULL
            WITH USER_MODE
            GROUP BY Program__c, Program__r.Name, Program__r.Color__c
        ]) {
            Id programId = (Id) ar.get('programId');
            ProgramRow row = byProgram.get(programId);
            if (row == null) {
                row = new ProgramRow();
                row.programId = programId;
                row.name = (String) ar.get('programName');
                row.color = (String) ar.get('color');
                row.role = 'Donor';
                row.status = 'Active';
                Date firstGift = (Date) ar.get('firstGift');
                row.sinceYear = firstGift == null ? null : firstGift.year();
                byProgram.put(programId, row);
            }
            Decimal total = (Decimal) ar.get('total');
            row.totalGiven = total == null ? 0 : total;
        }
        summary.programs = sortByTotal(byProgram.values());

        // Events come from standard Campaigns and Campaign Members.
        for (CampaignMember m : [
            SELECT
                CampaignId,
                Campaign.Name,
                Campaign.Program__r.Name,
                Campaign.Event_Type__c,
                Campaign.StartDate,
                Event_Role__c,
                Amount_Raised__c,
                Is_Host__c,
                HasResponded
            FROM CampaignMember
            WHERE ContactId = :contactId
            WITH USER_MODE
            ORDER BY Campaign.StartDate DESC NULLS LAST
            LIMIT 200
        ]) {
            if (m.HasResponded) {
                summary.eventsAttended++;
                if (m.Campaign.Event_Type__c == 'Run') {
                    summary.racesRun++;
                }
            }
            if (m.Is_Host__c) {
                summary.eventsHosted++;
            }
            if (summary.events.size() < 8) {
                EventRow ev = new EventRow();
                ev.campaignId = m.CampaignId;
                ev.name = m.Campaign.Name;
                ev.programName = m.Campaign.Program__r?.Name;
                ev.eventType = m.Campaign.Event_Type__c;
                ev.role = m.Event_Role__c;
                ev.eventDate = m.Campaign.StartDate;
                ev.amountRaised = m.Amount_Raised__c;
                ev.isHost = m.Is_Host__c;
                summary.events.add(ev);
            }
        }
        return summary;
    }

    /**
     * Simulated inbound queue for the live-call demo. If a caller is pinned in the utility bar's
     * settings they ring first; the rest are the most recently updated donors with a phone number.
     */
    @AuraEnabled(cacheable=true)
    public static List<Caller> getCallQueue(Id pinnedContactId, Integer queueSize) {
        Integer size = (queueSize == null || queueSize < 1) ? 3 : Math.min(queueSize, 10);
        List<Contact> ordered = new List<Contact>();
        if (pinnedContactId != null) {
            ordered.addAll(
                [
                    SELECT Id, Name, Phone, MobilePhone, Preferred_Channel__c
                    FROM Contact
                    WHERE Id = :pinnedContactId
                    WITH USER_MODE
                    LIMIT 1
                ]
            );
        }
        ordered.addAll(
            [
                SELECT Id, Name, Phone, MobilePhone, Preferred_Channel__c
                FROM Contact
                WHERE Id != :pinnedContactId AND (Phone != NULL OR MobilePhone != NULL)
                WITH USER_MODE
                ORDER BY LastModifiedDate DESC
                LIMIT :size
            ]
        );

        Set<Id> ids = new Map<Id, Contact>(ordered).keySet();
        Map<Id, String> openCaseSubject = new Map<Id, String>();
        for (Case c : [
            SELECT ContactId, Subject
            FROM Case
            WHERE ContactId IN :ids AND IsClosed = FALSE
            WITH USER_MODE
            ORDER BY CreatedDate DESC
        ]) {
            if (!openCaseSubject.containsKey(c.ContactId)) {
                openCaseSubject.put(c.ContactId, c.Subject);
            }
        }

        List<Caller> queue = new List<Caller>();
        String[] channels = new List<String>{ 'call', 'chat', 'email' };
        for (Contact c : ordered) {
            if (queue.size() >= size) {
                break;
            }
            Caller caller = new Caller();
            caller.contactId = c.Id;
            caller.name = c.Name;
            caller.phone = c.MobilePhone != null ? c.MobilePhone : c.Phone;
            caller.channel = channels[Math.mod(queue.size(), channels.size())];
            String subject = openCaseSubject.get(c.Id);
            caller.reason = subject != null ? subject : 'General inquiry';
            queue.add(caller);
        }
        return queue;
    }

    private static List<ProgramRow> sortByTotal(List<ProgramRow> rows) {
        List<ProgramRow> sorted = new List<ProgramRow>();
        for (ProgramRow r : rows) {
            Integer i = 0;
            while (i < sorted.size() && sorted[i].totalGiven >= r.totalGiven) {
                i++;
            }
            if (i == sorted.size()) {
                sorted.add(r);
            } else {
                sorted.add(i, r);
            }
        }
        return sorted;
    }
}
