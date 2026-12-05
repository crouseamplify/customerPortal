import { api } from 'lwc';
import LightningModal from 'lightning/modal';
import LOCALE from '@salesforce/i18n/locale';
import TIME_ZONE from '@salesforce/i18n/timeZone';
import {
    CHANGE_REASON_DATE_TIME,
    CHANGE_REASONS,
    PHONE_PATTERN,
    PHONE_PATTERN_MESSAGE,
    SESSION_STATUS,
    SESSION_TIME_BOUNDS,
    buildDateFields,
    cleanPhoneInput,
    markDuplicateDates,
    reportFieldsValidity,
    todayIsoDate
} from 'c/pdSchedulingUtils';

const CONTACT_FIELDS = ['firstName', 'lastName', 'email', 'phone'];

/**
 * Request a change popup for a Scheduled or Request submitted session: what needs to change, details,
 * new preferred dates and time when the date or time changes, and the contact. Front end only: the
 * request is handed to the dashboard and nothing is saved yet (it will become a Case, replacing the PDR).
 *
 * Open with PdChangeRequestModal.open({ size: 'small', label, session, contact, onchangerequested }).
 *
 * @fires changerequested - "Submit request" on a valid form. detail: { request }
 */
export default class PdChangeRequestModal extends LightningModal {
    /** Session to change (PdSchedulingController.SessionRow). */
    @api session;
    /** Signed-in user, to prefill the contact. */
    @api contact = {};

    phonePattern = PHONE_PATTERN;
    phonePatternMessage = PHONE_PATTERN_MESSAGE;

    answers;
    isEditingContact = false;
    showErrorBanner = false;

    changeReasons = CHANGE_REASONS;
    timeBounds = SESSION_TIME_BOUNDS;

    connectedCallback() {
        // Opts this modal into the portal style: the site's head markup hides the built-in X for it.
        this.setAttribute('data-portal-modal', '');
        this.answers = { reasons: [], dates: ['', '', ''], hours: '', details: '', contact: { ...this.contact } };
        // Ask for the contact up front when the profile is missing something.
        this.isEditingContact = CONTACT_FIELDS.some((field) => !this.answers.contact[field]);
    }

    get currentScheduleLabel() {
        return this.session?.status === SESSION_STATUS.SCHEDULED ? 'Currently scheduled:' : 'Requested for:';
    }

    /** "Tue, Feb 2, 2027, 9:00 AM – 12:00 PM" in the user's time zone, or '' when there's no date. */
    get currentSchedule() {
        const { scheduledStart, scheduledEnd } = this.session || {};
        if (!scheduledStart) {
            return '';
        }
        const day = new Intl.DateTimeFormat(LOCALE, {
            weekday: 'short', month: 'short', day: 'numeric', year: 'numeric', timeZone: TIME_ZONE
        }).format(new Date(scheduledStart));
        const time = new Intl.DateTimeFormat(LOCALE, { hour: 'numeric', minute: '2-digit', timeZone: TIME_ZONE });
        const start = time.format(new Date(scheduledStart));
        return scheduledEnd ? `${day}, ${start} – ${time.format(new Date(scheduledEnd))}` : `${day}, ${start}`;
    }

    get isDateTimeChange() {
        return this.answers.reasons.includes(CHANGE_REASON_DATE_TIME);
    }

    get minDate() {
        return todayIsoDate();
    }

    get dateFields() {
        return buildDateFields(this.answers.dates);
    }

    get contactSummary() {
        const { firstName, lastName, email, phone } = this.answers.contact;
        return [[firstName, lastName].filter(Boolean).join(' '), email, phone].filter(Boolean).join(' · ');
    }

    handleReasonsChange(event) {
        this.setAnswer('reasons', event.detail.value);
    }

    handleDateChange(event) {
        const dates = [...this.answers.dates];
        dates[Number(event.target.dataset.index)] = event.detail.value || '';
        this.setAnswer('dates', dates);
        markDuplicateDates(this.template.querySelectorAll('.date-input'));
        // Show the duplicate message (or clear it) right away on the changed and every filled-in date.
        this.template.querySelectorAll('.date-input').forEach((field) => {
            if (field.value || field === event.target) {
                field.reportValidity();
            }
        });
    }

    handleHoursChange(event) {
        this.setAnswer('hours', event.detail.value);
    }

    handleDetailsChange(event) {
        this.setAnswer('details', event.detail.value);
    }

    handleContactChange(event) {
        const key = event.target.dataset.contact;
        const value = key === 'phone' ? cleanPhoneInput(event.target) : event.detail.value;
        this.setAnswer('contact', { ...this.answers.contact, [key]: value });
    }

    handleEditContact() {
        this.isEditingContact = true;
    }

    handleClose() {
        this.close();
    }

    handleSubmit() {
        if (this.isDateTimeChange) {
            markDuplicateDates(this.template.querySelectorAll('.date-input'));
        }
        if (!reportFieldsValidity(this.template)) {
            this.showErrorBanner = true;
            return;
        }
        this.dispatchEvent(new CustomEvent('changerequested', { detail: { request: this.buildRequest() } }));
        this.close('submitted');
    }

    setAnswer(field, value) {
        this.answers = { ...this.answers, [field]: value };
        this.showErrorBanner = false;
    }

    /** The request, without dates and time unless the date or time is changing. */
    buildRequest() {
        const { reasons, details, contact, dates, hours } = this.answers;
        const request = { sessionId: this.session.id, reasons, details, contact };
        if (this.isDateTimeChange) {
            request.dates = dates.filter(Boolean);
            request.hours = hours;
        }
        return request;
    }
}
