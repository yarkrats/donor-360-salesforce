// Deletes every Donor 360 demo record (from both seed scripts or a data import).
// Run with:  sf apex run --file scripts/apex/delete-demo-data.apex
// Leaves the org's own sample data (Edge Communications and so on) alone.

List<String> demoAccountNames = new List<String>{
    'Whitfield Household',
    'Reyes Household',
    'Whitfield Family Foundation',
    'Bayview University',
    'Northshore Charitable (DAF)'
};
List<String> demoCampaignNames = new List<String>{
    'Spring Gala',
    'Bay-to-Breakers Charity Run',
    'Year-End Appeal',
    'Food Bank Sort: Volunteer Day',
    'Salon Dinner for Donors',
    'Year-End Donor Reception',
    'Spring Impact Mailer'
};
List<String> demoProgramNames = new List<String>{
    'Clean Water Initiative',
    'Girls Who Lead: Education',
    'Disaster Relief Fund',
    'Food Security Program',
    'Capital Campaign 2030'
};

List<Account> accounts = [SELECT Id FROM Account WHERE Name IN :demoAccountNames];
List<Contact> contacts = [SELECT Id FROM Contact WHERE AccountId IN :accounts];

delete [SELECT Id FROM Contact_Point__c WHERE Contact__c IN :contacts OR Household__c IN :accounts];
delete [SELECT Id FROM Program_Enrollment__c WHERE Contact__c IN :contacts OR Contact__c = NULL];
delete [SELECT Id FROM Donor_Relationship__c WHERE Contact__c IN :contacts];
delete [SELECT Id FROM Task WHERE WhoId IN :contacts];
delete [SELECT Id FROM Event WHERE WhoId IN :contacts];
delete [SELECT Id FROM Case WHERE ContactId IN :contacts];
delete [SELECT Id FROM Opportunity WHERE AccountId IN :accounts];
delete [SELECT Id FROM Campaign WHERE Name IN :demoCampaignNames];
delete contacts;
delete accounts;
delete [SELECT Id FROM Program__c WHERE Name IN :demoProgramNames];

System.debug('Donor 360 demo data deleted.');
