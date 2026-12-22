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
        @AuraEnabled
        public List<YearDetail> byYearDetail = new List<YearDetail>();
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

    /** Program and payment-method split for one year, so the chart can filter when a bar is clicked. */
    public class YearDetail {
        @AuraEnabled
        public String label;
        @AuraEnabled
        public List<Bucket> byMethod = new List<Bucket>();
        @AuraEnabled
        public List<Bucket> byProgram = new List<Bucket>();
    }

    /**
     * Giving totals for a donor (Contact) or a whole household (Account).
     * A household's numbers are the sum of every gift recorded against it.
     */
    @AuraEnabled(cacheable=true)
    public static GivingSummary getGivingSummary(Id recordId) {
        GivingSummary summary = new GivingSummary();
        Boolean isHousehold = recordId != null && recordId.getSobjectType() == Account.SObjectType;
        Id contactId = isHousehold ? null : recordId;
        Id accountId = isHousehold ? recordId : null;
        Integer thisYear = Date.today().year();

        Map<Integer, Bucket> years = new Map<Integer, Bucket>();
        for (Integer y = thisYear - YEARS_IN_CHART + 1; y <= thisYear; y++) {
            years.put(y, new Bucket(String.valueOf(y), null));
        }
        Map<String, Bucket> methods = new Map<String, Bucket>();
        Map<String, Bucket> programs = new Map<String, Bucket>();
        Map<Integer, Map<String, Bucket>> yearMethods = new Map<Integer, Map<String, Bucket>>();
        Map<Integer, Map<String, Bucket>> yearPrograms = new Map<Integer, Map<String, Bucket>>();
        Set<Integer> yearsWithGifts = new Set<Integer>();

        for (Opportunity o : [
            SELECT Id, Amount, CloseDate, Payment_Method__c, Program__r.Name, Program__r.Color__c
            FROM Opportunity
            WHERE
                ((Primary_Contact__c = :contactId
                AND Primary_Contact__c != NULL)
                OR (AccountId = :accountId
                AND AccountId != NULL))
                AND IsWon = TRUE
                AND Amount != NULL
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
            String method = o.Payment_Method__c == null ? 'Other' : o.Payment_Method__c;
            String program = o.Program__r == null ? 'Unrestricted' : o.Program__r.Name;
            String color = o.Program__r == null ? null : o.Program__r.Color__c;
            add(methods, method, null, o.Amount);
            add(programs, program, color, o.Amount);
            if (years.containsKey(y)) {
                if (!yearMethods.containsKey(y)) {
                    yearMethods.put(y, new Map<String, Bucket>());
                    yearPrograms.put(y, new Map<String, Bucket>());
                }
                add(yearMethods.get(y), method, null, o.Amount);
                add(yearPrograms.get(y), program, color, o.Amount);
            }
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
        for (Integer yr : years.keySet()) {
            YearDetail d = new YearDetail();
            d.label = String.valueOf(yr);
            if (yearMethods.containsKey(yr)) {
                d.byMethod = sortByAmount(yearMethods.get(yr).values());
                d.byProgram = sortByAmount(yearPrograms.get(yr).values());
            }
            summary.byYearDetail.add(d);
        }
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
    // Unified timeline: calls, emails, cases, gifts, campaigns, external interactions
    // ------------------------------------------------------------------

    public class TimelineItem {
        @AuraEnabled
        public Id recordId;
        @AuraEnabled
        public String kind; // call | email | task | case | gift | campaign | interaction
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
        // Only set for Interaction__c, which holds touchpoints from other systems.
        @AuraEnabled
        public Boolean isExternal = false;
        @AuraEnabled
        public String interactionType; // Interaction | Appeal | Document
        @AuraEnabled
        public String channel;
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
        // Meetings (Events) are left out of this timeline by design.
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

        // Touchpoints from other systems. With a real external object this would query Interaction__x.
        for (Interaction__c x : [
            SELECT Id, Name, Type__c, Channel__c, Occurred_At__c, Source_System__c, Details__c, CreatedDate
            FROM Interaction__c
            WHERE Contact__c = :contactId
            WITH USER_MODE
            ORDER BY Occurred_At__c DESC NULLS LAST
            LIMIT :lim
        ]) {
            Datetime at = x.Occurred_At__c == null ? x.CreatedDate : x.Occurred_At__c;
            TimelineItem item = new TimelineItem(x.Id, 'interaction', x.Name, x.Details__c, x.Source_System__c, at);
            item.isExternal = true;
            item.interactionType = x.Type__c == null ? 'Interaction' : x.Type__c;
            item.channel = x.Channel__c;
            items.add(item);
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
    public static Graph getRelationshipGraph(Id recordId) {
        if (recordId != null && recordId.getSobjectType() == Account.SObjectType) {
            return getHouseholdGraph(recordId);
        }
        Id contactId = recordId;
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

    /**
     * Household view: the household on top, its members below it, and the
     * organizations those members are connected to below them.
     */
    private static Graph getHouseholdGraph(Id accountId) {
        Graph g = new Graph();
        Account household = [SELECT Id, Name FROM Account WHERE Id = :accountId WITH USER_MODE];
        g.nodes.add(new GraphNode(household.Id, household.Name, 'Household', 'household'));

        Map<Id, Contact> members = new Map<Id, Contact>(
            [
                SELECT Id, Name, Donor_Segment__c
                FROM Contact
                WHERE AccountId = :accountId
                WITH USER_MODE
                ORDER BY Birthdate ASC NULLS LAST, Name
            ]
        );
        for (Contact c : members.values()) {
            g.nodes.add(new GraphNode(c.Id, c.Name, c.Donor_Segment__c, 'person'));
            g.edges.add(new GraphEdge(household.Id, c.Id, 'Member'));
        }

        Set<Id> seen = new Set<Id>{ household.Id };
        seen.addAll(members.keySet());
        for (Donor_Relationship__c r : [
            SELECT Contact__c, Type__c, Related_Account__c, Related_Account__r.Name
            FROM Donor_Relationship__c
            WHERE Contact__c IN :members.keySet() AND Related_Account__c != NULL
            WITH USER_MODE
            ORDER BY Type__c
        ]) {
            if (!seen.contains(r.Related_Account__c)) {
                g.nodes.add(new GraphNode(r.Related_Account__c, r.Related_Account__r.Name, r.Type__c, 'organization'));
                seen.add(r.Related_Account__c);
            }
            g.edges.add(new GraphEdge(r.Contact__c, r.Related_Account__c, r.Type__c));
        }
        return g;
    }
}
