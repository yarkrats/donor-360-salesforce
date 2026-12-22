/**
 * Data for the My Work page: the current user's cases and open tasks.
 * Filtering (open vs completed, phone/email/chat) happens in the component,
 * so switching filters is instant.
 * It also saves a finished call, email or chat: the activity and the case status
 * are written together, so either both are saved or neither is.
 */
public with sharing class Donor360MyWorkController {
    public static final Set<String> CHANNELS = new Set<String>{ 'Phone', 'Email', 'Chat' };

    public class CaseRow {
        @AuraEnabled
        public Id id;
        @AuraEnabled
        public String caseNumber;
        @AuraEnabled
        public String subject;
        @AuraEnabled
        public String description;
        @AuraEnabled
        public String status;
        @AuraEnabled
        public String priority;
        @AuraEnabled
        public String channel;
        @AuraEnabled
        public Boolean isClosed;
        @AuraEnabled
        public Id contactId;
        @AuraEnabled
        public String contactName;
        @AuraEnabled
        public Datetime openedAt;
        @AuraEnabled
        public Datetime closedAt;
        /** Created by the inbound simulator, so the page can offer to clear it. */
        @AuraEnabled
        public Boolean simulated;
    }

    public class StatusOption {
        @AuraEnabled
        public String label;
        @AuraEnabled
        public String value;
        @AuraEnabled
        public Boolean isClosed;
    }

    public class TaskRow {
        @AuraEnabled
        public Id id;
        @AuraEnabled
        public String subject;
        @AuraEnabled
        public Date dueDate;
        @AuraEnabled
        public String priority;
        @AuraEnabled
        public Id whoId;
        @AuraEnabled
        public String whoName;
        @AuraEnabled
        public Boolean overdue;
    }

    public class MyWork {
        @AuraEnabled
        public String firstName;
        @AuraEnabled
        public List<CaseRow> cases = new List<CaseRow>();
        @AuraEnabled
        public List<TaskRow> tasks = new List<TaskRow>();
        /** The org's own Case statuses, in picklist order: these are the kanban columns. */
        @AuraEnabled
        public List<StatusOption> statuses = new List<StatusOption>();
    }

    /** A finished call, email or chat, sent up by the engagement modal. */
    public class Engagement {
        @AuraEnabled
        public Id contactId { get; set; }
        @AuraEnabled
        public Id caseId { get; set; }
        @AuraEnabled
        public String channel { get; set; }
        @AuraEnabled
        public Boolean inbound { get; set; }
        @AuraEnabled
        public String subject { get; set; }
        @AuraEnabled
        public String body { get; set; }
        @AuraEnabled
        public Integer durationSeconds { get; set; }
        @AuraEnabled
        public String caseStatus { get; set; }
    }

    @AuraEnabled(cacheable=true)
    public static MyWork getMyWork() {
        MyWork w = new MyWork();
        w.firstName = UserInfo.getFirstName();
        Id me = UserInfo.getUserId();
        for (Case c : [
            SELECT
                Id,
                CaseNumber,
                Subject,
                Description,
                Status,
                Priority,
                Origin,
                SuppliedCompany,
                IsClosed,
                ContactId,
                Contact.Name,
                CreatedDate,
                ClosedDate
            FROM Case
            WHERE OwnerId = :me AND Origin IN :CHANNELS
            WITH USER_MODE
            ORDER BY IsClosed ASC, CreatedDate DESC
            LIMIT 200
        ]) {
            CaseRow r = new CaseRow();
            r.id = c.Id;
            r.caseNumber = c.CaseNumber;
            r.subject = c.Subject;
            r.description = c.Description;
            r.status = c.Status;
            r.priority = c.Priority;
            r.channel = c.Origin;
            r.isClosed = c.IsClosed;
            r.contactId = c.ContactId;
            r.contactName = c.Contact?.Name;
            r.openedAt = c.CreatedDate;
            r.closedAt = c.ClosedDate;
            r.simulated = c.SuppliedCompany == Donor360InboundSimulator.TAG;
            w.cases.add(r);
        }
        for (Task t : [
            SELECT Id, Subject, ActivityDate, Priority, WhoId, Who.Name
            FROM Task
            WHERE OwnerId = :me AND IsClosed = FALSE
            WITH USER_MODE
            ORDER BY ActivityDate ASC NULLS LAST
            LIMIT 50
        ]) {
            TaskRow r = new TaskRow();
            r.id = t.Id;
            r.subject = t.Subject;
            r.dueDate = t.ActivityDate;
            r.priority = t.Priority;
            r.whoId = t.WhoId;
            r.whoName = t.Who?.Name;
            r.overdue = t.ActivityDate != null && t.ActivityDate < Date.today();
            w.tasks.add(r);
        }
        for (CaseStatus s : [SELECT MasterLabel, ApiName, IsClosed FROM CaseStatus ORDER BY SortOrder]) {
            StatusOption o = new StatusOption();
            o.label = s.MasterLabel;
            o.value = s.ApiName;
            o.isClosed = s.IsClosed;
            w.statuses.add(o);
        }
        return w;
    }

    /** Logs the call, email or chat as a completed activity and moves its case, if there is one. */
    @AuraEnabled
    public static Id logEngagement(Engagement engagement) {
        if (engagement == null || engagement.contactId == null || !CHANNELS.contains(engagement.channel)) {
            throw error('Pick a donor and a phone, email or chat channel first.');
        }
        Boolean isCall = engagement.channel == 'Phone';
        Task t = new Task(
            WhoId = engagement.contactId,
            WhatId = engagement.caseId,
            // Subject holds at most 255 characters.
            Subject = ((isCall ? 'Call' : engagement.channel) +
                ': ' +
                (String.isBlank(engagement.subject) ? 'General inquiry' : engagement.subject))
                .left(255),
            Description = engagement.body,
            Status = 'Completed',
            ActivityDate = Date.today(),
            // There is no Chat subtype, so a chat is saved as a plain task.
            TaskSubtype = isCall ? 'Call' : (engagement.channel == 'Email' ? 'Email' : 'Task')
        );
        if (isCall) {
            t.CallType = engagement.inbound == true ? 'Inbound' : 'Outbound';
            t.CallDurationInSeconds = engagement.durationSeconds;
        }
        try {
            insert as user t;
            if (engagement.caseId != null && String.isNotBlank(engagement.caseStatus)) {
                update as user new Case(Id = engagement.caseId, Status = engagement.caseStatus);
            }
        } catch (DmlException e) {
            // An exception that leaves an @AuraEnabled method rolls back the whole transaction.
            throw error(e.getDmlMessage(0));
        }
        return t.Id;
    }

    private static AuraHandledException error(String message) {
        AuraHandledException e = new AuraHandledException(message);
        e.setMessage(message);
        return e;
    }
}
