/**
 * Data for the My Work page: the current user's cases and open tasks.
 * Filtering (open vs completed, phone/email/chat) happens in the component,
 * so switching filters is instant.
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
                Status,
                Priority,
                Origin,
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
            r.status = c.Status;
            r.priority = c.Priority;
            r.channel = c.Origin;
            r.isClosed = c.IsClosed;
            r.contactId = c.ContactId;
            r.contactName = c.Contact?.Name;
            r.openedAt = c.CreatedDate;
            r.closedAt = c.ClosedDate;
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
        return w;
    }
}
