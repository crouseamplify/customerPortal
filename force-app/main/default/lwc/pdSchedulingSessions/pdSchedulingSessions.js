import { LightningElement } from 'lwc';
import PdChangeRequestModal from 'c/pdChangeRequestModal';
import PdScheduleModal from 'c/pdScheduleModal';
import getDashboard from '@salesforce/apex/PdSchedulingController.getDashboard';
import { SCHEDULING_STEPS, SESSION_STATUS, SESSION_TABS } from 'c/pdSchedulingUtils';

const LOAD_ERROR = 'We couldn’t load your PD sessions. Refresh the page or contact Support.';

/**
 * "Your Sessions" section of the PD Scheduling page: tabs with counts (All, To Schedule,
 * Scheduled, Completed) and the session cards in two columns. Sessions, topics, addresses, the
 * user's contact and the training contact choices come from PdSchedulingController (the user's PD Service Appointments).
 *
 * Cards alternate between the left and right columns (1, 3, 5… left; 2, 4, 6… right), so each
 * column stacks at its own heights, as in the design. In one column, `order` restores the
 * original sequence.
 *
 * "Schedule session" and "Resume scheduling" open c-pdScheduleModal. Each saved step turns the card
 * into "Incomplete (n/3)" with its answers kept in memory; submitting moves it to "Request submitted".
 * "Request a change" (Scheduled and Request submitted) opens c-pdChangeRequestModal; submitting
 * turns the card into "Change requested". Nothing is saved to Salesforce yet, so a reload shows the stored statuses again.
 */
export default class PdSchedulingSessions extends LightningElement {
    sessions = [];
    addresses = [];
    contact = {};
    /** Training contacts the user can pick (PdSchedulingController.ContactOption). */
    contacts = [];
    /** Topic choices per session topic key: program → grade band → topics. */
    topicsByKey = {};
    activeTab = SESSION_TABS[0].value;
    isLoading = true;
    loadError;

    connectedCallback() {
        this.loadDashboard();
    }

    /** Loads the user's sessions and the popup's choices. */
    async loadDashboard() {
        this.isLoading = true;
        this.loadError = undefined;
        try {
            const dashboard = await getDashboard();
            this.sessions = dashboard.sessions.map((session) => ({ ...session }));
            this.addresses = dashboard.addresses;
            this.contact = dashboard.contact || {};
            this.contacts = dashboard.contacts || [];
            this.topicsByKey = groupTopics(dashboard.topics);
        } catch (error) {
            this.loadError = error?.body?.message || LOAD_ERROR;
        } finally {
            this.isLoading = false;
        }
    }

    get tabs() {
        return SESSION_TABS.map(({ value, label, statuses }) => ({
            value,
            label,
            count: this.sessions.filter((session) => statuses.includes(session.status)).length
        }));
    }

    get activeTabLabel() {
        return SESSION_TABS.find((tab) => tab.value === this.activeTab).label;
    }

    get visibleSessions() {
        const { statuses } = SESSION_TABS.find((tab) => tab.value === this.activeTab);
        return this.sessions.filter((session) => statuses.includes(session.status));
    }

    get hasSessions() {
        return this.visibleSessions.length > 0;
    }

    get columns() {
        const columns = [
            { key: 'left', sessions: [] },
            { key: 'right', sessions: [] }
        ];
        this.visibleSessions.forEach((session, index) => {
            columns[index % 2].sessions.push({ session, orderStyle: `order: ${index};` });
        });
        return columns;
    }

    handleTabChange(event) {
        this.activeTab = event.detail.value;
    }

    handleSchedule(event) {
        this.openScheduleModal(event.detail.sessionId);
    }

    handleResume(event) {
        this.openScheduleModal(event.detail.sessionId);
    }

    handleRequestChange(event) {
        this.openChangeRequestModal(event.detail.sessionId);
    }

    /**
     * Opens the change request popup; a submitted request marks the session "Change requested".
     * @param {string} sessionId Session to change
     */
    async openChangeRequestModal(sessionId) {
        const session = this.sessions.find((item) => item.id === sessionId);
        if (!session) {
            return;
        }
        await PdChangeRequestModal.open({
            size: 'small',
            label: `Request a change to ${session.title}`,
            session,
            contact: this.contact,
            onchangerequested: (event) => {
                event.stopPropagation();
                this.sessions = this.sessions.map((item) => (item.id === sessionId
                    ? { ...item, status: SESSION_STATUS.CHANGE_REQUESTED, changeRequest: event.detail.request }
                    : item));
            }
        });
    }

    /**
     * Opens the scheduling popup for a session; a draft reopens on the step after its last saved one.
     * @param {string} sessionId Session to schedule
     */
    async openScheduleModal(sessionId) {
        const session = this.sessions.find((item) => item.id === sessionId);
        if (!session) {
            return;
        }
        const isDraft = session.status === SESSION_STATUS.INCOMPLETE;
        await PdScheduleModal.open({
            // Small (about 640px wide at most) matches the 616px demo popup.
            size: 'small',
            label: `Schedule ${session.title}`,
            session,
            addresses: this.addresses,
            contact: this.contact,
            contacts: this.contacts,
            topics: this.topicsByKey[session.topicKey] || {},
            savedAnswers: session.answers || {},
            startStep: isDraft ? Math.min(session.step + 1, SCHEDULING_STEPS) : 1,
            onstepsaved: (event) => {
                event.stopPropagation();
                this.applySavedStep(sessionId, event.detail);
            },
            onaddressadd: (event) => {
                event.stopPropagation();
                this.addresses = [...this.addresses, event.detail.address];
            }
        });
    }

    /**
     * Records a saved step on the session: a draft at that step, or a submitted request.
     * @param {string} sessionId Session that was saved
     * @param {{step: number, answers: object, submitted: boolean}} detail From the popup's stepsaved event
     */
    applySavedStep(sessionId, { step, answers, submitted }) {
        this.sessions = this.sessions.map((session) => {
            if (session.id !== sessionId) {
                return session;
            }
            return submitted
                ? { ...session, status: SESSION_STATUS.REQUEST_SUBMITTED, step: undefined, answers }
                : { ...session, status: SESSION_STATUS.INCOMPLETE, step: Math.max(session.step || 0, step), answers };
        });
    }
}

/**
 * Nests the flat topic list from Apex by topic key, program and grade band, the shape the popup's
 * Program → Grade band → Topic choices use.
 * @param {Array<{key: string, program: string, gradeBand: string, topic: string}>} topics From getDashboard
 * @returns {Object<string, Object<string, Object<string, string[]>>>} Topics by key, program and grade band
 */
function groupTopics(topics = []) {
    const byKey = {};
    topics.forEach(({ key, program, gradeBand, topic }) => {
        const programs = (byKey[key] = byKey[key] || {});
        const bands = (programs[program] = programs[program] || {});
        (bands[gradeBand] = bands[gradeBand] || []).push(topic);
    });
    return byKey;
}
