@IsTest
private class Donor360PreferencesControllerTest {
    @TestSetup
    static void makeData() {
        System.runAs(Donor360TestUsers.agent()) {
            Account household = new Account(Name = 'Pref Household', Phone = '(555) 555-0100');
            insert household;
            insert new List<Contact>{
                new Contact(
                    FirstName = 'Pat',
                    LastName = 'Pref',
                    AccountId = household.Id,
                    Email = 'pat@example.org',
                    MobilePhone = '(555) 555-0101',
                    HomePhone = '(555) 555-0100',
                    Preferred_Channel__c = 'Email',
                    DoNotCall = true
                ),
                new Contact(FirstName = 'Sam', LastName = 'Pref', AccountId = household.Id)
            };
        }
    }

    static Contact pat() {
        return [
            SELECT Id, AccountId, Email, Phone, MobilePhone, HomePhone
            FROM Contact
            WHERE FirstName = 'Pat' AND LastName = 'Pref'
        ];
    }

    static Map<String, Donor360PreferencesController.Point> pointsOf(Id recordId) {
        Map<String, Donor360PreferencesController.Point> byValue = new Map<String, Donor360PreferencesController.Point>();
        for (Donor360PreferencesController.Point p : Donor360PreferencesController.getPreferences(recordId)[0].points) {
            byValue.put(p.value, p);
        }
        return byValue;
    }

    static Donor360PreferencesController.Point newPoint(String type, String value, String label) {
        Donor360PreferencesController.Point p = new Donor360PreferencesController.Point();
        p.type = type;
        p.value = value;
        p.label = label;
        p.status = 'Active';
        return p;
    }

    static String saveError(Id ownerId, Donor360PreferencesController.Point p) {
        try {
            Donor360PreferencesController.savePoint(ownerId, p);
        } catch (AuraHandledException e) {
            return e.getMessage();
        }
        return null;
    }

    @IsTest
    static void standardFieldsShowUpBeforeAnythingIsSaved() {
        System.runAs(Donor360TestUsers.agent()) {
            List<Donor360PreferencesController.Owner> owners = Donor360PreferencesController.getPreferences(pat().Id);
            Assert.areEqual(1, owners.size());
            Assert.areEqual('Email', owners[0].preferredChannel);
            Assert.isTrue(owners[0].doNotCall);
            Assert.isFalse(owners[0].emailOptOut);

            Map<String, Donor360PreferencesController.Point> points = pointsOf(pat().Id);
            Assert.areEqual(3, points.size());
            Assert.isTrue(points.get('(555) 555-0101').isPrimary, 'mobile first');
            Assert.isFalse(points.get('(555) 555-0100').isPrimary);
            Assert.isTrue(points.get('pat@example.org').isPrimary);
            Assert.areEqual('Unverified', points.get('pat@example.org').status);
            Assert.isFalse(points.get('(555) 555-0101').okFor.contains('Texts'), 'texts need a clear yes');
            Assert.areEqual(0, [SELECT COUNT() FROM Contact_Point__c], 'reading saves nothing');
        }
    }

    @IsTest
    static void householdListsItsOwnLineThenEachMember() {
        System.runAs(Donor360TestUsers.agent()) {
            List<Donor360PreferencesController.Owner> owners = Donor360PreferencesController.getPreferences(
                pat().AccountId
            );
            Assert.areEqual(3, owners.size());
            Assert.isTrue(owners[0].isHousehold);
            Assert.areEqual('(555) 555-0100', owners[0].points[0].value);
            Assert.isFalse(owners[1].isHousehold);
        }
    }

    @IsTest
    static void savingOneStatusLeavesTheOthersAlone() {
        System.runAs(Donor360TestUsers.agent()) {
            Donor360PreferencesController.Point mobile = pointsOf(pat().Id).get('(555) 555-0101');
            mobile.status = 'Opted Out';
            mobile.note = 'Asked on a call';
            mobile.okFor = new List<String>{ 'Calls', 'Texts' };
            Donor360PreferencesController.savePoint(pat().Id, mobile);

            Map<String, Donor360PreferencesController.Point> after = pointsOf(pat().Id);
            Assert.areEqual(3, after.size(), 'every value now has one record');
            Assert.areEqual(3, [SELECT COUNT() FROM Contact_Point__c WHERE Contact__c = :pat().Id]);
            Assert.areEqual('Opted Out', after.get('(555) 555-0101').status);
            Assert.areEqual(Date.today(), after.get('(555) 555-0101').statusChanged);
            Assert.areEqual('Asked on a call', after.get('(555) 555-0101').note);
            Assert.isTrue(after.get('(555) 555-0101').okFor.contains('Texts'));
            Assert.areEqual('Unverified', after.get('(555) 555-0100').status);
            Assert.isNull(after.get('(555) 555-0100').statusChanged);
            Assert.areEqual('(555) 555-0101', pat().MobilePhone);
        }
    }

