/**
 * Tests for PortalTrackingService.
 */
@IsTest
private class PortalTrackingServiceTest {

    private static final String PAGE_NAME = 'Shipping addresses';
    private static final String STARTED = 'Edit Shipping Address Started';
    private static final String SAVED = 'Shipping Address Edited';

    @IsTest
    static void shouldKeepLastCharactersAndCreateSession_WhenUrlLongAndSessionBlank() {
        PortalTrackingService.TrackingContext context = new PortalTrackingService.TrackingContext();
        context.pageUrl = 'https://example.com/' + 'a'.repeat(300) + 'END';

        Test.startTest();
        Id eventId = PortalTrackingService.logEvent(context, PAGE_NAME, 'Shipping Address Viewed');
        Test.stopTest();

        Portal_Analytics__c event = getEvent(eventId);
        Assert.areEqual(255, event.Page_URL__c.length(), 'URL is cut to the field length');
        Assert.isTrue(event.Page_URL__c.endsWith('END'), 'The end of the URL is kept');
        Assert.isNotNull(event.Session_ID__c, 'A session Id is created when none is passed');
        Assert.areEqual('Admin Portal', event.Environment__c, 'Outside a site the environment is Admin Portal');
        Assert.areEqual(UserInfo.getUserId(), event.User_ID__c, 'Running user is recorded');
    }

    @IsTest
    static void shouldStampEndAndDuration_WhenTaskCompleted() {
        Id eventId = PortalTrackingService.startTask(buildContext(), PAGE_NAME, STARTED, null);

        Test.startTest();
        PortalTrackingService.completeTask(new Portal_Analytics__c(Id = eventId, Event_Type__c = SAVED));
        Test.stopTest();

        Portal_Analytics__c event = getEvent(eventId);
        Assert.areEqual(SAVED, event.Event_Type__c, 'Event type is replaced');
        Assert.isTrue(event.Flow_Completed__c, 'Completed means saved');
        Assert.isNotNull(event.Flow_Duration_Formatted__c, 'Formatted duration is set');
        Assert.isNotNull(event.Flow_End_Time__c, 'End time is set');
    }

    @IsTest
    static void shouldIgnore_WhenTaskBelongsToAnotherUserOrIsAlreadySaved() {
        Id eventId = PortalTrackingService.startTask(buildContext(), PAGE_NAME, STARTED, null);
        Portal_Analytics__c othersEvent = new Portal_Analytics__c(
            Event_Type__c = STARTED, User_ID__c = '005000000000000AAA', Session_ID__c = 'other-session'
        );
        insert othersEvent;
        PortalTrackingService.completeTask(new Portal_Analytics__c(Id = eventId, Event_Type__c = SAVED));

        Test.startTest();
        PortalTrackingService.completeTask(new Portal_Analytics__c(Id = eventId, Event_Type__c = 'Changed again'));
        PortalTrackingService.completeTask(new Portal_Analytics__c(Id = othersEvent.Id, Event_Type__c = SAVED));
        PortalTrackingService.completeTask(null);
        Test.stopTest();

        Assert.areEqual(SAVED, getEvent(eventId).Event_Type__c, 'A saved task is not completed twice');
        Assert.areEqual(STARTED, getEvent(othersEvent.Id).Event_Type__c, 'Another user\'s task is left alone');
    }

    @IsTest
    static void shouldReturnNull_WhenContextOrEventTypeMissing() {
        Test.startTest();
        Id noContext = PortalTrackingService.logEvent(null, PAGE_NAME, 'Shipping Address Viewed');
        Id noEventType = PortalTrackingService.startTask(buildContext(), PAGE_NAME, '', null);
        Test.stopTest();

        Assert.isNull(noContext, 'No context, no event');
        Assert.isNull(noEventType, 'No event type, no event');
    }

    private static PortalTrackingService.TrackingContext buildContext() {
        PortalTrackingService.TrackingContext context = new PortalTrackingService.TrackingContext();
        context.sessionId = 'test-session';
        return context;
    }

    private static Portal_Analytics__c getEvent(Id eventId) {
        return [
            SELECT Event_Type__c, Page_URL__c, Session_ID__c, Environment__c, User_ID__c, Flow_Completed__c,
                   Flow_End_Time__c, Flow_Duration_Formatted__c
            FROM Portal_Analytics__c WHERE Id = :eventId
        ];
    }
}
