# Lesson 1: Platform basics — metadata, retrieve, change, deploy

**Goal:** by the end, everyone has pulled the Donor 360 project from a Salesforce org, changed it in two ways (code and clicks), pushed it back, and watched the change appear after a refresh.

**Time:** about 60 minutes. **Audience:** .NET developers, QA, solution architects, and Salesforce devs new to the nonprofit domain.

---

## 0. The one idea to leave with

> In Salesforce, **the org is the runtime and the metadata is the source code.**
> Every object, field, page, permission and component is a metadata file. You retrieve it, edit it, version it in Git, and deploy it back.

| .NET world | Salesforce world |
| --- | --- |
| Solution / `.sln` | SFDX project (`sfdx-project.json`) |
| Project file listing what to build | `manifest/package.xml` listing what to retrieve/deploy |
| EF migration / DB schema | Custom object and field metadata (`objects/…/*.field-meta.xml`) |
| Razor / Blazor component | Lightning Web Component (`lwc/…`) |
| Controller / service class | Apex class (`classes/…`) |
| `dotnet publish` to an environment | `sf project deploy start` to an org |
| Pulling config from a running server (rare) | `sf project retrieve start` (normal! admins change things with clicks) |
| Authorization policies / roles | Profiles and **permission sets** |
| Unit tests required by CI | Apex tests required by the platform: 75% coverage to deploy Apex to production |

**Anti-pattern to name out loud:** building around the platform (external databases, custom UIs that ignore page layouts, hard-coded field strings). Standard objects, App Builder and LWC give you security, mobile, search, reporting and upgrades for free.

---

## 1. Setup (before the session, 10 min)

Everyone needs:

1. A free **Developer Edition** org: https://developer.salesforce.com/signup
2. **Salesforce CLI**: `npm install -g @salesforce/cli` then `sf --version`
3. **VS Code** with the **Salesforce Extension Pack** (optional but recommended)
4. Git and Node 18+
5. In the org, tick **Marketing User** on your own user (Setup → Users → Edit). The seed script creates Campaigns.

The presenter's org already has Donor 360 deployed (see README quick start).

---

## 2. Tour the finished thing (5 min, presenter)

Open **Service Console Experiment app**. It lands on **My Work**. Then go to **Contacts → Eleanor Whitfield**.

- Header: identity, NPS badge (a **formula field**, no code), health ring, giving KPIs.
- *Giving* tab: giving chart; click a year to filter it (**LWC + Apex**).
- *Interactions* tab: an **open-source package** (Time Warp) configured with custom metadata, next to our own filterable cards.
- Open her household (Accounts → Whitfield Household): the Account page reuses the same components.
- *Details* tab: **Dynamic Forms**. Open Marcus Reyes: the *Sustainer* section shows because of a **visibility rule**, also no code.
- Sidebar: relationship graph (LWC); click a node to jump to that record.
- Switch the page to `Donor 360 Contact (Standard)` in App Builder to show the **zero-code** version. Ask: "How much of this would you have hand-built?"

---

## 3. Get the project (10 min, everyone)

```bash
git clone https://github.com/yarkrats/donor-360-salesforce.git
cd donor-360-salesforce

# Log in to YOUR Developer Edition org. A browser opens.
sf org login web --alias donor360 --set-default

# Install the open-source timeline package, then push the project
# (the first deploy also runs Apex tests)
sf package install --package 04tIg0000004fiDIAQ --wait 20 --no-prompt --security-type AllUsers
sf project deploy start --manifest manifest/package.xml --test-level RunLocalTests
sf org assign permset --name Donor_360
sf org assign permset --name bmpyrckt__Timeline_User
sf apex run --file scripts/apex/seed-demo-data.apex
sf org open --path lightning/app/c__Donor_360
```

Shortcut for later: `scripts/deploy.ps1 -Seed` (Windows) or `scripts/deploy.sh donor360 --seed` does all of the above. Open one and show it's just these commands.

**Talking points**

- `sfdx-project.json` says where the source lives (`force-app`) and which API version to use.
- `manifest/package.xml` is the list of what we care about. Open it and walk through the types.
- Look at `objects/Contact/fields/NPS_Category__c.field-meta.xml`: a field is just XML.
- Deploy output shows the tests that ran and their coverage. That's the platform enforcing quality, not our CI.

