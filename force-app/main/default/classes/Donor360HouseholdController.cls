/**
 * Donor360HouseholdController
 *
 * Everything the Household (Account) page needs in one cacheable call:
 * members, every address in the household, direct-mail and phone interactions,
 * and mail preferences. Each household component wires the same method, so
 * Lightning caches one server round trip for the whole page.
 */
public with sharing class Donor360HouseholdController {
    public class Member {
        @AuraEnabled
        public Id id;
        @AuraEnabled
        public String name;
        @AuraEnabled
        public String title;
        @AuraEnabled
        public Decimal age;
        @AuraEnabled
        public String segment;
        @AuraEnabled
        public String status;
        @AuraEnabled
        public String npsCategory;
        @AuraEnabled
        public String email;
        @AuraEnabled
        public String phone;
        @AuraEnabled
        public String preferredChannel;
        @AuraEnabled
        public Boolean doNotMail = false;
        @AuraEnabled
        public Boolean doNotCall = false;
        @AuraEnabled
        public Boolean emailOptOut = false;
        @AuraEnabled
        public Decimal lifetimeGiving = 0;
        @AuraEnabled
        public Date lastGiftDate;
    }

    public class HouseholdAddress {
        @AuraEnabled
        public String key;
        @AuraEnabled
        public String label;
        @AuraEnabled
        public String street;
        @AuraEnabled
        public String city;
        @AuraEnabled
        public String state;
        @AuraEnabled
        public String postalCode;
        @AuraEnabled
        public String country;
        @AuraEnabled
        public Boolean isPrimary = false;
        @AuraEnabled
        public String mailStatus; // Active | Paused | Opted Out
        @AuraEnabled
        public String mailNote;
        @AuraEnabled
        public List<String> residents = new List<String>();
    }

    public class Interaction {
        @AuraEnabled
        public Id recordId;
        @AuraEnabled
        public String kind; // mail | call
        @AuraEnabled
        public String title;
        @AuraEnabled
        public String body;
        @AuraEnabled
        public Date occurredOn;
    }

    public class Household {
        @AuraEnabled
        public Id id;
        @AuraEnabled
        public String name;
        @AuraEnabled
        public String landline;
        @AuraEnabled
        public String directMailStatus;
        @AuraEnabled
        public String mailFrequency;
        @AuraEnabled
        public List<Member> members = new List<Member>();
        @AuraEnabled
        public List<HouseholdAddress> addresses = new List<HouseholdAddress>();
        @AuraEnabled
        public List<Interaction> interactions = new List<Interaction>();
    }

    @AuraEnabled(cacheable=true)
    public static Household getHousehold(Id accountId) {
        Account a = [
            SELECT
                Id,
                Name,
                Phone,
                Direct_Mail_Status__c,
                Mail_Frequency__c,
                BillingStreet,
                BillingCity,
                BillingState,
                BillingPostalCode,
                BillingCountry
            FROM Account
            WHERE Id = :accountId
            WITH USER_MODE
        ];
        Household h = new Household();
        h.id = a.Id;
        h.name = a.Name;
        h.landline = a.Phone;
        h.directMailStatus = String.isBlank(a.Direct_Mail_Status__c) ? 'Active' : a.Direct_Mail_Status__c;
        h.mailFrequency = a.Mail_Frequency__c;

        List<Contact> contacts = [
            SELECT
                Id,
                Name,
                Title,
                Age__c,
                Donor_Segment__c,
                Donor_Status__c,
                NPS_Category__c,
                Email,
                MobilePhone,
                Phone,
                Preferred_Channel__c,
                Do_Not_Mail__c,
                DoNotCall,
                HasOptedOutOfEmail,
                MailingStreet,
                MailingCity,
                MailingState,
                MailingPostalCode,
                MailingCountry,
                OtherStreet,
                OtherCity,
                OtherState,
                OtherPostalCode,
                OtherCountry,
                Other_Address_Label__c,
                Other_Address_Season__c
            FROM Contact
            WHERE AccountId = :accountId
            WITH USER_MODE
            ORDER BY Birthdate ASC NULLS LAST, Name
        ];

        // Lifetime giving per member, in one aggregate query.
        Map<Id, AggregateResult> giving = new Map<Id, AggregateResult>();
        for (AggregateResult r : [
            SELECT Primary_Contact__c contactId, SUM(Amount) total, MAX(CloseDate) lastGift
            FROM Opportunity
            WHERE Primary_Contact__c IN :contacts AND IsWon = TRUE
            WITH USER_MODE
            GROUP BY Primary_Contact__c
        ]) {
            giving.put((Id) r.get('contactId'), r);
        }

        for (Contact c : contacts) {
            Member m = new Member();
            m.id = c.Id;
            m.name = c.Name;
            m.title = c.Title;
            m.age = c.Age__c;
            m.segment = c.Donor_Segment__c;
            m.status = c.Donor_Status__c;
            m.npsCategory = c.NPS_Category__c;
            m.email = c.Email;
            m.phone = String.isBlank(c.MobilePhone) ? c.Phone : c.MobilePhone;
            m.preferredChannel = c.Preferred_Channel__c;
            m.doNotMail = c.Do_Not_Mail__c == true;
            m.doNotCall = c.DoNotCall == true;
            m.emailOptOut = c.HasOptedOutOfEmail == true;
            if (giving.containsKey(c.Id)) {
                m.lifetimeGiving = (Decimal) giving.get(c.Id).get('total');
                m.lastGiftDate = (Date) giving.get(c.Id).get('lastGift');
            }
            h.members.add(m);
        }

        buildAddresses(h, a, contacts);
        buildInteractions(h, contacts);
        return h;
    }

    private static void buildAddresses(Household h, Account a, List<Contact> contacts) {
        Map<String, HouseholdAddress> byKey = new Map<String, HouseholdAddress>();

        HouseholdAddress primary = newAddress(
            'Primary: Household',
            a.BillingStreet,
            a.BillingCity,
            a.BillingState,
            a.BillingPostalCode,
            a.BillingCountry
        );
        if (primary != null) {
            primary.isPrimary = true;
            primary.mailStatus = h.directMailStatus;
            primary.mailNote = h.mailFrequency;
            byKey.put(primary.key, primary);
        }

        for (Contact c : contacts) {
            HouseholdAddress mailing = newAddress(
                'Mailing',
                c.MailingStreet,
                c.MailingCity,
                c.MailingState,
                c.MailingPostalCode,
                c.MailingCountry
            );
            if (mailing != null) {
                mailing.mailStatus = c.Do_Not_Mail__c == true ? 'Opted Out' : 'Active';
                addOrMerge(byKey, mailing, c.Name);
            }
            HouseholdAddress other = newAddress(
                String.isBlank(c.Other_Address_Label__c) ? 'Other' : c.Other_Address_Label__c,
                c.OtherStreet,
                c.OtherCity,
                c.OtherState,
                c.OtherPostalCode,
                c.OtherCountry
            );
            if (other != null) {
                // Seasonal addresses only get mail in season.
                Boolean seasonal = !String.isBlank(c.Other_Address_Season__c);
                other.mailStatus = c.Do_Not_Mail__c == true ? 'Opted Out' : (seasonal ? 'Paused' : 'Active');
                other.mailNote = seasonal ? 'In season: ' + c.Other_Address_Season__c : null;
                addOrMerge(byKey, other, c.Name);
            }
        }
        h.addresses = byKey.values();
    }

    private static HouseholdAddress newAddress(
        String label,
        String street,
        String city,
        String state,
        String postalCode,
        String country
    ) {
        if (String.isBlank(street) && String.isBlank(city)) {
            return null;
        }
        HouseholdAddress ad = new HouseholdAddress();
        ad.label = label;
        ad.street = street;
        ad.city = city;
        ad.state = state;
        ad.postalCode = postalCode;
        ad.country = country;
        ad.key = ((street == null ? '' : street) + '|' + (postalCode == null ? '' : postalCode)).toLowerCase();
        return ad;
    }

    /** The same street and postcode is one address; collect who lives there. */
    private static void addOrMerge(Map<String, HouseholdAddress> byKey, HouseholdAddress ad, String resident) {
        if (byKey.containsKey(ad.key)) {
            HouseholdAddress existing = byKey.get(ad.key);
            if (!existing.residents.contains(resident)) {
                existing.residents.add(resident);
            }
            // An opt-out on any resident's copy of this address wins.
            if (ad.mailStatus == 'Opted Out' && !existing.isPrimary) {
                existing.mailStatus = 'Opted Out';
            }
        } else {
            ad.residents.add(resident);
            byKey.put(ad.key, ad);
        }
    }

    /** Household interactions: direct mail to its members, plus calls when the household has a landline. */
    private static void buildInteractions(Household h, List<Contact> contacts) {
        Map<Id, Interaction> mailByCampaign = new Map<Id, Interaction>();
        Map<Id, List<String>> recipients = new Map<Id, List<String>>();
        for (CampaignMember cm : [
            SELECT CampaignId, Campaign.Name, Campaign.StartDate, Contact.Name, Status
            FROM CampaignMember
            WHERE ContactId IN :contacts AND Campaign.Type = 'Direct Mail'
            WITH USER_MODE
            ORDER BY Campaign.StartDate DESC NULLS LAST
        ]) {
            if (!mailByCampaign.containsKey(cm.CampaignId)) {
                Interaction i = new Interaction();
                i.recordId = cm.CampaignId;
                i.kind = 'mail';
                i.title = cm.Campaign.Name;
                i.occurredOn = cm.Campaign.StartDate;
                mailByCampaign.put(cm.CampaignId, i);
                recipients.put(cm.CampaignId, new List<String>());
            }
            recipients.get(cm.CampaignId).add(cm.Contact.Name);
        }
        for (Id campaignId : mailByCampaign.keySet()) {
            mailByCampaign.get(campaignId).body = 'Mailed to ' + String.join(recipients.get(campaignId), ', ');
        }
        h.interactions.addAll(mailByCampaign.values());

        if (!String.isBlank(h.landline)) {
            for (Task t : [
                SELECT Id, Subject, Description, ActivityDate, Who.Name
                FROM Task
                WHERE TaskSubtype = 'Call' AND (WhatId = :h.id OR WhoId IN :contacts)
                WITH USER_MODE
                ORDER BY ActivityDate DESC NULLS LAST
                LIMIT 100
            ]) {
                Interaction i = new Interaction();
                i.recordId = t.Id;
                i.kind = 'call';
                i.title = t.Subject;
                i.body = (t.Who == null ? '' : t.Who.Name + ' · ') + (t.Description == null ? '' : t.Description);
                i.occurredOn = t.ActivityDate;
                h.interactions.add(i);
            }
        }
        h.interactions.sort(new NewestFirst());
    }

    private class NewestFirst implements Comparator<Interaction> {
        public Integer compare(Interaction a, Interaction b) {
            if (a.occurredOn == b.occurredOn) {
                return 0;
            }
            if (a.occurredOn == null) {
                return 1;
            }
            if (b.occurredOn == null) {
                return -1;
            }
            return a.occurredOn > b.occurredOn ? -1 : 1;
        }
    }
}
