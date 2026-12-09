import { LightningElement, api, wire } from 'lwc';
import { FlowAttributeChangeEvent } from 'lightning/flowSupport';
import getGenericAddressValidationUrl from '@salesforce/apex/GenericAddressValidationController.getGenericAddressValidationUrl';

const DEFAULT_PAGE = 'GenericAddressValidation';
const PAGE_NAME_PATTERN = /^\w+$/;
// Experience Builder (edit canvas and Preview) runs on this host. The Visualforce page can't be
// framed there: the VF session handoff page sends frame-ancestors 'none'.
const SITE_PREVIEW_HOST = /\.(live-)?preview\.salesforce-experience\.com$/;
// Same fields, in the same order, as the Addrexx Visualforce pages.
const PREVIEW_FIELDS = ['Country', 'Zip/Postal Code', 'City', 'State/Province', 'Street Line 1', 'Street Line 2'];

export default class GenericAddrexx extends LightningElement {
    // Input Properties (from Flow)
    @api label = 'Address';
    /**
     * Visualforce page to load. Defaults to GenericAddressValidation; set it to use a variant page
     * (e.g. CustomerPortalLWCAddrexx) that shares the same controller and postMessage contract.
     */
    @api pageName = DEFAULT_PAGE;
    @api required; // DNU — retained for backwards compatibility with existing flow versions
    @api streetLine1 = '';
    @api streetLine2 = '';
    @api city = '';
    @api state = '';
    @api postalCode = '';
    @api country = '';

    // Private backing variables for output properties
    _validatedStreetLine1 = '';
    _validatedStreetLine2 = '';
    _validatedCity = '';
    _validatedState = '';
    _validatedPostalCode = '';
    _validatedCountry = '';
    _validatedLastVerified = '';
    _validatedAddressStatus = '';
    _validationComplete = false;
    _formattedAddress = '';

    // Output Properties — getter-only pattern for outputOnly Flow properties.
    // Flow reads these after FlowAttributeChangeEvent is dispatched; no setter needed.
    @api get validatedStreetLine1() { return this._validatedStreetLine1; }
    @api get validatedStreetLine2() { return this._validatedStreetLine2; }
    @api get validatedCity() { return this._validatedCity; }
    @api get validatedState() { return this._validatedState; }
    @api get validatedPostalCode() { return this._validatedPostalCode; }
    @api get validatedCountry() { return this._validatedCountry; }
    @api get validatedLastVerified() { return this._validatedLastVerified; }
    @api get validatedAddressStatus() { return this._validatedAddressStatus; }
    @api get validationComplete() { return this._validationComplete; }
    @api get formattedAddress() { return this._formattedAddress; }

    // Internal properties
    iframeSrc = '';
    hasRendered = false;
    vfPageUrl = {};
    _boundHandleVFResponse = this.handleVFResponse.bind(this);

    @wire(getGenericAddressValidationUrl)
    wiredVfPageUrl({data}) {
        if (data) {
            const url = window.location.href;
            const hostname = window.location.hostname;
            const pathname = window.location.pathname;

            const isPreviewMode =
                hostname.includes('.preview.') ||
                hostname.includes('sitepreview') ||
                pathname.includes('flexipageEditor') ||
                pathname.includes('flowBuilder') ||
                pathname.includes('flowruntime') ||
                pathname.includes('/flow/') ||
                url.includes('flowdevruntime') ||
                url.includes('builder_platform_interaction') ||
                !hostname.includes('.my.site.com');

            const baseUrl = isPreviewMode ? data.absoluteUrl : data.relativePath;
            // The Apex returns URLs for the default page; swap in a variant page name when set.
            const pageName = PAGE_NAME_PATTERN.test(this.pageName ?? '') ? this.pageName : DEFAULT_PAGE;
            const selectedUrl = baseUrl.replace(new RegExp(`/${DEFAULT_PAGE}$`), `/${pageName}`);

            this.vfPageUrl = { data: selectedUrl };
            this.buildIframeSrc();
        }
    }

    /** True in Experience Builder, where a static stand-in replaces the Visualforce frame. */
    get isSitePreview() {
        return SITE_PREVIEW_HOST.test(window.location.hostname);
    }

    get previewFields() {
        return PREVIEW_FIELDS;
    }

    /** Accessible name for the iframe (WCAG 4.1.2); falls back when the visible label is blank. */
    get frameTitle() {
        return this.label || 'Address entry';
    }

    connectedCallback() {
        window.addEventListener("message", this._boundHandleVFResponse);
        this.buildIframeSrc();
    }

    disconnectedCallback() {
        window.removeEventListener("message", this._boundHandleVFResponse);
    }

