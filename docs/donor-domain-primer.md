# Donor domain primer (one page)

Nonprofits raise money from people and organizations, then spend it on **programs**. Donor service reps answer calls, chats and emails from donors. Their job is to make the donor feel known and to resolve things fast.

| Term | Meaning | Where it lives in Donor 360 |
| --- | --- | --- |
| **Donor** | A person who gives | `Contact` |
| **Household** | People who share an address and give together | `Account` (the Contact's account) |
| **Gift** / donation | Money (or stock, property…) given | `Opportunity`, Stage = *Closed Won*, `Primary_Contact__c` |
| **Pledge** | A promise to give later | Open `Opportunity` (not yet won) |
| **Recurring gift / sustainer** | Automatic monthly or annual gift | `Recurring_Amount__c`, `Recurring_Cadence__c` on Contact; *Recurring* gifts |
| **Major gift** | A large gift, usually $10k+, handled by a gift officer | `Gift_Type__c = Major Gift` |
| **Program** | What the money funds (clean water, education…) | `Program__c` |
| **Restricted vs unrestricted** | Gift tied to a program vs usable anywhere | Gift with or without `Program__c` |
| **DAF** | Donor-advised fund: the donor recommends a grant from a fund held by a sponsor | Payment method *DAF Grant*; sponsor as an organization relationship |
| **QCD** | Qualified charitable distribution: a gift straight from an IRA (US tax benefit for 70½+) | Payment method *IRA (QCD)* |
| **Matching gift** | An employer matches the employee's gift | *Matching Gift Partner* relationship |
| **Campaign / appeal** | An event or a mailing that asks for gifts | `Campaign`, `CampaignMember` |
| **Stewardship** | Thanking and reporting back so donors keep giving | Calls and emails in the timeline |
| **Lapsing / lapsed** | A donor who has slowed or stopped giving | `Donor_Status__c` (see Marcus Reyes) |
| **NPS** | Net Promoter Score: 0-6 detractor, 7-8 passive, 9-10 promoter | `NPS_Score__c` → `NPS_Category__c` formula |
| **Giving streak** | Consecutive years with at least one gift. A strong loyalty signal | Header KPI, computed in Apex |

**The two demo donors**

- **Eleanor "Ellie" Whitfield**: major donor and $500/month sustainer for 8+ years, gives stock and IRA gifts, has an open $250k real-estate pledge, and is a promoter. Treat her like gold.
- **Marcus Reyes**: $25/month sustainer whose card stopped working 4 months ago. NPS 6 (detractor), with an open case. The rep's job is to save the relationship.

> Salesforce also sells **Nonprofit Cloud** and the older **NPSP** package, which model all of this with many more objects. We used a small custom model so Lesson 1 stays about the platform, not a managed package.
