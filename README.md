# Donor 360 for Salesforce

A service console for nonprofit donor care, shown in the **Service Console Experiment** app: a **My Work** home for agents, a Contact page that shows who the donor is, how they give, every touchpoint and who they are connected to, and a matching Household (Account) page.

It was built for a Salesforce learning-community kickoff, so it deliberately does things **the Salesforce way**:

| Layer | What it shows off |
| --- | --- |
| Data model | Standard objects first (Contact, Account as household, Opportunity as gift, Case, Task/Event, Campaign) plus two small custom objects (`Program__c`, `Donor_Relationship__c`) and formula fields |
| Out-of-the-box UI | `Donor_360_Contact_Standard`: Highlights Panel, Dynamic Forms sections with a visibility rule, related lists, Activity timeline. No code |
| Lightning Web Components | `Donor_360_Contact`: hero header with health ring and KPIs, clickable giving chart, transactions, interactions and interactive relationship graph. `Donor_360_Household`: the same for a household. `My_Work`: the agent's cases and tasks |
| Open source | [Time Warp (timeline-lwc)](https://github.com/deejay-hub/timeline-lwc), installed as a package and configured with custom metadata, on the Interactions tab |
| Apex | One read-only controller (`Donor360Controller`) using `with sharing` and `WITH USER_MODE`, plus tests |
| Security | A `Donor_360` permission set that grants the app, objects, fields and Apex |

## Quick start (Developer Edition org)

Prerequisites: [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) (`sf`), Node 18+, a free [Developer Edition org](https://developer.salesforce.com/signup).

```bash
# 1. Connect your org (opens a browser to log in)
sf org login web --alias donor360 --set-default

# 2. Install Time Warp (the open-source timeline on the Interactions tab), then deploy
#    everything (runs the Apex tests, which production/DE orgs require)
sf package install --package 04tIg0000004fiDIAQ --wait 20 --no-prompt --security-type AllUsers
sf project deploy start --manifest manifest/package.xml --test-level RunLocalTests

# 3. Give yourself access
sf org assign permset --name Donor_360
sf org assign permset --name bmpyrckt__Timeline_User

# 4. Load demo donors (safe to re-run; dates are relative to today)
#    Your user needs "Marketing User" checked to create Campaigns: Setup > Users > Edit.
sf apex run --file scripts/apex/seed-demo-data.apex
sf apex run --file scripts/apex/seed-panels-data.apex   # programs, events, seasonal address
sf apex run --file scripts/apex/seed-console-data.apex  # phone/email/chat cases, direct mail, household mail preferences
sf apex run --file scripts/apex/seed-preferences-data.apex  # status and preferences per phone and email

# 5. Open the app
sf org open --path lightning/app/c__Donor_360
```

The app opens on **My Work**. Open **Contacts → Eleanor Whitfield** (major donor) or **Marcus Reyes** (lapsing sustainer), or their households under **Accounts**.

## Scripts

Each script has a PowerShell version for Windows and a bash version for Mac/Linux. All take the org alias (default `donor360`).

| Script | What it does |
| --- | --- |
| `scripts/deploy.ps1 [-Seed]` / `deploy.sh [org] [--seed]` | Install Time Warp if needed, deploy everything in the manifest (runs Apex tests) and assign the permission sets; `-Seed` also runs the Apex seed scripts |
| `scripts/retrieve.ps1 [-Metadata Type:Name]` / `retrieve.sh [org] [Type:Name]` | Pull metadata down from the org and show what changed compared with Git |
| `scripts/data-export.ps1` / `data-export.sh` | Export the demo records to `data/demo` (JSON + plan) using the queries in `data/queries` |
| `scripts/data-import.ps1 [-Reset]` / `data-import.sh [org] [--reset]` | Import `data/demo` into an org; `-Reset` first deletes existing demo records |
| `scripts/apex/delete-demo-data.apex` | Deletes all demo records (used by `-Reset`) |

Two ways to load demo data: the **Apex seed scripts** (dates move with today, includes activities) or **data import** (an exact copy of an exported org; good for showing `sf data` commands).

On Windows, if PowerShell blocks the scripts, run them as `powershell -ExecutionPolicy Bypass -File scripts\deploy.ps1`.

## Project layout

```
force-app/main/default/
  applications/   Donor_360 Lightning app, labelled "Service Console Experiment" (Contacts and Accounts
                  open on the Donor 360 pages in this app)
  classes/        Donor360Controller, Donor360HouseholdController, Donor360MyWorkController,
                  Donor360TransactionService (+ mock source) and tests
  customMetadata/ Time Warp configuration for gifts
  flexipages/     Donor_360_Contact (polished), Donor_360_Contact_Standard (no code),
                  Donor_360_Household (Account), My_Work (app page)
  lwc/            donor360Header, donorGivingChart, donorTimeline, donorRelationshipGraph, donor360Utils,
                  donor360Cases, donor360Programs, donor360Addresses, donor360Softphone (utility bar),
                  donorTransactions, donorHouseholdHeader, donorHousehold, donor360MyWork
  objects/        Contact/Opportunity/Campaign/CampaignMember custom fields, Program__c,
                  Program_Enrollment__c, Donor_Relationship__c, Contact_Point__c
  permissionsets/ Donor_360
  tabs/           Program__c, My_Work
manifest/package.xml   the list of metadata to retrieve/deploy
scripts/apex/          seed-demo-data.apex, seed-panels-data.apex, seed-console-data.apex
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

To demo the call: open the **Phone** utility, click **Simulate incoming call**, then **Answer**. Talk for a bit, click **End call** and **Save Activity**. The call shows up under Activity on the contact. To make the same donor ring every time, set **Caller Contact Id** on the utility in App Manager (Service Console Experiment, Utility Items).

## Round 2: households, My Work, transactions

| Piece | Notes |
| --- | --- |
| **My Work** (`donor360MyWork`) | The app's first tab. The agent's own Phone, Email and Chat cases (Web is left out), open or completed, with channel filters and search, plus open tasks with overdue flags |
| **Giving** tab | Was "Donor 360". Click a year's bar to see where that year's money went and how it was given; click again or **Show all years** to reset |
| **Interactions** tab | Two sub-tabs: **Timeline** is Time Warp (open source), **Cards** is our filterable `donorTimeline`. Meetings are no longer shown in the cards |
| **Transactions** tab | `donorTransactions` reads `Donor360TransactionService`. Today the rows come from `Donor360MockTransactionSource`, generated from the donor's real gifts. To plug in the payments API, write a class that implements `Donor360TransactionSource` and change `SOURCE_CLASS` |
| **Household** page | Account page with a banner and household giving bar, a graph with the household on top and its people below, and Addresses, Individuals, Giving, Interactions (direct mail, plus calls only when the household has a landline in Account Phone) and Preferences tabs |

## Contact preferences

The **Preferences** tab on the Contact page (and on the Household page, for everyone in it) is an editor, `donorPreferences`.

| Level | What you can set | Where it is stored |
| --- | --- | --- |
| Person | Preferred channel, OK to phone, OK to email, OK to mail | Standard and custom fields on Contact, saved with Lightning Data Service (`updateRecord`) |
| Household | Direct mail status and frequency | Fields on Account, saved the same way |
| Each phone and email | Status (Active, Unverified, Opted Out, Invalid), primary, what it is OK for (calls, texts, appeals, receipts...), best time, note | One `Contact_Point__c` per phone or email, saved by `Donor360PreferencesController` |

Good to know:

- **Standard fields stay in step.** A number that only exists in Mobile, Phone, Home Phone or Email still shows up, as Unverified, and gets its own record on the first save. Changing or removing one here updates the standard field, and the primary email is always `Contact.Email`.
- **Person-level switches win.** With Do Not Call on, every phone shows as unusable, whatever its own status.
- **Status history** is tracked by the platform (field history on Status, Phone, Email and Primary).
- **Why a custom object?** Salesforce has standard Contact Point Phone, Contact Point Email and consent objects. They hang off the Individual object, which this demo does not use, so one small custom object keeps the lesson simple. Look at the standard ones first for a real rollout.
