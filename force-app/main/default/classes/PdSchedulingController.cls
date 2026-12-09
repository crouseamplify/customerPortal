/**
 * PD Scheduling page data for the portal (c/pdSchedulingSessions): the user's PD sessions, the topic
 * choices for Strengthen sessions, the account's addresses (training sites and shipping) and the
 * user's contact details and the training contacts they can pick. Read-only for now; saving drafts and requests comes later.
 *
 * Data access runs through PdSchedulingDataService and ShippingAddressDataService, which use the same
 * system-mode scope as the portal flows they replace.
 */
public with sharing class PdSchedulingController {

    private static final String GENERIC_ERROR = 'We couldn’t load your PD sessions. Refresh the page or contact Support.';
    private static final String CATEGORY_STRENGTHEN = 'Strengthen';
    /** Portal statuses still being scheduled; they only show while the purchase is open. */
    private static final Set<String> TO_SCHEDULE_STATUSES = new Set<String>{ 'toSchedule', 'incomplete' };

    /**
     * Portal statuses the page shows, keyed by ServiceAppointment.Customer_Status__c. The values match
     * SESSION_STATUS in c/pdSchedulingUtils. Awaiting Customer Response isn't placed on a tab yet.
     */
    private static final Map<String, String> PORTAL_STATUS_BY_CUSTOMER_STATUS = new Map<String, String>{
        'Available to Schedule' => 'toSchedule',
        'Draft' => 'incomplete',
        'Request Submitted' => 'requestSubmitted',
        'Change Request Submitted' => 'changeRequested',
        'Scheduled' => 'scheduled',
        'Completed' => 'completed'
    };

    /**
     * Everything the PD Scheduling page needs in one call.
     * @return Sessions, topics, addresses, the user's contact and training contacts; empty lists when the user has no PD sessions
     * @throws AuraHandledException with a user-friendly message when loading fails
     * @example
     * PdSchedulingController.Dashboard dashboard = PdSchedulingController.getDashboard();
     */
    @AuraEnabled
    public static Dashboard getDashboard() {
        try {
            Set<Id> accountIds = PdSchedulingDataService.getScopeAccountIds();
            List<ServiceAppointment> appointments = PdSchedulingDataService.getSessions(
                accountIds, PORTAL_STATUS_BY_CUSTOMER_STATUS.keySet()
            );
            Set<Id> openLineItemIds = PdSchedulingDataService.getOpenLineItemIds(toScheduleParentIds(appointments));
            Dashboard dashboard = new Dashboard();
            for (ServiceAppointment appointment : appointments) {
                String status = PORTAL_STATUS_BY_CUSTOMER_STATUS.get(appointment.Customer_Status__c);
                if (TO_SCHEDULE_STATUSES.contains(status) && !openLineItemIds.contains(appointment.ParentRecordId)) {
                    continue;
                }
                dashboard.sessions.add(new SessionRow(appointment, status));
            }
            dashboard.topics = buildTopics(dashboard.sessions);
            ShippingAddressDataService.useDefaultAccount();
            for (Shipping_Address__c address : ShippingAddressDataService.getAddressesInScope()) {
                dashboard.addresses.add(new AddressOption(address));
            }
            dashboard.contact = new ContactInfo(PdSchedulingDataService.getUserContact());
            for (Contact contact : PdSchedulingDataService.getTrainingContacts(accountIds)) {
                dashboard.contacts.add(new ContactOption(contact));
            }
            return dashboard;
        } catch (Exception error) {
            AuraHandledException auraError = new AuraHandledException(GENERIC_ERROR);
            auraError.setMessage(GENERIC_ERROR);
            throw auraError;
        }
    }

    /**
     * Parents of the sessions still to schedule, to check that their line item and work order are open.
     */
    private static Set<Id> toScheduleParentIds(List<ServiceAppointment> appointments) {
        Set<Id> parentIds = new Set<Id>();
        for (ServiceAppointment appointment : appointments) {
            if (TO_SCHEDULE_STATUSES.contains(PORTAL_STATUS_BY_CUSTOMER_STATUS.get(appointment.Customer_Status__c))) {
                parentIds.add(appointment.ParentRecordId);
            }
        }
        return parentIds;
    }

    /**
     * Topic choices for the Strengthen sessions, each tagged with its session's topic key.
     */
    private static List<TopicOption> buildTopics(List<SessionRow> sessions) {
        Set<String> families = new Set<String>();
        Set<String> durations = new Set<String>();
        Set<String> categories = new Set<String>();
        Set<String> topicKeys = new Set<String>();
        for (SessionRow session : sessions) {
            if (session.topicKey != null) {
                families.add(session.topicFamily);
                durations.add(session.topicDuration);
                categories.add(session.category);
                topicKeys.add(session.topicKey);
            }
        }
        List<TopicOption> topics = new List<TopicOption>();
        for (PD_Session_Topic__c topic : PdSchedulingDataService.getTopics(families, durations, categories)) {
            String key = topicKey(topic.Family__c, topic.Duration__c, topic.Category__c);
            if (topicKeys.contains(key)) {
                topics.add(new TopicOption(key, topic));
            }
        }
        return topics;
    }

    private static String topicKey(String family, String duration, String category) {
        return String.join(new List<String>{ family, duration, category }, '|');
    }

    /** Page data returned by getDashboard. */
    public class Dashboard {
        @AuraEnabled public List<SessionRow> sessions = new List<SessionRow>();
        @AuraEnabled public List<TopicOption> topics = new List<TopicOption>();
        @AuraEnabled public List<AddressOption> addresses = new List<AddressOption>();
        @AuraEnabled public ContactInfo contact;
        @AuraEnabled public List<ContactOption> contacts = new List<ContactOption>();
    }

    /** One session card (a PD Service Appointment). */
    public class SessionRow {
        @AuraEnabled public Id id;
        @AuraEnabled public String title;
        @AuraEnabled public String description;
        @AuraEnabled public String status;
        @AuraEnabled public Integer step;
        @AuraEnabled public String poNumber;
        @AuraEnabled public String pqNumber;
        @AuraEnabled public String length;
        @AuraEnabled public String category;
        @AuraEnabled public String productFamily;
        @AuraEnabled public Date completedDate;
        /** Scheduled or requested start and end, for the change request popup; null when not set. */
        @AuraEnabled public Datetime scheduledStart;
        @AuraEnabled public Datetime scheduledEnd;
        /** Matches TopicOption.key for Strengthen sessions; null otherwise. */
        @AuraEnabled public String topicKey;
        private String topicFamily;
        private String topicDuration;

        /**
         * @param appointment Queried ServiceAppointment
         * @param status Portal status (see PORTAL_STATUS_BY_CUSTOMER_STATUS)
         */
        public SessionRow(ServiceAppointment appointment, String status) {
            Product2 product = appointment.Training_Product_Delivered__r;
            this.id = appointment.Id;
            this.title = appointment.Training_Product_Delivered_Name__c;
            this.description = product?.Description;
            this.status = status;
            this.step = appointment.Draft_Step__c?.intValue();
            this.poNumber = appointment.PO_Number__c;
            this.pqNumber = appointment.PQ_Number__c;
            this.length = product?.Professional_Services_Session_Duration__c;
            this.category = appointment.Professional_Services_Session_Category__c;
            this.productFamily = appointment.Product_Family__c;
            this.completedDate = status == 'completed' ? appointment.Date_to_Schedule__c : null;
            this.scheduledStart = appointment.SchedStartTime;
            this.scheduledEnd = appointment.SchedEndTime;
            if (this.category == CATEGORY_STRENGTHEN && product != null) {
                this.topicFamily = product.Family;
                this.topicDuration = product.Professional_Services_Session_Duration__c;
                this.topicKey = topicKey(topicFamily, topicDuration, category);
            }
        }
    }

    /** One topic choice: program, grade band and topic for a topic key. */
    public class TopicOption {
        @AuraEnabled public String key;
        @AuraEnabled public String program;
        @AuraEnabled public String gradeBand;
        @AuraEnabled public String topic;

        /**
         * @param key Topic key (family|duration|category)
         * @param topic Queried PD_Session_Topic__c
         */
        public TopicOption(String key, PD_Session_Topic__c topic) {
            this.key = key;
            this.program = topic.Customer_Facing_Product_Family__c;
            this.gradeBand = topic.Grade_Band__c;
            this.topic = topic.Customer_Facing_Topic__c;
        }
    }

    /** An address the user can pick as a training site or shipping address. */
    public class AddressOption {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String street;
        @AuraEnabled public String city;
        @AuraEnabled public String state;
        @AuraEnabled public String postalCode;
        @AuraEnabled public String country;

        /**
         * @param address Queried Shipping_Address__c
         */
        public AddressOption(Shipping_Address__c address) {
            this.id = address.Id;
            this.name = address.Label__c;
            this.street = String.join(new List<String>{ address.Shipping_Street_1__c ?? '', address.Shipping_Street_2__c ?? '' }, ' ').trim();
            this.city = address.Shipping_City__c;
            this.state = address.Shipping_State__c;
            this.postalCode = address.Shipping_Zip_Postal_Code__c;
            this.country = address.Shipping_Country__c;
        }
    }

    /** The signed-in user's contact: preselects the training contact and prefills the change request. */
    public class ContactInfo {
        @AuraEnabled public Id id;
        @AuraEnabled public String firstName;
        @AuraEnabled public String lastName;
        @AuraEnabled public String email;
        @AuraEnabled public String phone;
        @AuraEnabled public String role = '';

        /**
         * @param contact The user's contact, or null
         */
        public ContactInfo(Contact contact) {
            this.id = contact?.Id;
            this.firstName = contact?.FirstName;
            this.lastName = contact?.LastName;
            this.email = contact?.Email;
            this.phone = contact?.Phone;
        }
    }

    /** A contact the user can pick as the training contact; email and phone show read-only. */
    public class ContactOption {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String title;
        @AuraEnabled public String email;
        @AuraEnabled public String phone;

        /**
         * @param contact Queried Contact
         */
        public ContactOption(Contact contact) {
            this.id = contact.Id;
            this.name = contact.Name;
            this.title = contact.Title;
            this.email = contact.Email;
            this.phone = contact.Phone;
        }
    }
}
