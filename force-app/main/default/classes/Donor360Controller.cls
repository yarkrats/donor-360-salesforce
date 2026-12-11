/**
 * Donor360Controller
 *
 * Read-only data service for the Donor 360 Lightning Web Components.
 * Everything a component can get from Lightning Data Service (a single
 * record's fields) it gets there; this class only does what LDS can't:
 * aggregates across gifts, and one merged timeline across several objects.
 *
 * Security: "with sharing" + WITH USER_MODE means the running user only
 * sees records and fields they already have access to.
 */
public with sharing class Donor360Controller {
    private static final Integer YEARS_IN_CHART = 8;

    // ------------------------------------------------------------------
    // Giving summary
    // ------------------------------------------------------------------

    public class GivingSummary {
        @AuraEnabled
        public Decimal lifetime = 0;
        @AuraEnabled
        public Decimal ytd = 0;
        @AuraEnabled
        public Integer giftCount = 0;
        @AuraEnabled
        public Decimal averageGift = 0;
        @AuraEnabled
        public Integer consecutiveYears = 0;
        @AuraEnabled
        public Integer donorSinceYear;
        @AuraEnabled
        public Gift lastGift;
        @AuraEnabled
        public Gift largestGift;
        @AuraEnabled
        public List<Bucket> byYear = new List<Bucket>();
        @AuraEnabled
        public List<Bucket> byMethod = new List<Bucket>();
        @AuraEnabled
        public List<Bucket> byProgram = new List<Bucket>();
    }

    public class Gift {
        @AuraEnabled
        public Id id;
        @AuraEnabled
        public Decimal amount;
        @AuraEnabled
        public Date giftDate;
        @AuraEnabled
        public String method;
        @AuraEnabled
        public String program;
        Gift(Opportunity o) {
            id = o.Id;
            amount = o.Amount;
            giftDate = o.CloseDate;
            method = o.Payment_Method__c;
            program = o.Program__r?.Name;
        }
    }

    public class Bucket {
        @AuraEnabled
        public String label;
        @AuraEnabled
        public Decimal amount = 0;
        @AuraEnabled
        public String color;
        Bucket(String label, String color) {
            this.label = label;
            this.color = color;
        }
    }

    @AuraEnabled(cacheable=true)
    public static GivingSummary getGivingSummary(Id contactId) {
        GivingSummary summary = new GivingSummary();
        Integer thisYear = Date.today().year();

        Map<Integer, Bucket> years = new Map<Integer, Bucket>();
        for (Integer y = thisYear - YEARS_IN_CHART + 1; y <= thisYear; y++) {
            years.put(y, new Bucket(String.valueOf(y), null));
        }
        Map<String, Bucket> methods = new Map<String, Bucket>();
        Map<String, Bucket> programs = new Map<String, Bucket>();
        Set<Integer> yearsWithGifts = new Set<Integer>();

        for (Opportunity o : [
            SELECT Id, Amount, CloseDate, Payment_Method__c, Program__r.Name, Program__r.Color__c
            FROM Opportunity
            WHERE Primary_Contact__c = :contactId AND IsWon = TRUE AND Amount != NULL
            WITH USER_MODE
            ORDER BY CloseDate DESC
        ]) {
            Integer y = o.CloseDate.year();
            summary.lifetime += o.Amount;
            summary.giftCount++;
            yearsWithGifts.add(y);
            if (y == thisYear) {
                summary.ytd += o.Amount;
            }
            if (summary.lastGift == null) {
                summary.lastGift = new Gift(o); // ordered newest first
            }
            if (summary.largestGift == null || o.Amount > summary.largestGift.amount) {
                summary.largestGift = new Gift(o);
            }
            if (summary.donorSinceYear == null || y < summary.donorSinceYear) {
                summary.donorSinceYear = y;
            }
            if (years.containsKey(y)) {
                years.get(y).amount += o.Amount;
            }
            add(methods, o.Payment_Method__c == null ? 'Other' : o.Payment_Method__c, null, o.Amount);
            add(
                programs,
                o.Program__r == null ? 'Unrestricted' : o.Program__r.Name,
                o.Program__r == null ? null : o.Program__r.Color__c,
                o.Amount
            );
        }

        if (summary.giftCount > 0) {
            summary.averageGift = (summary.lifetime / summary.giftCount).setScale(0);
        }
        // Count back from this year (or last year, if they haven't given yet this year).
        Integer y = yearsWithGifts.contains(thisYear) ? thisYear : thisYear - 1;
        while (yearsWithGifts.contains(y)) {
            summary.consecutiveYears++;
            y--;
        }
        summary.byYear = years.values();
        summary.byMethod = sortByAmount(methods.values());
        summary.byProgram = sortByAmount(programs.values());
        return summary;
    }

    private static void add(Map<String, Bucket> buckets, String key, String color, Decimal amount) {
        if (!buckets.containsKey(key)) {
            buckets.put(key, new Bucket(key, color));
        }
        buckets.get(key).amount += amount;
    }

    private static List<Bucket> sortByAmount(List<Bucket> buckets) {
        // Simple insertion sort, largest first. Lists here are tiny.
        List<Bucket> sorted = new List<Bucket>();
        for (Bucket b : buckets) {
            Integer i = 0;
            while (i < sorted.size() && sorted[i].amount >= b.amount) {
                i++;
            }
            if (i == sorted.size()) {
                sorted.add(b);
            } else {
                sorted.add(i, b);
            }
        }
        return sorted;
    }

    // ------------------------------------------------------------------
    // Unified timeline: calls, emails, meetings, cases, gifts, campaigns
    // ------------------------------------------------------------------

    public class TimelineItem {
        @AuraEnabled
        public Id recordId;
        @AuraEnabled
        public String kind; // call | email | task | event | case | gift | campaign
        @AuraEnabled
        public String title;
        @AuraEnabled
        public String body;
        @AuraEnabled
        public String who;
        @AuraEnabled
        public Datetime occurredAt;
        @AuraEnabled
        public Boolean upcoming = false;
        TimelineItem(Id recordId, String kind, String title, String body, String who, Datetime occurredAt) {
            this.recordId = recordId;
            this.kind = kind;
            this.title = title;
            this.body = body;
            this.who = who;
            this.occurredAt = occurredAt;
            this.upcoming = occurredAt != null && occurredAt > Datetime.now();
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<TimelineItem> getTimeline(Id contactId, Integer maxItems, Boolean includeRecurringGifts) {
        // Routine monthly gifts can drown out the story, so the component can leave them out.
        String recurringMatch = includeRecurringGifts == true ? 'Recurring' : '';
        Integer lim = (maxItems == null || maxItems <= 0) ? 50 : Math.min(maxItems, 200);
        List<TimelineItem> items = new List<TimelineItem>();

        for (Task t : [
            SELECT Id, Subject, Description, TaskSubtype, ActivityDate, CreatedDate, Owner.Name
            FROM Task
            WHERE WhoId = :contactId
            WITH USER_MODE
            ORDER BY ActivityDate DESC NULLS LAST
            LIMIT :lim
        ]) {
            String kind = t.TaskSubtype == 'Call' ? 'call' : (t.TaskSubtype == 'Email' ? 'email' : 'task');
            Datetime at = t.ActivityDate != null
                ? Datetime.newInstance(t.ActivityDate, Time.newInstance(12, 0, 0, 0))
                : t.CreatedDate;
            items.add(new TimelineItem(t.Id, kind, t.Subject, t.Description, t.Owner.Name, at));
        }
        for (Event e : [
            SELECT Id, Subject, Description, StartDateTime, Owner.Name
            FROM Event
            WHERE WhoId = :contactId
            WITH USER_MODE
            ORDER BY StartDateTime DESC
            LIMIT :lim
        ]) {
            items.add(new TimelineItem(e.Id, 'event', e.Subject, e.Description, e.Owner.Name, e.StartDateTime));
        }
        for (Case c : [
            SELECT Id, CaseNumber, Subject, Description, Status, Origin, CreatedDate, Owner.Name
            FROM Case
            WHERE ContactId = :contactId
            WITH USER_MODE
            ORDER BY CreatedDate DESC
            LIMIT :lim
        ]) {
            String title = 'Case ' + c.CaseNumber + ': ' + c.Subject;
            String body =
                c.Status +
                (c.Origin == null ? '' : ' · via ' + c.Origin) +
                (String.isBlank(c.Description) ? '' : ' · ' + c.Description);
            items.add(new TimelineItem(c.Id, 'case', title, body, c.Owner.Name, c.CreatedDate));
        }
        for (Opportunity o : [
            SELECT Id, Name, Amount, CloseDate, Payment_Method__c, Program__r.Name
            FROM Opportunity
            WHERE
                Primary_Contact__c = :contactId
                AND IsWon = TRUE
                AND (Gift_Type__c != 'Recurring'
                OR Gift_Type__c = :recurringMatch)
            WITH USER_MODE
            ORDER BY CloseDate DESC
            LIMIT :lim
        ]) {
            String body =
                (o.Payment_Method__c == null ? '' : o.Payment_Method__c) +
                (o.Program__r == null ? '' : ' · ' + o.Program__r.Name);
            items.add(
                new TimelineItem(
                    o.Id,
                    'gift',
                    o.Name,
                    body,
                    null,
                    Datetime.newInstance(o.CloseDate, Time.newInstance(9, 0, 0, 0))
                )
            );
        }
        for (CampaignMember m : [
            SELECT Id, CampaignId, Campaign.Name, Campaign.Type, Campaign.StartDate, Status, CreatedDate
            FROM CampaignMember
            WHERE ContactId = :contactId
            WITH USER_MODE
            ORDER BY Campaign.StartDate DESC NULLS LAST
            LIMIT :lim
        ]) {
            Datetime at = m.Campaign.StartDate != null
                ? Datetime.newInstance(m.Campaign.StartDate, Time.newInstance(18, 0, 0, 0))
                : m.CreatedDate;
            items.add(
                new TimelineItem(
                    m.CampaignId,
                    'campaign',
                    m.Campaign.Name,
                    (m.Campaign.Type == null ? '' : m.Campaign.Type + ' · ') + m.Status,
                    null,
                    at
                )
            );
        }

        // Newest first, then trim.
        items.sort(new NewestFirst());
        while (items.size() > lim) {
            items.remove(items.size() - 1);
        }
        return items;
    }

    private class NewestFirst implements Comparator<TimelineItem> {
        public Integer compare(TimelineItem a, TimelineItem b) {
            if (a.occurredAt == b.occurredAt) {
                return 0;
            }
            if (a.occurredAt == null) {
                return 1;
            }
            if (b.occurredAt == null) {
                return -1;
            }
            return a.occurredAt > b.occurredAt ? -1 : 1;
        }
    }

    // ------------------------------------------------------------------
    // Relationship graph: household + Donor_Relationship__c records
    // ------------------------------------------------------------------

    public class GraphNode {
        @AuraEnabled
        public Id id;
        @AuraEnabled
        public String label;
        @AuraEnabled
        public String sublabel;
        @AuraEnabled
        public String type; // donor | person | household | organization
        GraphNode(Id id, String label, String sublabel, String type) {
            this.id = id;
            this.label = label;
            this.sublabel = sublabel;
            this.type = type;
        }
    }

    public class GraphEdge {
        @AuraEnabled
        public Id source;
        @AuraEnabled
        public Id target;
        @AuraEnabled
        public String label;
        GraphEdge(Id source, Id target, String label) {
            this.source = source;
            this.target = target;
            this.label = label;
        }
    }

    public class Graph {
        @AuraEnabled
        public List<GraphNode> nodes = new List<GraphNode>();
        @AuraEnabled
        public List<GraphEdge> edges = new List<GraphEdge>();
    }

    @AuraEnabled(cacheable=true)
    public static Graph getRelationshipGraph(Id contactId) {
        Graph g = new Graph();
        Set<Id> seen = new Set<Id>();

        Contact donor = [
            SELECT Id, Name, Donor_Segment__c, AccountId, Account.Name
            FROM Contact
            WHERE Id = :contactId
            WITH USER_MODE
        ];
        g.nodes.add(new GraphNode(donor.Id, donor.Name, donor.Donor_Segment__c, 'donor'));
        seen.add(donor.Id);

        if (donor.AccountId != null) {
            g.nodes.add(new GraphNode(donor.AccountId, donor.Account.Name, 'Household', 'household'));
            g.edges.add(new GraphEdge(donor.Id, donor.AccountId, 'Member'));
            seen.add(donor.AccountId);
        }

        for (Donor_Relationship__c r : [
            SELECT
                Type__c,
                Notes__c,
                Related_Contact__c,
                Related_Contact__r.Name,
                Related_Contact__r.AccountId,
                Related_Account__c,
                Related_Account__r.Name
            FROM Donor_Relationship__c
            WHERE Contact__c = :contactId
            WITH USER_MODE
            ORDER BY Type__c
        ]) {
            if (r.Related_Contact__c != null && !seen.contains(r.Related_Contact__c)) {
                g.nodes.add(new GraphNode(r.Related_Contact__c, r.Related_Contact__r.Name, r.Type__c, 'person'));
                g.edges.add(new GraphEdge(donor.Id, r.Related_Contact__c, r.Type__c));
                seen.add(r.Related_Contact__c);
                if (donor.AccountId != null && r.Related_Contact__r.AccountId == donor.AccountId) {
                    g.edges.add(new GraphEdge(r.Related_Contact__c, donor.AccountId, 'Member'));
                }
            } else if (r.Related_Account__c != null && !seen.contains(r.Related_Account__c)) {
                g.nodes.add(new GraphNode(r.Related_Account__c, r.Related_Account__r.Name, r.Type__c, 'organization'));
                g.edges.add(new GraphEdge(donor.Id, r.Related_Account__c, r.Type__c));
                seen.add(r.Related_Account__c);
            }
        }
        return g;
    }
}
