@isTest
public class GenericAddressValidationControllerTest {
    
    @TestSetup
    static void setupTestData() {
        // Create a test page reference since we're testing Visualforce controller
        PageReference testPage = Page.GenericAddressValidation;
        Test.setCurrentPage(testPage);
    }
    
    @isTest
    static void testConstructorWithAllParameters() {
        // Setup test page with all URL parameters
        PageReference testPage = Page.GenericAddressValidation;
        testPage.getParameters().put('streetLine1', '123 Main St\nSuite 100');
        testPage.getParameters().put('streetLine2', 'Apt 2B');
        testPage.getParameters().put('city', 'New York');
        testPage.getParameters().put('state', 'NY');
        testPage.getParameters().put('postalCode', '10001');
        testPage.getParameters().put('country', 'United States');
        Test.setCurrentPage(testPage);
        
        Test.startTest();
        GenericAddressValidationController controller = new GenericAddressValidationController();
        Test.stopTest();
        
        // Verify constructor properly initializes properties
        System.assertEquals('123 Main St\nSuite 100', controller.originalStreetLine1, 'Original street should be stored');
        System.assertEquals('', controller.streetLine1, 'Street line 1 should be empty to force re-entry');
        System.assertEquals('Apt 2B', controller.streetLine2, 'Street line 2 should be populated');
        System.assertEquals('New York', controller.city, 'City should be populated');
        System.assertEquals('NY', controller.state, 'State should be populated');
        System.assertEquals('10001', controller.postalCode, 'Postal code should be populated');
        System.assertEquals('United States', controller.country, 'Country should be populated');
        System.assertEquals('', controller.lastVerified, 'Last verified should be empty initially');
        System.assertEquals('', controller.addressStatus, 'Address status should be empty initially');
    }
    
    @isTest
    static void testConstructorWithNoParameters() {
        // Setup test page with no URL parameters
        PageReference testPage = Page.GenericAddressValidation;
        Test.setCurrentPage(testPage);
        
        Test.startTest();
        GenericAddressValidationController controller = new GenericAddressValidationController();
        Test.stopTest();
        
        // Verify all properties are empty when no parameters provided
        System.assertEquals('', controller.originalStreetLine1, 'Original street should be empty');
        System.assertEquals('', controller.streetLine1, 'Street line 1 should be empty');
        System.assertEquals('', controller.streetLine2, 'Street line 2 should be empty');
        System.assertEquals('', controller.city, 'City should be empty');
        System.assertEquals('', controller.state, 'State should be empty');
        System.assertEquals('', controller.postalCode, 'Postal code should be empty');
        System.assertEquals('', controller.country, 'Country should be empty');
    }
    
    @isTest
    static void testConstructorWithNullParameters() {
        // Setup test page with null URL parameters
        PageReference testPage = Page.GenericAddressValidation;
        testPage.getParameters().put('streetLine1', null);
        testPage.getParameters().put('city', null);
        testPage.getParameters().put('country', null);
        Test.setCurrentPage(testPage);
        
        Test.startTest();
        GenericAddressValidationController controller = new GenericAddressValidationController();
        Test.stopTest();
        
        // Verify null parameters are handled properly
        System.assertEquals('', controller.originalStreetLine1, 'Null street should become empty string');
        System.assertEquals('', controller.city, 'Null city should become empty string');
        System.assertEquals('', controller.country, 'Null country should become empty string');
    }
    
    @isTest
    static void testSaveWithValidUSAddress() {
        // Setup controller with valid US address
        PageReference testPage = Page.GenericAddressValidation;
        Test.setCurrentPage(testPage);
        GenericAddressValidationController controller = new GenericAddressValidationController();
        
        // Set valid US address data
        controller.streetLine1 = '123 Main St';
        controller.city = 'New York';
        controller.state = 'NY';
        controller.postalCode = '10001';
        controller.country = 'United States';
        
        Test.startTest();
        PageReference result = controller.save();
        Test.stopTest();
        
        // Verify successful validation
        System.assertEquals(null, result, 'Save should return null to stay on page');
        System.assertEquals('Validated', controller.addressStatus, 'Address status should be Validated');
        System.assertNotEquals('', controller.lastVerified, 'Last verified should be set');
        System.assertEquals(false, controller.hasValidationErrors, 'Should have no validation errors');
        System.assertEquals(0, controller.validationMessages.size(), 'Should have no validation messages');
    }
    
