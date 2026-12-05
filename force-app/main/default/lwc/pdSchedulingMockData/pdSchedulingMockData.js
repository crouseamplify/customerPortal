import { SESSION_CATEGORY, SESSION_STATUS } from 'c/pdSchedulingUtils';

/**
 * Mock data for the PD Scheduling dashboard and scheduling popup, matching the design screenshots.
 * Replace with Apex once the design is final (see docs/pd-scheduling/custportal-test-data.md).
 *
 * Session shape: `category` drives the popup's conditional questions (Strengthen asks for a topic,
 * Launch asks for a materials shipping address). `topicKey` picks the topic catalog (real topics are
 * matched on the product's family, duration and category). Incomplete sessions carry `step` (last
 * step saved) and `answers` (what the popup saved so far).
 */
const DESCRIPTION = 'Lorem ipsum dolor sit amet, consectetuer adipiscing elit. Aenean commodo ligula eget dolor.';

export const MOCK_SESSIONS = Object.freeze([
    {
        id: 'ela-strengthen-focus',
        title: 'Amplify ELA 2nd Edition Strengthen: Focus Training',
        description: DESCRIPTION,
        status: SESSION_STATUS.TO_SCHEDULE,
        poNumber: 'CKLA25',
        pqNumber: 'PQ 250113-412412',
        length: '1 Hour',
        category: SESSION_CATEGORY.STRENGTHEN,
        topicKey: 'ELA_60',
        productFamily: 'Amplify ELA'
    },
    {
        id: 'ela-coaching',
        title: 'Amplify ELA 2nd Edition Coaching Session',
        description: DESCRIPTION,
        status: SESSION_STATUS.TO_SCHEDULE,
        poNumber: 'CKLA25',
        pqNumber: 'PQ 250113-412413',
        length: 'Half day',
        category: SESSION_CATEGORY.COACH,
        productFamily: 'Amplify ELA'
    },
    {
        id: 'ckla-k5-strengthen-focus',
        title: 'Amplify CKLA 3rd Ed K-5 Strengthen: Focus Training',
        description: DESCRIPTION,
        status: SESSION_STATUS.TO_SCHEDULE,
        poNumber: 'CKLA25',
        pqNumber: 'PQ 250113-412414',
        length: 'Half day',
        category: SESSION_CATEGORY.STRENGTHEN,
        topicKey: 'CKLA_HALF',
        productFamily: 'Amplify CKLA'
    },
    {
        id: 'ckla-coaching',
        title: 'Amplify CKLA 3rd Ed Coaching Session',
        description: DESCRIPTION,
        status: SESSION_STATUS.TO_SCHEDULE,
        poNumber: 'CKLA25',
        pqNumber: 'PQ 250113-412416',
        length: '1 Day',
        category: SESSION_CATEGORY.COACH,
        productFamily: 'Amplify CKLA'
    },
    {
        id: 'ckla-coaching-incomplete',
        title: 'Amplify CKLA 3rd Ed Coaching Session',
        description: DESCRIPTION,
        status: SESSION_STATUS.INCOMPLETE,
        step: 2,
        answers: {
            dates: ['2027-01-12', '2027-01-14', ''],
            hours: '8:30 AM – 3:30 PM',
            location: 'Onsite',
            trainingAddressId: 'addr-central',
            attendeeCount: '24',
            attendeeTypes: ['Teachers', 'Coaches'],
            grades: ['03', '04', '05']
        },
        poNumber: 'CKLA25',
        pqNumber: 'PQ 250113-412418',
        length: '1 Day',
        category: SESSION_CATEGORY.COACH,
        productFamily: 'Amplify CKLA'
    },
    {
        id: 'ckla-launch',
        title: 'Amplify CKLA 3rd Ed K-2 OR 3-5 Initial Training',
        description: DESCRIPTION,
        status: SESSION_STATUS.TO_SCHEDULE,
        poNumber: 'CKLA25',
        pqNumber: 'PQ 250113-412419',
        length: '1 Day',
        category: SESSION_CATEGORY.LAUNCH,
        productFamily: 'Amplify CKLA'
    },
    {
        id: 'ckla-k5-strengthen-scheduled',
        title: 'Amplify CKLA 3rd Ed K-5 Strengthen: Focus Training',
        description: DESCRIPTION,
        status: SESSION_STATUS.SCHEDULED,
        poNumber: 'CKLA25',
        pqNumber: 'PQ 250113-412415',
        length: '1 Hour',
        category: SESSION_CATEGORY.STRENGTHEN,
        productFamily: 'Amplify CKLA'
    },
    {
        id: 'ckla-coaching-completed',
        title: 'Amplify CKLA 3rd Ed Coaching Session',
        description: DESCRIPTION,
        status: SESSION_STATUS.COMPLETED,
        completedDate: '2025-07-30',
        poNumber: 'CKLA25',
        pqNumber: 'PQ 250113-412417',
        length: '2 Hours',
        category: SESSION_CATEGORY.COACH,
        productFamily: 'Amplify CKLA'
    }
]);

/** The account's addresses (Shipping_Address__c records later). */
export const MOCK_ADDRESSES = Object.freeze([
    { id: 'addr-central', name: 'Central Office', street: '1000 Broadway', city: 'Oakland', state: 'CA', postalCode: '94607', country: 'US' },
    { id: 'addr-lincoln', name: 'Lincoln Elementary School', street: '225 11th St', city: 'Oakland', state: 'CA', postalCode: '94607', country: 'US' }
]);

/** The signed-in user, used to prefill the training contact. */
export const MOCK_CONTACT = Object.freeze({
    firstName: 'Courtney',
    lastName: 'Ortega',
    email: 'courtney.ortega@example.org',
    phone: '(510) 555-0142',
    role: ''
});

/**
 * Customer-facing topics by catalog key: program → grade band → topics. Taken from the active
 * PD_Session_Topic__c records for these products (Strengthen, CKLA 1/2 day and Amplify ELA 60 mins).
 */
export const MOCK_TOPICS = Object.freeze({
    CKLA_HALF: {
        CKLA: {
            'K-2': ['Enhancing planning for teachers', 'Enhancing practice for teachers', 'Maximizing Impact: Data-Informed Remediation with the ARG/DERG', 'Writing'],
            '3-5': ['Enhancing planning for teachers', 'Enhancing practice for teachers', 'Maximizing Impact: Data-Informed Remediation with the ARG/DERG', 'Writing'],
            'K-5': ['Data-Driven Instruction for Leaders', 'Data-Driven Instruction for Teachers', 'Enhancing observations for leaders']
        },
        'CKLA/Caminos Biliteracy': {
            'K-2': ['Enhancing planning for teachers', 'Enhancing practice for teachers', 'Writing'],
            '3-5': ['Enhancing planning for teachers', 'Enhancing practice for teachers', 'Writing']
        },
        Caminos: {
            'K-2': ['Enhancing planning for teachers', 'Enhancing practice for teachers', 'Writing'],
            '3-5': ['Enhancing planning for teachers', 'Enhancing practice for teachers', 'Writing']
        }
    },
    ELA_60: {
        'Amplify ELA': {
            '6-8': ['Grading and assessment', 'Increasing student engagement', 'Lesson planning', 'Pacing', 'Teaching with print and digital']
        }
    }
});
