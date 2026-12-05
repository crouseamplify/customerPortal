import { LightningElement } from 'lwc';
import PdScheduleModal from 'c/pdScheduleModal';
import { SCHEDULING_STEPS, SESSION_STATUS, SESSION_TABS } from 'c/pdSchedulingUtils';
import { MOCK_ADDRESSES, MOCK_CONTACT, MOCK_SESSIONS, MOCK_TOPICS } from 'c/pdSchedulingMockData';

/**
 * "Your Sessions" section of the PD Scheduling page: tabs with counts (All, To Schedule,
 * Scheduled, Completed) and the session cards in two columns. Uses mock data until the
 * Salesforce objects behind PD sessions are known.
 *
 * Cards alternate between the left and right columns (1, 3, 5… left; 2, 4, 6… right), so each
 * column stacks at its own heights, as in the design. In one column, `order` restores the
 * original sequence.
 *
 * "Schedule session" and "Resume scheduling" open c-pdScheduleModal. Each saved step turns the card
 * into "Incomplete (n/3)" with its answers kept in memory; submitting moves it to "Request submitted".
 */
export default class PdSchedulingSessions extends LightningElement {
    sessions = MOCK_SESSIONS.map((session) => ({ ...session }));
    addresses = [...MOCK_ADDRESSES];
    activeTab = SESSION_TABS[0].value;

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
            size: 'medium',
            label: `Schedule ${session.title}`,
            session,
            addresses: this.addresses,
            contact: MOCK_CONTACT,
            topics: MOCK_TOPICS[session.topicKey] || {},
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