    buildIframeSrc() {
        if (!this.vfPageUrl || !this.vfPageUrl.data) {
            return;
        }

        const params = new URLSearchParams({
            streetLine1: this.streetLine1 || '',
            streetLine2: this.streetLine2 || '',
            city: this.city || '',
            state: this.state || '',
            postalCode: this.postalCode || '',
            country: this.country || '',
            scontrolCaching: '1'
        });

        this.iframeSrc = `${this.vfPageUrl.data}?${params.toString()}`;
    }

    renderedCallback() {
        if (!this.hasRendered) {
            this.hasRendered = true;
            if (this.vfPageUrl && this.vfPageUrl.data && !this.iframeSrc) {
                this.buildIframeSrc();
            }
        }
    }

    handleVFResponse(message) {
        if (typeof message.data === 'object' && message.data.action === 'addressValidated') {
            console.log('[GenericAddrexx] postMessage received:', JSON.stringify(message.data));
            const changed = this.hasDataChanged(message.data);
            console.log('[GenericAddrexx] hasDataChanged:', changed, '| current status:', this._validatedAddressStatus, '| incoming status:', message.data.addressStatus);
            if (changed) {
                this.handleAddressUpdate(message.data);
            } else {
                console.log('[GenericAddrexx] Skipped update — data unchanged');
            }
        } else if (message.data === 'cancelValidation') {
            this.handleValidationCancel();
        } else if (typeof message.data === 'object') {
            console.log('[GenericAddrexx] postMessage ignored (unexpected action):', JSON.stringify(message.data));
        }
    }

    handleAddressUpdate(data) {
        // Update private backing variables, then notify Flow via FlowAttributeChangeEvent.
        this._validatedStreetLine1 = data.streetLine1;
        this._validatedStreetLine2 = data.streetLine2;
        this._validatedCity = data.city;
        this._validatedState = data.state;
        this._validatedPostalCode = data.postalCode;
        this._validatedCountry = data.country;
        this._validatedLastVerified = data.lastVerified || new Date().toISOString();
        this._validatedAddressStatus = data.addressStatus || 'Validated';
        this._validationComplete = data.addressStatus === 'Validated';
        this._formattedAddress = data.formattedAddress || '';

        console.log('[GenericAddrexx] handleAddressUpdate — status:', this._validatedAddressStatus, '| complete:', this._validationComplete, '| lastVerified:', this._validatedLastVerified);
        this.dispatchFlowEvents();
    }

    hasDataChanged(newData) {
        return (
            this._validatedStreetLine1 !== newData.streetLine1 ||
            this._validatedStreetLine2 !== newData.streetLine2 ||
            this._validatedCity !== newData.city ||
            this._validatedState !== newData.state ||
            this._validatedPostalCode !== newData.postalCode ||
            this._validatedCountry !== newData.country ||
            this._validatedLastVerified !== newData.lastVerified ||
            this._validatedAddressStatus !== newData.addressStatus ||
            this._formattedAddress !== newData.formattedAddress
        );
    }

    handleValidationCancel() {
        this._validationComplete = false;
        this._validatedAddressStatus = 'Cancelled';
        this.dispatchFlowEvents();
    }

    dispatchFlowEvents() {
        const outputValues = {
            validatedStreetLine1: this._validatedStreetLine1,
            validatedStreetLine2: this._validatedStreetLine2,
            validatedCity: this._validatedCity,
            validatedState: this._validatedState,
            validatedPostalCode: this._validatedPostalCode,
            validatedCountry: this._validatedCountry,
            validatedLastVerified: this._validatedLastVerified,
            validatedAddressStatus: this._validatedAddressStatus,
            validationComplete: this._validationComplete,
            formattedAddress: this._formattedAddress
        };

        console.log('[GenericAddrexx] dispatchFlowEvents:', JSON.stringify(outputValues));
        Object.entries(outputValues).forEach(([prop, value]) => {
            this.dispatchEvent(new FlowAttributeChangeEvent(prop, value));
        });
    }

    @api
    validate() {
        const iframe = this.template.querySelector('iframe');
        if (iframe && iframe.contentWindow) {
            iframe.contentWindow.postMessage('captureValues', '*');
        }

        return { isValid: true };
    }

    get isAddressValidated() {
        return this._validationComplete &&
               this._validatedAddressStatus === 'Validated' &&
               this._validatedStreetLine1;
    }

    get validationStatus() {
        if (!this._validationComplete) {
            return 'Not Started';
        }

        const inputChanged = this.streetLine1 !== this._validatedStreetLine1 ||
                           this.city !== this._validatedCity ||
                           this.state !== this._validatedState ||
                           this.postalCode !== this._validatedPostalCode ||
                           this.country !== this._validatedCountry;

        if (inputChanged) {
            return 'Needs Validation';
        }

        return this._validatedAddressStatus;
    }
}