/**
 * Test helper: a "donor service agent" user with the Donor_360 permission set.
 *
 * The controllers query WITH USER_MODE, so tests must run as a user whose
 * permissions come from the permission set, exactly like a real agent.
 * Assigning the permission set to the running admin inside a test does not
 * change that admin's field access, so we create a fresh user and System.runAs it.
 */
@IsTest
public class Donor360TestUsers {
    private static final String USERNAME_PREFIX = 'donor360.agent.';

    /** Call from @TestSetup (creates the user) and from tests (returns it). */
    public static User agent() {
        List<User> existing = [
            SELECT Id
            FROM User
            WHERE Username LIKE :(USERNAME_PREFIX + '%')
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        if (!existing.isEmpty()) {
            return existing[0];
        }

        Profile standard = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String unique = String.valueOf(Crypto.getRandomInteger()).remove('-');
        User u = new User(
            Username = USERNAME_PREFIX + unique + '@example.com',
            Email = 'donor360.agent@example.com',
            LastName = 'Agent',
            FirstName = 'Donor360',
            Alias = 'd360agt',
            ProfileId = standard.Id,
            TimeZoneSidKey = 'America/Chicago',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        Id psId = [SELECT Id FROM PermissionSet WHERE Name = 'Donor_360' LIMIT 1].Id;
        // runAs avoids MIXED_DML_OPERATION (setup + non-setup DML in one transaction)
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert u;
            insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = psId);
        }
        return u;
    }
}