    @isTest
    static void testSaveWithValidCanadianAddress() {
        // Setup controller with valid Canadian address
        PageReference testPage = Page.GenericAddressValidation;
        Test.setCurrentPage(testPage);
        GenericAddressValidationController controller = new GenericAddressValidationController();
        
        // Set valid Canadian address data
        controller.streetLine1 = '123 Main St';
        controller.city = 'Toronto';
        controller.state = 'ON';
        controller.postalCode = 'M5V 3A8';
        controller.country = 'Canada';
        
        Test.startTest();
        PageReference result = controller.save();
        Test.stopTest();
        
        // Verify successful validation
        System.assertEquals(null, result, 'Save should return null to stay on page');
        System.assertEquals('Validated', controller.addressStatus, 'Address status should be Validated');
        System.assertNotEquals('', controller.lastVerified, 'Last verified should be set');
        System.assertEquals(false, controller.hasValidationErrors, 'Should have no validation errors');
    }
    
    @isTest
    static void testSaveWithValidInternationalAddress() {
        // Setup controller with valid international address
        PageReference testPage = Page.GenericAddressValidation;
        Test.setCurrentPage(testPage);
        GenericAddressValidationController controller = new GenericAddressValidationController();
        
        // Set valid international address data (only city required)
        controller.streetLine1 = '123 Main St';
        controller.city = 'London';
        controller.country = 'United Kingdom';
        
        Test.startTest();
        PageReference result = controller.save();
        Test.stopTest();
        
        // Verify successful validation
        System.assertEquals(null, result, 'Save should return null to stay on page');
        System.assertEquals('Validated', controller.addressStatus, 'Address status should be Validated');
        System.assertNotEquals('', controller.lastVerified, 'Last verified should be set');
        System.assertEquals(false, controller.hasValidationErrors, 'Should have no validation errors');
    }
    
    @isTest
    static void testSaveWithMissingUSFields() {
        // Setup controller with incomplete US address
        PageReference testPage = Page.GenericAddressValidation;
        Test.setCurrentPage(testPage);
        GenericAddressValidationController controller = new GenericAddressValidationController();
        
        // Set incomplete US address (missing required fields)
        controller.country = 'United States';
        // Missing streetLine1, postalCode
        
        Test.startTest();
        PageReference result = controller.save();
        Test.stopTest();
        
        // Verify validation errors
        System.assertEquals(null, result, 'Save should return null to stay on page');
        System.assertNotEquals('Validated', controller.addressStatus, 'Address status should not be Validated');
        System.assertEquals(true, controller.hasValidationErrors, 'Should have validation errors');
        System.assertEquals(2, controller.validationMessages.size(), 'Should have 2 validation messages');
        
        // Check specific error messages
        Boolean hasStreetError = false;
        Boolean hasPostalError = false;
        for (String message : controller.validationMessages) {
            if (message.contains('Street Line 1')) hasStreetError = true;
            if (message.contains('Postal Code')) hasPostalError = true;
        }
        System.assertEquals(true, hasStreetError, 'Should have street line error');
        System.assertEquals(true, hasPostalError, 'Should have postal code error');
    }
    
