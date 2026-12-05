import { api } from 'lwc';
import LightningModal from 'lightning/modal';
import {
    ATTENDEE_TYPES,
    CONTACT_ROLES,
    GRADES,
    SCHEDULING_STEPS,
    SESSION_CATEGORY,
    SESSION_TIME_BOUNDS,
    TRAINING_LOCATIONS
} from 'c/pdSchedulingUtils';

const STEPS = [
    {
        label: 'Dates and time',
        title: 'Choose your preferred dates',
        intro: 'Give us two or three dates that work, and the time the session should run. We’ll confirm the date with you.'
    },
    {
        label: 'Session details',
        title: 'Tell us about the session',
        intro: 'Where the session takes place and who will attend.'
    },
    {
        label: 'Contact and materials',
        title: 'Who should we contact?',
        intro: 'The person we’ll coordinate with about this session.'
    }
];
/** The new-address screen, per address question. */
const ADD_SCREENS = {
    trainingAddressId: {
        title: 'Add a training site',
        intro: 'Where the session will take place. Pick the address from the suggestions to verify it.'
    },
    materialsAddressId: {
        title: 'Add a shipping address',
        intro: 'Where we should ship the training materials. Pick the address from the suggestions to verify it.',
        notice: 'We can’t ship to P.O. boxes. Someone will need to sign for and accept the delivery.'
    }
};
const DATE_LABELS = ['First choice', 'Second choice', 'Third choice (optional)'];
const REQUIRED_DATES = 2;

/**
 * Schedule session popup: three steps (dates and time, session details, contact and materials).
 * Strengthen sessions also ask for a topic; Launch sessions ask where to ship materials.
 * Mock only: answers are kept in memory by the dashboard, nothing is saved to Salesforce.
 *
 * Open with PdScheduleModal.open({ size: 'medium', label, session, addresses, contact, topics,
 * answers, startStep, onstepsaved, onaddressadd }).
 *
 * @fires stepsaved - "Save & Continue" or "Submit request" on a valid step. detail: { step, answers, submitted }
 * @fires addressadd - a new address was added on the new-address screen. detail: { address }
 */
export default class PdScheduleModal extends LightningModal {
    /** Session being scheduled (see c/pdSchedulingMockData). */
    @api session;
    /** The account's addresses. */
    @api addresses = [];
    /** Signed-in user, to prefill the training contact. */
    @api contact = {};
    /** Topic catalog for this session's product: program → grade band → topics. */
    @api topics = {};
    /** Answers saved so far (resume). */
    @api savedAnswers = {};
    /** Step to open on (1–3). */
    @api startStep = 1;

    step = 1;
    answers;
    addedAddresses = [];
    showErrorBanner = false;
    /** Address question the new-address screen is open for (answers key), or null. */
    addingField = null;
    isSavingAddress = false;
    /** The step slides back in after the new-address screen closes. */
    isReturningFromAdd = false;
    /** After render: 'top' scrolls to the top of the popup, otherwise the answers key of the picker to show. */
    scrollTarget;

    timeBounds = SESSION_TIME_BOUNDS;
    locationChoices = TRAINING_LOCATIONS;
    attendeeTypes = ATTENDEE_TYPES;
    grades = GRADES;
    contactRoles = CONTACT_ROLES;

    connectedCallback() {
        // Opts this modal into the portal style: the site's head markup hides the built-in X for it.
        this.setAttribute('data-portal-modal', '');
        const saved = this.savedAnswers || {};
        this.answers = {
            dates: ['', '', ''],
            attendeeTypes: [],
            grades: [],
            ...saved,
            contact: { ...this.contact, ...(saved.contact || {}) }
        };
        this.step = Math.min(Math.max(Number(this.startStep) || 1, 1), SCHEDULING_STEPS);
    }

    renderedCallback() {
        if (!this.scrollTarget) {
            return;
        }
        const target = this.scrollTarget;
        this.scrollTarget = undefined;
        if (target === 'top') {
            this.template.querySelector('.wizard')?.scrollIntoView({ block: 'start' });
            this.refs.addressForm?.focus();
            return;
        }
        this.template.querySelector(`c-portal-address-picker[data-field="${target}"]`)?.scrollIntoView({ block: 'center' });
    }

    // ---------- Step state ----------

    get isStep1() {
        return this.step === 1;
    }

    get isStep2() {
        return this.step === 2;
    }

    get isStep3() {
        return this.step === 3;
    }

    get stepItems() {
        return STEPS.map((item, index) => {
            const number = index + 1;
            const classes = ['step'];
            if (number === this.step) {
                classes.push('step_active');
            } else if (number < this.step) {
                classes.push('step_done');
            }
            return {
                number,
                label: item.label,
                showConnector: index > 0,
                className: classes.join(' '),
                ariaCurrent: number === this.step ? 'step' : null
            };
        });
    }

    get isAdding() {
        return Boolean(this.addingField);
    }

    get addScreen() {
        return ADD_SCREENS[this.addingField] || {};
    }

    get stepLabel() {
        return STEPS[this.step - 1].label;
    }

    get stepScreenClass() {
        return this.isReturningFromAdd ? 'screen screen_from-left' : 'screen';
    }

    get stepTitle() {
        return STEPS[this.step - 1].title;
    }

    get stepIntro() {
        return STEPS[this.step - 1].intro;
    }

    get showBack() {
        return this.step > 1;
    }

    get nextLabel() {
        return this.step === SCHEDULING_STEPS ? 'Submit request' : 'Save & Continue';
    }

    // ---------- Step 1 ----------