---

## 4. Change #1: code, pushed up (10 min)

Make a visible change in an LWC and deploy just that component.

1. Open `force-app/main/default/lwc/donor360Header/donor360Header.js`.
2. In `get kpis()`, change `label: 'Lifetime giving'` to `label: 'Total raised'`.
3. Optional and more striking: in `donor360Header.css`, change the banner gradient (`#032d60`, `#0b5cab`, `#1b96ff`) to your team's colors.
4. Deploy only what changed:

   ```bash
   sf project deploy start --source-dir force-app/main/default/lwc/donor360Header
   ```

5. **Refresh** the browser on Eleanor's record. The label or colors change.

**Talking points:** no build server and no app restart. Metadata deploys are transactional: if one file fails, nothing changes. You can also deploy from VS Code: right-click → *SFDX: Deploy This Source to Org*.

---

## 5. Change #2: clicks, pulled down (15 min)

Now go the other way. An admin changes the page in the browser, and we bring that change into source control.

1. On Eleanor's record: **⚙ → Edit Page** (Lightning App Builder).
2. Click the **Details** tab → *Contact Information* section → drag **Mailing Address** from the Fields panel into the section.
3. **Save** (it's already the app default, so there's nothing to activate).
4. Refresh the record: Mailing Address now appears.
5. Pull the change down:

   ```bash
   sf project retrieve start --metadata FlexiPage:Donor_360_Contact
   git diff
   ```

   (or `scripts/retrieve.ps1 -Metadata FlexiPage:Donor_360_Contact`, which also hides line-ending noise on Windows)

6. The diff shows a new `<fieldInstance>` for `Record.MailingAddress`. **The click became code.** Commit it.

**Variation: reorder the tabs.** Open the **Whitfield Household** account → **⚙ → Edit Page**. Click the tabs component, and in the properties panel drag **Details** to the top of the tab list. Save, refresh, and Details is now the first tab. Retrieve `FlexiPage:Donor_360_Household`: the diff is the Details `<itemInstances>` block moving up, and `<value>true</value>` for `active` moving to it from Addresses.

Both Details tabs use **Dynamic Forms** and include the object's required field (Contact **Name**, Account **Name**, marked *Required* in the field properties). App Builder warns when a Dynamic Forms page leaves a required field out, because a user editing inline couldn't save the record.

**Talking points:** this is how admins and developers share one source of truth. Retrieving before you deploy is a habit. Deploying an old copy of a page would silently undo an admin's change.

---

## 6. Wrap-up and Q&A (10 min)

- **Org = runtime, metadata = source.** Retrieve, change, deploy, refresh.
- **Clicks before code.** Formula fields, Dynamic Forms and visibility rules did a lot here with zero code.
- **Code where it adds value.** LWCs for the experience and Apex only for what Lightning Data Service can't do (aggregates, cross-object timelines).
- **Security is metadata too.** Remove the `Donor_360` permission set from a test user and watch the components fail politely. `WITH USER_MODE` enforces field-level security.

**Bonus: data is not metadata.** Records move with `sf data`, not deploys. `scripts/data-export.ps1` exports the demo donors to JSON, and `scripts/data-import.ps1 -Reset` loads them into any org.

**Next lessons (suggested):** Lightning Data Service vs Apex; writing an LWC from scratch; Flow vs Apex triggers; scratch orgs and CI with GitHub Actions.

---

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `INVALID_CROSS_REFERENCE_KEY` / missing field on deploy | Deploy with the manifest so objects and fields go together |
| Components show "No access" or blank | `sf org assign permset --name Donor_360` |
| Seed script fails on Campaign | Tick **Marketing User** on your user |
| Apex test coverage error | Deploy with `--test-level RunLocalTests` so `Donor360ControllerTest` runs |
| Contact doesn't open on the Donor 360 page | Make sure you're in the **Service Console Experiment** app; the page is the app default there |
| Deploy says `bmpyrckt:timeline` or `bmpyrckt__Timeline_Configuration__mdt` doesn't exist | Install Time Warp first (the `sf package install` line above) |
