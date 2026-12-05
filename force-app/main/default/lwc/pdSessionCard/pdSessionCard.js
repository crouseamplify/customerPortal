import { LightningElement, api } from 'lwc';
import { SESSION_STATUS, SCHEDULING_STEPS } from 'c/pdSchedulingUtils';

/** Chip and action per status. */
const STATUS_VIEW = {
    [SESSION_STATUS.TO_SCHEDULE]: { label: 'To Schedule', tone: 'neutral', icon: 'warning', action: 'Schedule session', actionIcon: 'utility:event', event: 'schedule' },
    [SESSION_STATUS.INCOMPLETE]: { label: 'Incomplete', tone: 'alert', icon: 'warning', action: 'Resume scheduling', actionIcon: 'utility:event', event: 'resume' },
    [SESSION_STATUS.REQUEST_SUBMITTED]: { label: 'Request submitted', tone: 'neutral', icon: 'circle', action: 'Request a change', actionIcon: 'utility:edit', event: 'requestchange' },
    [SESSION_STATUS.SCHEDULED]: { label: 'Scheduled', tone: 'neutral', icon: 'circle', action: 'Request a change', actionIcon: 'utility:edit', event: 'requestchange' },
    [SESSION_STATUS.CHANGE_REQUESTED]: { label: 'Change requested', tone: 'neutral', icon: 'circle' },
    [SESSION_STATUS.COMPLETED]: { label: 'Completed', tone: 'success', icon: 'check' }
};

/**
 * One PD session card: title, description, status chip, the Schedule / Resume action and an
 * expandable Session Details panel.
 *
 * @fires schedule - "Schedule session" clicked. detail: { sessionId }
 * @fires resume - "Resume scheduling" clicked. detail: { sessionId }
 * @fires requestchange - "Request a change" clicked (Scheduled and Request submitted). detail: { sessionId }
 */
export default class PdSessionCard extends LightningElement {
    /** Session to show (PdSchedulingController.SessionRow). */
    @api session;

    isExpanded = false;
    isDescriptionExpanded = false;
    /** True when the description runs past three lines, so the Show more link is needed. */
    canExpandDescription = false;

    renderedCallback() {
        const text = this.template.querySelector('.card__description');
        if (text && !this.resizeObserver) {
            // The card width changes with the page, so re-check whether three lines are enough.
            this.resizeObserver = new ResizeObserver(() => this.measureDescription());
            this.resizeObserver.observe(text);
        }
        this.measureDescription();
    }

    disconnectedCallback() {
        this.resizeObserver?.disconnect();
        this.resizeObserver = undefined;
    }

    /** Shows the Show more link only when the clamped description is cut off. */
    measureDescription() {
        // Measure while clamped; once expanded, keep the link so the user can collapse again.
        if (this.isDescriptionExpanded) {
            return;
        }
        const text = this.template.querySelector('.card__description');
        const overflows = Boolean(text) && text.scrollHeight > text.clientHeight + 1;
        if (overflows !== this.canExpandDescription) {
            this.canExpandDescription = overflows;
        }
    }

    get view() {
        return STATUS_VIEW[this.session?.status] || {};
    }

    get chipLabel() {
        const { label } = this.view;
        return this.session?.status === SESSION_STATUS.INCOMPLETE
            ? `${label} (${this.session.step}/${SCHEDULING_STEPS})`
            : label;
    }

    get chipTone() {
        return this.view.tone;
    }

    get chipIcon() {
        return this.view.icon;
    }

    get actionLabel() {
        return this.view.action;
    }

    get actionIcon() {
        return this.view.actionIcon;
    }

    get completedDateLabel() {
        const iso = this.session?.status === SESSION_STATUS.COMPLETED && this.session.completedDate;
        if (!iso) {
            return null;
        }
        // Read as UTC so the date doesn't shift a day in time zones west of UTC.
        const formatted = new Date(`${iso}T00:00:00Z`).toLocaleDateString('en-US', {
            month: 'long',
            day: 'numeric',
            year: 'numeric',
            timeZone: 'UTC'
        });
        return `Completed: ${formatted}`;
    }

    get descriptionClass() {
        return this.isDescriptionExpanded ? 'card__description' : 'card__description card__description_clamped';
    }

    get descriptionAriaExpanded() {
        return this.isDescriptionExpanded ? 'true' : 'false';
    }

    get descriptionToggleLabel() {
        return this.isDescriptionExpanded ? 'Show less' : 'Show more';
    }

    get isCollapsed() {
        return !this.isExpanded;
    }

    get ariaExpanded() {
        return this.isExpanded ? 'true' : 'false';
    }

    get chevronIcon() {
        return this.isExpanded ? 'utility:chevronup' : 'utility:chevrondown';
    }

    get detailsClass() {
        return this.isExpanded ? 'details details_open' : 'details';
    }

    handleAction() {
        this.dispatchEvent(new CustomEvent(this.view.event, { detail: { sessionId: this.session.id } }));
    }

    handleToggleDescription() {
        this.isDescriptionExpanded = !this.isDescriptionExpanded;
    }

    handleToggleDetails() {
        this.isExpanded = !this.isExpanded;
    }
}
