/**************************************************
    Name        : GenericAddressValidationController
    Purpose     : Generic controller for address validation without object dependencies
    Created Date: [Current Date]
    Description : Handles address validation for any object using URL parameters
*****************************************************/
public class GenericAddressValidationController {
    
    // Address properties populated from URL parameters
    public String streetLine1 { get; set; }
    public String streetLine2 { get; set; }
    public String city { get; set; }
    public String state { get; set; }
    public String postalCode { get; set; }
    public String country { get; set; }
    
    // Store original street value for JavaScript prompt
    public String originalStreetLine1 { get; private set; }
    
    // Validation status properties
    public String lastVerified { get; set; }
    public String addressStatus { get; set; }
    
    // Internal properties
    public String validationResult { get; private set; }
    public Boolean hasValidationErrors { get; private set; }
    public List<String> validationMessages { get; private set; }
    
    @TestVisible
    private static Boolean isSiteContext = Site.getSiteType() != null;

    public GenericAddressValidationController() {
        // Initialize properties
        this.hasValidationErrors = false;
        this.validationMessages = new List<String>();
        
        // Get URL parameters
        Map<String, String> params = ApexPages.currentPage().getParameters();
        
        // Store original street value but don't populate the field
        this.originalStreetLine1 = params.get('streetLine1') != null ? params.get('streetLine1') : '';
        this.streetLine1 = ''; // Always start empty to force user re-entry
        
        // Populate other address fields from URL parameters
        this.streetLine2 = params.get('streetLine2') != null ? params.get('streetLine2') : '';
        this.city = params.get('city') != null ? params.get('city') : '';
        this.state = params.get('state') != null ? params.get('state') : '';
        this.postalCode = params.get('postalCode') != null ? params.get('postalCode') : '';
        this.country = params.get('country') != null ? params.get('country') : '';
        
        // Initialize validation status
        this.lastVerified = '';
        this.addressStatus = '';
        
        System.debug('GenericAddressValidationController initialized with: ' + 
                    'OriginalStreet1=' + this.originalStreetLine1 + 
                    ', Street1=' + this.streetLine1 + 
                    ', City=' + this.city + 
                    ', State=' + this.state + 
                    ', PostalCode=' + this.postalCode + 
                    ', Country=' + this.country);
    }
    
    public PageReference save() {
        System.debug('GenericAddressValidationController.save() called');
        
        // Clear previous validation messages
        this.validationMessages.clear();
        this.hasValidationErrors = false;
        
        // Perform validation based on country
        validateAddressFields();
        
        if (!this.hasValidationErrors) {
            try {
                // Set validation status
                this.lastVerified = DateTime.now().format('yyyy-MM-dd\'T\'HH:mm:ss\'Z\'');
                this.addressStatus = 'Validated';
                
                System.debug('Address validation successful. LastVerified: ' + this.lastVerified);
                
                // Return null to stay on the page - JavaScript will handle the postMessage
                return null;
            } catch (Exception e) {
                System.debug('Error during address validation: ' + e.getMessage());
                ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.ERROR, 
                    'An error occurred during validation: ' + e.getMessage()));
                return null;
            }
        } else {
            // Add validation messages to page
            for (String message : this.validationMessages) {
                ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.ERROR, message));
            }
            return null;
        }
    }
    
    public PageReference cancel() {
        System.debug('GenericAddressValidationController.cancel() called');
        // Return null to stay on the page - JavaScript will handle the postMessage
        return null;
    }
    
    private void validateAddressFields() {
        // Country-specific validation logic
        if (String.isNotBlank(this.country) && 
            this.country != 'United States' && 
            this.country != 'Canada') {
            
            // For international addresses, only city is required
            if (String.isBlank(this.city)) {
                this.validationMessages.add('City: You must enter a value');
                this.hasValidationErrors = true;
            }
        } else {
            // For US/Canada addresses, require more fields
            if (String.isBlank(this.country)) {
                this.validationMessages.add('Country: You must enter a value');
                this.hasValidationErrors = true;
            }
            
            if (String.isBlank(this.postalCode)) {
                this.validationMessages.add('Postal Code: You must enter a value');
                this.hasValidationErrors = true;
            }
            
            if (String.isBlank(this.streetLine1)) {
                this.validationMessages.add('Street Line 1: You must enter a value');
                this.hasValidationErrors = true;
            }
        }
    }
    
    // Helper method to get current domain for postMessage origin validation
    public String getCurrentDomain() {
        String baseUrl = URL.getOrgDomainUrl().toExternalForm();
        return baseUrl;
    }

    // Method to build validated address object for JavaScript
    public String getValidatedAddressJson() {
        Map<String, Object> validatedAddress = new Map<String, Object>{
            'action' => 'addressValidated',
            'streetLine1' => this.streetLine1,
            'streetLine2' => this.streetLine2,
            'city' => this.city,
            'state' => this.state,
            'postalCode' => this.postalCode,
            'country' => this.country,
            'lastVerified' => this.lastVerified,
            'addressStatus' => this.addressStatus
        };

        return JSON.serialize(validatedAddress);
    }

    /**
     * Returns URL configuration for the generic address validation component
     * Site users get the CMDT site-relative path; internal users get the org Visualforce domain
     * @return Map<String,String> Contains 'relativePath' and 'absoluteUrl' for the VF page
     */
    @AuraEnabled(cacheable=true)
    public static Map<String,String> getGenericAddressValidationUrl() {
        CALM_Automation_Defaults__mdt autoDefaults = CALM_Automation_Defaults__mdt.getInstance('Automation_Default');

        Map<String,String> urlConfig = new Map<String,String>();

        // Get relative path for published site
        if (autoDefaults != null && String.isNotBlank(autoDefaults.Generic_Addrexx_VF_Path__c)) {
            urlConfig.put('relativePath', autoDefaults.Generic_Addrexx_VF_Path__c);
        } else {
            urlConfig.put('relativePath', '/apex/GenericAddressValidation');
        }

        // Internal users (Lightning, Flow Builder, Experience Builder preview) must load the page from
        // the org's own Visualforce domain. Pointing them at the portal's custom domain would run the
        // page as the site guest user. DomainCreator resolves the correct host for sandbox and production.
        urlConfig.put('absoluteUrl',
            'https://' + DomainCreator.getVisualforceHostname(null) + '/apex/GenericAddressValidation');

        // Inside an Experience/Force.com site the relative path is the only URL that works, so
        // site users must never get the internal VF domain. Checked via the platform rather than
        // the browser hostname, because custom domains (e.g. service.amplify.com) defeat hostname checks.
        if (isSiteContext) {
            urlConfig.put('absoluteUrl', urlConfig.get('relativePath'));
        }

        return urlConfig;
    }
}