    get minDate() {
        const today = new Date();
        const pad = (value) => String(value).padStart(2, '0');
        return `${today.getFullYear()}-${pad(today.getMonth() + 1)}-${pad(today.getDate())}`;
    }

    get dateFields() {
        return DATE_LABELS.map((label, index) => ({
            index,
            label,
            value: this.answers.dates[index],
            required: index < REQUIRED_DATES
        }));
    }

    // ---------- Step 2 ----------

    get addressList() {
        return [...(this.addresses || []), ...this.addedAddresses];
    }

    get isOnsite() {
        return this.answers.location === 'Onsite';
    }

    get isStrengthen() {
        return this.session?.category === SESSION_CATEGORY.STRENGTHEN;
    }

    get programOptions() {
        return Object.keys(this.topics || {}).map((value) => ({ label: value, value }));
    }

    get gradeBandOptions() {
        const bands = (this.topics || {})[this.answers.program] || {};
        return Object.keys(bands).map((value) => ({ label: value, value }));
    }

    get topicOptions() {
        const bands = (this.topics || {})[this.answers.program] || {};
        return (bands[this.answers.gradeBand] || []).map((value) => ({ label: value, value }));
    }

    get noProgram() {
        return !this.answers.program;
    }

    get noGradeBand() {
        return !this.answers.gradeBand;
    }

    // ---------- Step 3 ----------

    get isLaunch() {
        return this.session?.category === SESSION_CATEGORY.LAUNCH;
    }

    get trainingSite() {
        return this.isOnsite ? this.addressList.find((address) => address.id === this.answers.trainingAddressId) : null;
    }

    get canShipToSite() {
        return Boolean(this.trainingSite);
    }

    get shipToSiteLabel() {
        return `Ship training materials to the training site (${this.trainingSite?.name})?`;
    }

    get showMaterialsPicker() {
        return !this.canShipToSite || this.answers.materialsToSite === 'No';
    }

    // ---------- Handlers ----------

    handleDateChange(event) {
        const dates = [...this.answers.dates];
        dates[Number(event.target.dataset.index)] = event.detail.value || '';
        this.setAnswer('dates', dates);
        this.markDuplicateDates();
        // Show the duplicate message (or clear it) right away on the changed and every filled-in date.
        this.template.querySelectorAll('.date-input').forEach((field) => {
            if (field.value || field === event.target) {
                field.reportValidity();
            }
        });
    }

    handleValueChange(event) {
        this.setAnswer(event.target.dataset.field, event.detail.value);
    }

    handleProgramChange(event) {
        this.answers = { ...this.answers, program: event.detail.value, gradeBand: '', topic: '' };
    }

    handleGradeBandChange(event) {
        this.answers = { ...this.answers, gradeBand: event.detail.value, topic: '' };
    }

    handleContactChange(event) {
        this.setAnswer('contact', { ...this.answers.contact, [event.target.dataset.contact]: event.detail.value });
    }

    handleAddRequest(event) {
        this.addingField = event.target.dataset.field;
        this.showErrorBanner = false;
        this.scrollTarget = 'top';
    }

    handleCancelAdd() {
        this.isReturningFromAdd = true;
        this.scrollTarget = this.addingField;
        this.addingField = null;
    }

    /** Adds the new address, selects it for the question that asked, and returns to the step. */
    async handleUseAddress() {
        this.isSavingAddress = true;
        const address = await this.refs.addressForm.getAddress();
        this.isSavingAddress = false;
        if (!address) {
            return;
        }
        this.addedAddresses = [...this.addedAddresses, address];
        this.dispatchEvent(new CustomEvent('addressadd', { detail: { address } }));
        this.setAnswer(this.addingField, address.id);
        this.handleCancelAdd();
    }

    handleClose() {
        this.close();
    }

    handleBack() {
        this.showErrorBanner = false;
        this.step -= 1;
    }

    handleNext() {
        if (!this.validateStep()) {
            this.showErrorBanner = true;
            return;
        }
        this.showErrorBanner = false;
        const submitted = this.step === SCHEDULING_STEPS;
        this.dispatchEvent(new CustomEvent('stepsaved', {
            detail: { step: this.step, answers: this.cleanAnswers(), submitted }
        }));
        if (submitted) {
            this.close('submitted');
            return;
        }
        this.step += 1;
    }

    setAnswer(field, value) {
        this.answers = { ...this.answers, [field]: value };
        this.showErrorBanner = false;
    }

    /**
     * Shows field errors on the current step (only after Save is clicked) and reports whether it's valid.
     * @returns {boolean} True when every field on the step is valid
     */
    validateStep() {
        if (this.isStep1) {
            this.markDuplicateDates();
        }
        const baseFields = [...this.template.querySelectorAll('lightning-input, lightning-combobox, lightning-textarea')];
        const customFields = [...this.template.querySelectorAll('.validate')];
        const results = [
            ...baseFields.map((field) => field.reportValidity()),
            ...customFields.map((field) => (field.reportValidity ? field.reportValidity() : field.validate()))
        ];
        return results.every(Boolean);
    }

    markDuplicateDates() {
        const seen = new Set();
        this.template.querySelectorAll('.date-input').forEach((field) => {
            const value = field.value;
            field.setCustomValidity(value && seen.has(value) ? 'You already chose this date. Pick a different one.' : '');
            if (value) {
                seen.add(value);
            }
        });
    }

    /** Drops answers to questions that no longer apply (e.g. a training site after switching to Remote). */
    cleanAnswers() {
        const answers = { ...this.answers };
        if (!this.isOnsite) {
            delete answers.trainingAddressId;
        }
        if (this.isLaunch && !this.showMaterialsPicker) {
            delete answers.materialsAddressId;
        }
        return answers;
    }
}