    @isTest
    static void testSaveWithMissingInternationalCity() {
        // Setup controller with incomplete international address
        PageReference testPage = Page.GenericAddressValidation;
        Test.setCurrentPage(testPage);
        GenericAddressValidationController controller = new GenericAddressValidationController();
        
        // Set incomplete international address (missing city)
        controller.streetLine1 = '123 Main St';
        controller.country = 'France';
        // Missing city
        
        Test.startTest();
        PageReference result = controller.save();
        Test.stopTest();
        
        // Verify validation errors
        System.assertEquals(null, result, 'Save should return null to stay on page');
        System.assertEquals(true, controller.hasValidationErrors, 'Should have validation errors');
        System.assertEquals(1, controller.validationMessages.size(), 'Should have 1 validation message');
        System.assertEquals(true, controller.validationMessages[0].contains('City'), 'Should have city error message');
    }
    
    @isTest
    static void testSaveWithMissingCountry() {
        // Setup controller with no country specified
        PageReference testPage = Page.GenericAddressValidation;
        Test.setCurrentPage(testPage);
        GenericAddressValidationController controller = new GenericAddressValidationController();
        
        // Set address with no country (defaults to US/Canada validation)
        controller.streetLine1 = '123 Main St';
        controller.postalCode = '10001';
        // Missing country
        
        Test.startTest();
        PageReference result = controller.save();
        Test.stopTest();
        
        // Verify validation errors for missing country
        System.assertEquals(true, controller.hasValidationErrors, 'Should have validation errors');
        Boolean hasCountryError = false;
        for (String message : controller.validationMessages) {
            if (message.contains('Country')) hasCountryError = true;
        }
        System.assertEquals(true, hasCountryError, 'Should have country error message');
    }
    
    @isTest
    static void testCancel() {
        // Setup controller
        PageReference testPage = Page.GenericAddressValidation;
        Test.setCurrentPage(testPage);
        GenericAddressValidationController controller = new GenericAddressValidationController();
        
        Test.startTest();
        PageReference result = controller.cancel();
        Test.stopTest();
        
        // Verify cancel returns null to stay on page
        System.assertEquals(null, result, 'Cancel should return null to stay on page');
    }
    
    @isTest
    static void testGetCurrentDomain() {
        // Setup controller
        PageReference testPage = Page.GenericAddressValidation;
        Test.setCurrentPage(testPage);
        GenericAddressValidationController controller = new GenericAddressValidationController();
        
        Test.startTest();
        String domain = controller.getCurrentDomain();
        Test.stopTest();
        
        // Verify domain is returned
        System.assertNotEquals(null, domain, 'Domain should not be null');
        System.assertNotEquals('', domain, 'Domain should not be empty');
        System.assertEquals(true, domain.startsWith('https://'), 'Domain should start with https://');
    }
    
    @isTest
    static void testGetValidatedAddressJson() {
        // Setup controller with address data
        PageReference testPage = Page.GenericAddressValidation;
        Test.setCurrentPage(testPage);
        GenericAddressValidationController controller = new GenericAddressValidationController();
        
        // Set address data
        controller.streetLine1 = '123 Main St';
        controller.streetLine2 = 'Apt 2B';
        controller.city = 'New York';
        controller.state = 'NY';
        controller.postalCode = '10001';
        controller.country = 'United States';
        controller.lastVerified = '2024-01-01T12:00:00Z';
        controller.addressStatus = 'Validated';
        
        Test.startTest();
        String jsonResult = controller.getValidatedAddressJson();
        Test.stopTest();
        
        // Verify JSON is returned and contains expected data
        System.assertNotEquals(null, jsonResult, 'JSON result should not be null');
        System.assertNotEquals('', jsonResult, 'JSON result should not be empty');
        
        // Parse JSON to verify structure
        Map<String, Object> parsedJson = (Map<String, Object>) JSON.deserializeUntyped(jsonResult);
        System.assertEquals('addressValidated', parsedJson.get('action'), 'Action should be addressValidated');
        System.assertEquals('123 Main St', parsedJson.get('streetLine1'), 'Street line 1 should match');
        System.assertEquals('Apt 2B', parsedJson.get('streetLine2'), 'Street line 2 should match');
        System.assertEquals('New York', parsedJson.get('city'), 'City should match');
        System.assertEquals('NY', parsedJson.get('state'), 'State should match');
        System.assertEquals('10001', parsedJson.get('postalCode'), 'Postal code should match');
        System.assertEquals('United States', parsedJson.get('country'), 'Country should match');
        System.assertEquals('2024-01-01T12:00:00Z', parsedJson.get('lastVerified'), 'Last verified should match');
        System.assertEquals('Validated', parsedJson.get('addressStatus'), 'Address status should match');
    }
    
