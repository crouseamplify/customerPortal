import { LightningElement, api } from 'lwc';

/**
 * Small status chip with a tinted background and a leading icon (Amplify design).
 * The label carries the meaning; the icon is decorative.
 *
 * @example
 * <c-portal-status-chip label="To Schedule" tone="neutral" icon="warning"></c-portal-status-chip>
 */
export default class PortalStatusChip extends LightningElement {
    /** Chip text. */
    @api label;
    /** Background: `neutral` (gray), `alert` (pale amber) or `success` (mint). */
    @api tone = 'neutral';
    /** Leading icon: `warning`, `check` or `circle`. */
    @api icon;

    get chipClass() {
        return `chip chip_${this.tone}`;
    }

    get isWarning() {
        return this.icon === 'warning';
    }

    get isCheck() {
        return this.icon === 'check';
    }

    get isCircle() {
        return this.icon === 'circle';
    }
}