    @IsTest
    static void changingAValueUpdatesTheStandardField() {
        System.runAs(Donor360TestUsers.agent()) {
            Donor360PreferencesController.Point mobile = pointsOf(pat().Id).get('(555) 555-0101');
            mobile.value = '(555) 555-0199';
            Donor360PreferencesController.savePoint(pat().Id, mobile);

            Assert.areEqual('(555) 555-0199', pat().MobilePhone);
            Assert.areEqual('(555) 555-0100', pat().HomePhone);
            Assert.areEqual(3, pointsOf(pat().Id).size(), 'the old number does not come back');
        }
    }

    @IsTest
    static void newPrimaryEmailReplacesTheOldPrimary() {
        System.runAs(Donor360TestUsers.agent()) {
            Donor360PreferencesController.Point work = newPoint('Email', 'pat@work.example.org', 'Work');
            work.isPrimary = true;
            Donor360PreferencesController.savePoint(pat().Id, work);

            Map<String, Donor360PreferencesController.Point> points = pointsOf(pat().Id);
            Assert.isTrue(points.get('pat@work.example.org').isPrimary);
            Assert.isFalse(points.get('pat@example.org').isPrimary, 'the old email is kept, not primary');
            Assert.areEqual('pat@work.example.org', pat().Email);
        }
    }

    @IsTest
    static void newNumberFillsTheMatchingBlankField() {
        System.runAs(Donor360TestUsers.agent()) {
            Donor360PreferencesController.savePoint(pat().Id, newPoint('Phone', '555-555-0177', 'Work'));
            Assert.areEqual('555-555-0177', pat().Phone);
            Assert.areEqual('(555) 555-0101', pat().MobilePhone);
        }
    }

    @IsTest
    static void deletingClearsTheFieldAndPromotesTheNextOne() {
        System.runAs(Donor360TestUsers.agent()) {
            Donor360PreferencesController.savePoint(pat().Id, newPoint('Email', 'second@example.org', 'Personal'));
            Donor360PreferencesController.deletePoint(pat().Id, pointsOf(pat().Id).get('pat@example.org').key);
            Map<String, Donor360PreferencesController.Point> points = pointsOf(pat().Id);
            Assert.isFalse(points.containsKey('pat@example.org'));
            Assert.isTrue(points.get('second@example.org').isPrimary);
            Assert.areEqual('second@example.org', pat().Email);

            // One that never had a record can be removed too.
            Contact sam = [SELECT Id FROM Contact WHERE FirstName = 'Sam' AND LastName = 'Pref'];
            update new Contact(Id = sam.Id, MobilePhone = '(555) 555-0123');
            Donor360PreferencesController.deletePoint(sam.Id, 'Phone|5555550123');
            Assert.isNull([SELECT MobilePhone FROM Contact WHERE Id = :sam.Id].MobilePhone);
        }
    }

    @IsTest
    static void householdLandlineAndEmailCanBeTracked() {
        System.runAs(Donor360TestUsers.agent()) {
            Id accountId = pat().AccountId;
            Donor360PreferencesController.Point line = pointsOf(accountId).get('(555) 555-0100');
            line.value = '(555) 555-0111';
            line.status = 'Active';
            Donor360PreferencesController.savePoint(accountId, line);
            Donor360PreferencesController.savePoint(accountId, newPoint('Email', 'family@example.org', 'Home'));

            Assert.areEqual('(555) 555-0111', [SELECT Phone FROM Account WHERE Id = :accountId].Phone);
            Map<String, Donor360PreferencesController.Point> points = pointsOf(accountId);
            Assert.areEqual(2, points.size());
            Assert.isTrue(points.get('family@example.org').isPrimary, 'the first of its type is primary');
        }
    }

    @IsTest
    static void badInputGetsAClearMessage() {
        System.runAs(Donor360TestUsers.agent()) {
            Id patId = pat().Id;
            Assert.isTrue(saveError(patId, newPoint('Phone', ' ', 'Home')).contains('Enter a phone'));
            Assert.isTrue(saveError(patId, newPoint('Phone', '123', 'Home')).contains('too short'));
            Assert.isTrue(
                saveError(patId, newPoint('Phone', '+1 555.555.0101', 'Home')).contains('already on the list'),
                'the same number in another format is a duplicate'
            );
            Assert.isNotNull(saveError(patId, newPoint('Email', 'not-an-email', 'Home')));
            Donor360PreferencesController.Point gone = newPoint('Email', 'x@example.org', 'Home');
            gone.key = 'Email|gone@example.org';
            Assert.isTrue(saveError(patId, gone).contains('Refresh'));
        }
    }
}