    @isTest
    static void testValidateAddressFieldsPrivateMethod() {
        // Test the private validation method indirectly through save()
        PageReference testPage = Page.GenericAddressValidation;
        Test.setCurrentPage(testPage);
        GenericAddressValidationController controller = new GenericAddressValidationController();
        
        // Test with empty address to trigger validation errors
        Test.startTest();
        controller.save();
        Test.stopTest();
        
        // Verify validation was called and errors were set
        System.assertEquals(true, controller.hasValidationErrors, 'Should have validation errors for empty address');
        System.assertEquals(true, controller.validationMessages.size() > 0, 'Should have validation messages');
    }
    
    @isTest
    static void testGetGenericAddressValidationUrl() {
        Test.startTest();
        Map<String,String> urlConfig = GenericAddressValidationController.getGenericAddressValidationUrl();
        Test.stopTest();

        // Verify the map is returned with both required keys
        System.assertNotEquals(null, urlConfig, 'URL config map should not be null');
        System.assertEquals(true, urlConfig.containsKey('relativePath'), 'Should contain relativePath key');
        System.assertEquals(true, urlConfig.containsKey('absoluteUrl'), 'Should contain absoluteUrl key');
        System.assertNotEquals('', urlConfig.get('relativePath'), 'relativePath should not be empty');
        System.assertNotEquals('', urlConfig.get('absoluteUrl'), 'absoluteUrl should not be empty');
    }

    @isTest
    static void testGetGenericAddressValidationUrlInSiteContext() {
        GenericAddressValidationController.isSiteContext = true;

        Test.startTest();
        Map<String,String> urlConfig = GenericAddressValidationController.getGenericAddressValidationUrl();
        Test.stopTest();

        System.assertEquals(urlConfig.get('relativePath'), urlConfig.get('absoluteUrl'),
            'Site users should get the site-relative path for both keys');
    }

    @isTest
    static void testGetGenericAddressValidationUrlOutsideSiteContext() {
        GenericAddressValidationController.isSiteContext = false;

        Test.startTest();
        Map<String,String> urlConfig = GenericAddressValidationController.getGenericAddressValidationUrl();
        Test.stopTest();

        String expectedUrl = 'https://' + DomainCreator.getVisualforceHostname(null) + '/apex/GenericAddressValidation';
        System.assertEquals(expectedUrl, urlConfig.get('absoluteUrl'),
            'Internal users should get the org Visualforce domain, never the portal custom domain');
    }

    @isTest
    static void testPropertyGettersAndSetters() {
        // Setup controller
        PageReference testPage = Page.GenericAddressValidation;
        Test.setCurrentPage(testPage);
        GenericAddressValidationController controller = new GenericAddressValidationController();
        
        Test.startTest();
        // Test setting properties
        controller.streetLine1 = 'Test Street';
        controller.streetLine2 = 'Test Apt';
        controller.city = 'Test City';
        controller.state = 'Test State';
        controller.postalCode = 'Test Zip';
        controller.country = 'Test Country';
        controller.lastVerified = 'Test Date';
        controller.addressStatus = 'Test Status';
        
        // Test getting properties
        System.assertEquals('Test Street', controller.streetLine1);
        System.assertEquals('Test Apt', controller.streetLine2);
        System.assertEquals('Test City', controller.city);
        System.assertEquals('Test State', controller.state);
        System.assertEquals('Test Zip', controller.postalCode);
        System.assertEquals('Test Country', controller.country);
        System.assertEquals('Test Date', controller.lastVerified);
        System.assertEquals('Test Status', controller.addressStatus);
        Test.stopTest();
    }
}