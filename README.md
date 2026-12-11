# Donor 360 for Salesforce

A Contact record page for nonprofit donor service: open a Contact and see who the donor is, how they give, every touchpoint and who they are connected to, on one page.

It was built for a Salesforce learning-community kickoff, so it deliberately does things **the Salesforce way**:

| Layer | What it shows off |
| --- | --- |
| Data model | Standard objects first (Contact, Account as household, Opportunity as gift, Case, Task/Event, Campaign) plus two small custom objects (`Program__c`, `Donor_Relationship__c`) and formula fields |
| Out-of-the-box UI | `Donor_360_Contact_Standard`: Highlights Panel, Dynamic Forms sections with a visibility rule, related lists, Activity timeline. No code |
| Lightning Web Components | `Donor_360_Contact`: hero header with health ring and KPIs, giving chart, unified timeline and interactive relationship graph |
| Apex | One read-only controller (`Donor360Controller`) using `with sharing` and `WITH USER_MODE`, plus tests |
| Security | A `Donor_360` permission set that grants the app, objects, fields and Apex |

## Quick start (Developer Edition org)

Prerequisites: [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) (`sf`), Node 18+, a free [Developer Edition org](https://developer.salesforce.com/signup).

```bash
# 1. Connect your org (opens a browser to log in)
sf org login web --alias donor360 --set-default

# 2. Deploy everything (runs the Apex tests, which production/DE orgs require)
sf project deploy start --manifest manifest/package.xml --test-level RunLocalTests

# 3. Give yourself access
sf org assign permset --name Donor_360

# 4. Load demo donors (safe to re-run; dates are relative to today)
#    Your user needs "Marketing User" checked to create Campaigns: Setup > Users > Edit.
sf apex run --file scripts/apex/seed-demo-data.apex
sf apex run --file scripts/apex/seed-panels-data.apex   # programs, events, seasonal address

# 5. Open the app
sf org open --path lightning/app/c__Donor_360
```

Open **Contacts → Eleanor Whitfield** (major donor) or **Marcus Reyes** (lapsing sustainer).

## Scripts

Each script has a PowerShell version for Windows and a bash version for Mac/Linux. All take the org alias (default `donor360`).

| Script | What it does |
| --- | --- |
| `scripts/deploy.ps1 [-Seed]` / `deploy.sh [org] [--seed]` | Deploy everything in the manifest (runs Apex tests) and assign the permission set; `-Seed` also runs the Apex seed scripts |
| `scripts/retrieve.ps1 [-Metadata Type:Name]` / `retrieve.sh [org] [Type:Name]` | Pull metadata down from the org and show what changed compared with Git |
| `scripts/data-export.ps1` / `data-export.sh` | Export the demo records to `data/demo` (JSON + plan) using the queries in `data/queries` |
| `scripts/data-import.ps1 [-Reset]` / `data-import.sh [org] [--reset]` | Import `data/demo` into an org; `-Reset` first deletes existing demo records |
| `scripts/apex/delete-demo-data.apex` | Deletes all demo records (used by `-Reset`) |

Two ways to load demo data: the **Apex seed scripts** (dates move with today, includes activities) or **data import** (an exact copy of an exported org; good for showing `sf data` commands).

On Windows, if PowerShell blocks the scripts, run them as `powershell -ExecutionPolicy Bypass -File scripts\deploy.ps1`.

## Project layout

```
force-app/main/default/
  applications/   Donor_360 Lightning app (Contacts open on the Donor 360 page in this app)
  classes/        Donor360Controller + tests
  flexipages/     Donor_360_Contact (polished) and Donor_360_Contact_Standard (no code)
  lwc/            donor360Header, donorGivingChart, donorTimeline, donorRelationshipGraph, donor360Utils,
                  donor360Cases, donor360Programs, donor360Addresses, donor360Softphone (utility bar)
  objects/        Contact/Opportunity/Campaign/CampaignMember custom fields, Program__c,
                  Program_Enrollment__c, Donor_Relationship__c
  permissionsets/ Donor_360
  tabs/           Program__c
manifest/package.xml   the list of metadata to retrieve/deploy
scripts/apex/          seed-demo-data.apex, seed-panels-data.apex
jest-mocks/            Jest stubs for platform modules (navigation, utility bar API)
```

## Local checks

```bash
npm install
npm test               # LWC Jest unit tests (no org needed)
npm run format:check   # Prettier for Apex, JS, HTML, CSS
```

## Service panels and live call

Four more components port the rest of the prototype. Three go on the Contact page and one lives in the app's utility bar.

| Component | What it shows | How it gets data |
| --- | --- | --- |
| `donor360Cases` | Every case with its summary inline, an open-only filter and a **New Case** button | `getRelatedListRecords` (Lightning Data Service, no Apex); **New Case** opens the standard create page prefilled with the contact |
| `donor360Programs` | Volunteer hours, events attended or hosted, races run; a bar per program sized by giving; event history | `Donor360PanelsController.getProgramSummary` (Apex, because it sums gifts per program). Programs come from `Program_Enrollment__c` plus won gifts; events are standard Campaigns |
| `donor360Addresses` | Mailing, Other and household addresses as pins on a real map, with direct-mail status | `getRecord` plus the `lightning-map` base component. `Do_Not_Mail__c`, `Other_Address_Label__c` and `Other_Address_Season__c` drive the mail badges |
| `donor360Softphone` | A simulated softphone in the **Phone** utility: ring, answer (opens the donor's page), live timer in the utility bar, notes, then **Save Activity** | `getCallQueue` (Apex) for the queue; `createRecord` saves a real call `Task`, so it appears in the standard Activity timeline |

To demo the call: open the **Phone** utility, click **Simulate incoming call**, then **Answer**. Talk for a bit, click **End call** and **Save Activity**. The call shows up under Activity on the contact. To make the same donor ring every time, set **Caller Contact Id** on the utility in App Manager (Donor 360, Utility Items).
