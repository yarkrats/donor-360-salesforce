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

# 5. Open the app
sf org open --path lightning/app/c__Donor_360
```

Open **Contacts → Eleanor Whitfield** (major donor) or **Marcus Reyes** (lapsing sustainer).

## Project layout

```
force-app/main/default/
  applications/   Donor_360 Lightning app (Contacts open on the Donor 360 page in this app)
  classes/        Donor360Controller + tests
  flexipages/     Donor_360_Contact (polished) and Donor_360_Contact_Standard (no code)
  lwc/            donor360Header, donorGivingChart, donorTimeline, donorRelationshipGraph, donor360Utils
  objects/        Contact/Opportunity custom fields, Program__c, Donor_Relationship__c
  permissionsets/ Donor_360
  tabs/           Program__c
manifest/package.xml   the list of metadata to retrieve/deploy
scripts/apex/          seed-demo-data.apex
```

## Local checks

```bash
npm install
npm test               # LWC Jest unit tests (no org needed)
npm run format:check   # Prettier for Apex, JS, HTML, CSS
```
