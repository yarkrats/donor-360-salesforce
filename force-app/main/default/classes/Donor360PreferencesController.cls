/**
 * Donor360PreferencesController
 *
 * Reads and saves how people want to be contacted, down to each phone number
 * and email address (Contact_Point__c).
 *
 * The standard fields (Contact.Email, MobilePhone, Phone, HomePhone and
 * Account.Phone) stay in use everywhere else in Salesforce, so:
 *  - a value that only exists in a standard field still shows up here, as
 *    "Unverified", and gets its own record the first time anything is saved;
 *  - changing or removing a value here updates the standard field that held it.
 *
 * The person-level switches (Do Not Call and so on) are ordinary fields. The
 * component saves those with Lightning Data Service, not with this class.
 */
public with sharing class Donor360PreferencesController {
    private static final String PHONE = 'Phone';
    private static final String EMAIL = 'Email';
    private static final Map<String, SObjectField> CONTACT_FIELD_BY_LABEL = new Map<String, SObjectField>{
        'Mobile' => Contact.MobilePhone,
        'Work' => Contact.Phone,
        'Home' => Contact.HomePhone
    };

    /** A person or a household, with every phone and email that belongs to it. */
    public class Owner {
        @AuraEnabled
        public Id id;
        @AuraEnabled
        public String name;
        @AuraEnabled
        public Boolean isHousehold = false;
        @AuraEnabled
        public String preferredChannel;
        @AuraEnabled
        public Boolean doNotCall = false;
        @AuraEnabled
        public Boolean emailOptOut = false;
        @AuraEnabled
        public Boolean doNotMail = false;
        @AuraEnabled
        public String mailStatus;
        @AuraEnabled
        public String mailFrequency;
        @AuraEnabled
        public List<Point> points = new List<Point>();
    }

    /** One phone or email. Used both ways: returned to the component and sent back to save. */
    public class Point {
        /** Identifies the phone or email even before it has a record. Blank for a new one. */
        @AuraEnabled
        public String key { get; set; }
        @AuraEnabled
        public String type { get; set; }
        @AuraEnabled
        public String value { get; set; }
        @AuraEnabled
        public String label { get; set; }
        @AuraEnabled
        public String status { get; set; }
        @AuraEnabled
        public Boolean isPrimary { get; set; }
        @AuraEnabled
        public List<String> okFor { get; set; }
        @AuraEnabled
        public String bestTime { get; set; }
        @AuraEnabled
        public String note { get; set; }
        @AuraEnabled
        public Date statusChanged { get; set; }
    }

    // ------------------------------------------------------------------
    // Read
    // ------------------------------------------------------------------

    /** A contact returns one owner; an account returns the household, then each member. */
    @AuraEnabled(cacheable=true)
    public static List<Owner> getPreferences(Id recordId) {
        List<Owner> owners = new List<Owner>();
        Id accountId;
        if (recordId.getSobjectType() == Account.SObjectType) {
            accountId = recordId;
            Account a = getAccount(accountId);
            Owner h = new Owner();
            h.id = a.Id;
            h.name = a.Name;
            h.isHousehold = true;
            h.mailStatus = a.Direct_Mail_Status__c;
            h.mailFrequency = a.Mail_Frequency__c;
            h.points = toPoints(allPoints(a, trackedPoints(new Set<Id>{ a.Id }).get(a.Id)));
            owners.add(h);
        }

        Map<Id, Contact> people = new Map<Id, Contact>(
            [
                SELECT
                    Id,
                    Name,
                    Email,
                    Phone,
                    MobilePhone,
                    HomePhone,
                    Preferred_Channel__c,
                    DoNotCall,
                    HasOptedOutOfEmail,
                    Do_Not_Mail__c
                FROM Contact
                WHERE Id = :recordId OR (AccountId = :accountId AND AccountId != NULL)
                WITH USER_MODE
                ORDER BY Birthdate ASC NULLS LAST, Name
            ]
        );
        Map<Id, List<Contact_Point__c>> tracked = trackedPoints(people.keySet());
        for (Contact c : people.values()) {
            Owner o = new Owner();
            o.id = c.Id;
            o.name = c.Name;
            o.preferredChannel = c.Preferred_Channel__c;
            o.doNotCall = c.DoNotCall;
            o.emailOptOut = c.HasOptedOutOfEmail;
            o.doNotMail = c.Do_Not_Mail__c;
            o.points = toPoints(allPoints(c, tracked.get(c.Id)));
            owners.add(o);
        }
        return owners;
    }

    // ------------------------------------------------------------------
    // Write
    // ------------------------------------------------------------------

    /** Add a phone or email (blank key) or change an existing one. */
    @AuraEnabled
    public static void savePoint(Id ownerId, Point input) {
        if (input == null || String.isBlank(input.value)) {
            throw problem('Enter a phone number or email address.');
        }
        SObject owner = getOwner(ownerId);
        List<Contact_Point__c> points = allPoints(owner, trackedPoints(new Set<Id>{ ownerId }).get(ownerId));

        Contact_Point__c target;
        if (String.isBlank(input.key)) {
            target = newPoint(ownerId, input.type);
            points.add(target);
        } else {
            target = findPoint(points, input.key);
        }
        String oldValue = valueOf(target);
        String oldStatus = String.isBlank(input.key) ? null : target.Status__c;
        Boolean wasPrimary = target.Is_Primary__c;

        String value = input.value.trim();
        if (target.Type__c == EMAIL) {
            target.Email__c = value;
        } else {
            target.Phone__c = value;
            if (normalize(PHONE, value).length() < 7) {
                throw problem('That phone number looks too short.');
            }
        }
        for (Contact_Point__c p : points) {
            if (p !== target && matchKey(p) == matchKey(target)) {
                throw problem(value + ' is already on the list.');
            }
        }
        target.Label__c = input.label;
        target.Status__c = String.isBlank(input.status) ? 'Unverified' : input.status;
        target.OK_For__c = input.okFor == null ? null : String.join(input.okFor, ';');
        target.Best_Time__c = input.bestTime;
        target.Note__c = input.note;
        if (target.Status__c != oldStatus) {
            target.Status_Changed__c = Date.today();
        }

        // Exactly one primary per type: the newly chosen one, else whichever was primary before.
        if (input.isPrimary == true || !hasPrimary(points, target.Type__c)) {
            for (Contact_Point__c p : points) {
                if (p.Type__c == target.Type__c) {
                    p.Is_Primary__c = p === target;
                }
            }
        }

        try {
            upsert as user points;
            updateStandardFields(owner, target, oldValue, target.Is_Primary__c && !wasPrimary);
        } catch (DmlException e) {
            throw problem(e.getDmlMessage(0));
        }
    }

    /** Remove a phone or email, and clear it from any standard field that held it. */
    @AuraEnabled
    public static void deletePoint(Id ownerId, String key) {
        SObject owner = getOwner(ownerId);
        List<Contact_Point__c> points = allPoints(owner, trackedPoints(new Set<Id>{ ownerId }).get(ownerId));
        Contact_Point__c target = findPoint(points, key);
        String oldValue = valueOf(target);
        points.remove(points.indexOf(target));

        // The next one in line becomes primary, unless we can't use it.
        Contact_Point__c promoted;
        if (target.Is_Primary__c) {
            for (Contact_Point__c p : points) {
                if (p.Type__c == target.Type__c && p.Status__c != 'Opted Out' && p.Status__c != 'Invalid') {
                    p.Is_Primary__c = true;
                    promoted = p;
                    break;
                }
            }
        }

        try {
            upsert as user points;
            if (target.Id != null) {
                delete as user target;
            }
            setText(target, null);
            updateStandardFields(owner, target, oldValue, false);
            if (promoted != null) {
                updateStandardFields(owner, promoted, valueOf(promoted), true);
            }
        } catch (DmlException e) {
            throw problem(e.getDmlMessage(0));
        }
    }

    // ------------------------------------------------------------------
    // Standard fields <-> contact points
    // ------------------------------------------------------------------

    /** Records we already have, plus an unsaved one for each standard-field value without a record. */
    private static List<Contact_Point__c> allPoints(SObject owner, List<Contact_Point__c> tracked) {
        List<Contact_Point__c> points = tracked == null ? new List<Contact_Point__c>() : tracked;
        if (owner instanceof Contact) {
            Contact c = (Contact) owner;
            addIfMissing(points, c.Id, PHONE, 'Mobile', c.MobilePhone);
            addIfMissing(points, c.Id, PHONE, 'Work', c.Phone);
            addIfMissing(points, c.Id, PHONE, 'Home', c.HomePhone);
            addIfMissing(points, c.Id, EMAIL, null, c.Email);
        } else {
            Account a = (Account) owner;
            addIfMissing(points, a.Id, PHONE, 'Home', a.Phone);
        }
        return points;
    }

    private static void addIfMissing(
        List<Contact_Point__c> points,
        Id ownerId,
        String type,
        String label,
        String value
    ) {
        if (String.isBlank(value)) {
            return;
        }
        Contact_Point__c candidate = newPoint(ownerId, type);
        setText(candidate, value);
        for (Contact_Point__c p : points) {
            if (matchKey(p) == matchKey(candidate)) {
                return;
            }
        }
        candidate.Label__c = label;
        // Texts need a clear yes from the donor, so they start switched off.
        candidate.OK_For__c = type == PHONE ? 'Calls' : 'Appeals;Newsletters;Events;Receipts';
        candidate.Is_Primary__c = !hasPrimary(points, type);
        points.add(candidate);
    }

    /**
     * Keep the standard fields in step with one changed phone or email:
     * a field that held the old value gets the new one, a new number fills the
     * matching blank field, and the primary email is always Contact.Email.
     */
    private static void updateStandardFields(
        SObject owner,
        Contact_Point__c point,
        String oldValue,
        Boolean becamePrimary
    ) {
        String type = point.Type__c;
        String newValue = valueOf(point);
        List<SObjectField> fields;
        if (owner instanceof Account) {
            fields = type == PHONE ? new List<SObjectField>{ Account.Phone } : new List<SObjectField>();
        } else {
            fields = type == PHONE ? CONTACT_FIELD_BY_LABEL.values() : new List<SObjectField>{ Contact.Email };
        }

        SObject changes = owner.getSObjectType().newSObject(owner.Id);
        for (SObjectField f : fields) {
            String current = (String) owner.get(f);
            Boolean heldOldValue =
                !String.isBlank(oldValue) &&
                !String.isBlank(current) &&
                normalize(type, current) == normalize(type, oldValue);
            Boolean fillsBlank =
                String.isBlank(current) &&
                newValue != null &&
                (type == EMAIL ||
                owner instanceof Account ||
                CONTACT_FIELD_BY_LABEL.get(point.Label__c) == f);
            Boolean isPrimaryEmail = type == EMAIL && becamePrimary;
            if ((heldOldValue || fillsBlank || isPrimaryEmail) && current != newValue) {
                changes.put(f, newValue);
                owner.put(f, newValue);
            }
        }
        if (changes.getPopulatedFieldsAsMap().keySet().size() > 1) {
            update as user changes;
        }
    }

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------

    private static SObject getOwner(Id ownerId) {
        if (ownerId.getSobjectType() == Account.SObjectType) {
            return getAccount(ownerId);
        }
        return [SELECT Id, Email, Phone, MobilePhone, HomePhone FROM Contact WHERE Id = :ownerId WITH USER_MODE];
    }

    private static Account getAccount(Id accountId) {
        return [
            SELECT Id, Name, Phone, Direct_Mail_Status__c, Mail_Frequency__c
            FROM Account
            WHERE Id = :accountId
            WITH USER_MODE
        ];
    }

    private static Map<Id, List<Contact_Point__c>> trackedPoints(Set<Id> ownerIds) {
        Map<Id, List<Contact_Point__c>> byOwner = new Map<Id, List<Contact_Point__c>>();
        for (Contact_Point__c p : [
            SELECT
                Id,
                Contact__c,
                Household__c,
                Type__c,
                Phone__c,
                Email__c,
                Label__c,
                Status__c,
                Status_Changed__c,
                Is_Primary__c,
                OK_For__c,
                Best_Time__c,
                Note__c
            FROM Contact_Point__c
            WHERE Contact__c IN :ownerIds OR Household__c IN :ownerIds
            WITH USER_MODE
            ORDER BY Is_Primary__c DESC, CreatedDate, Name
        ]) {
            Id ownerId = p.Contact__c == null ? p.Household__c : p.Contact__c;
            if (!byOwner.containsKey(ownerId)) {
                byOwner.put(ownerId, new List<Contact_Point__c>());
            }
            byOwner.get(ownerId).add(p);
        }
        return byOwner;
    }

    private static Contact_Point__c newPoint(Id ownerId, String type) {
        Contact_Point__c p = new Contact_Point__c(Type__c = type, Status__c = 'Unverified', Is_Primary__c = false);
        if (ownerId.getSobjectType() == Account.SObjectType) {
            p.Household__c = ownerId;
        } else {
            p.Contact__c = ownerId;
        }
        return p;
    }

    private static List<Point> toPoints(List<Contact_Point__c> records) {
        List<Point> points = new List<Point>();
        for (Contact_Point__c r : records) {
            Point p = new Point();
            p.key = r.Id == null ? matchKey(r) : (String) r.Id;
            p.type = r.Type__c;
            p.value = valueOf(r);
            p.label = r.Label__c;
            p.status = r.Status__c;
            p.isPrimary = r.Is_Primary__c;
            p.okFor = r.OK_For__c == null ? new List<String>() : r.OK_For__c.split(';');
            p.bestTime = r.Best_Time__c;
            p.note = r.Note__c;
            p.statusChanged = r.Status_Changed__c;
            points.add(p);
        }
        return points;
    }

    /** The key is a record id, or type and value for one that had no record when the page loaded. */
    private static Contact_Point__c findPoint(List<Contact_Point__c> points, String key) {
        for (Contact_Point__c p : points) {
            if ((p.Id != null && (String) p.Id == key) || matchKey(p) == key) {
                return p;
            }
        }
        throw problem('Someone else changed this phone or email. Refresh the page and try again.');
    }

    private static Boolean hasPrimary(List<Contact_Point__c> points, String type) {
        for (Contact_Point__c p : points) {
            if (p.Type__c == type && p.Is_Primary__c) {
                return true;
            }
        }
        return false;
    }

    private static String valueOf(Contact_Point__c p) {
        return p.Type__c == EMAIL ? p.Email__c : p.Phone__c;
    }

    private static void setText(Contact_Point__c p, String value) {
        if (p.Type__c == EMAIL) {
            p.Email__c = value;
        } else {
            p.Phone__c = value;
        }
    }

    private static String matchKey(Contact_Point__c p) {
        return p.Type__c + '|' + normalize(p.Type__c, valueOf(p));
    }

    /** (415) 555-0142, 415.555.0142 and +1 415 555 0142 are the same number. */
    private static String normalize(String type, String value) {
        if (value == null) {
            return '';
        }
        if (type == EMAIL) {
            return value.trim().toLowerCase();
        }
        String digits = value.replaceAll('[^0-9]', '');
        return digits.length() == 11 && digits.startsWith('1') ? digits.substring(1) : digits;
    }

    private static AuraHandledException problem(String message) {
        AuraHandledException e = new AuraHandledException(message);
        e.setMessage(message); // so tests see the real message too
        return e;
    }
}
