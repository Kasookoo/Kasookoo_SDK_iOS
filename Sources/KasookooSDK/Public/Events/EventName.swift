//
//  EventName.swift
//  KasookooSDK
//
//  Defines all event name constants used by the SDK (Section 7 of the spec).
//  These names MUST be identical across React, Kotlin, and Swift SDKs.
//

import Foundation

/// Event name constants for all events the Kasookoo SDK can emit.
///
/// **Cross-platform contract:** The string values here MUST match exactly with
/// the React and Kotlin SDKs to maintain event parity (Section 14).
///
/// ## Example
/// ```swift
/// sdk.on(EventName.callIncoming) { event in
///     // Handle incoming call
/// }
/// ```
public enum EventName {
    
    // MARK: - SDK Lifecycle Events
    
    /// Emitted when the SDK is fully initialized and ready to use.
    public static let sdkReady = "sdk.ready"
    
    /// Emitted when the SDK's connection state changes.
    public static let sdkConnectionChanged = "sdk.connection.changed"
    
    /// Emitted when an unrecoverable error occurs in the SDK.
    public static let sdkError = "sdk.error"
    
    // MARK: - Session Events
    
    /// Emitted when the session is approaching expiry (typically at 80-90% of TTL).
    public static let sessionExpiring = "session.expiring"
    
    /// Emitted when the session has been successfully refreshed.
    public static let sessionRefreshed = "session.refreshed"
    
    /// Emitted when the session has expired and could not be refreshed.
    public static let sessionExpired = "session.expired"
    
    // MARK: - Call Events (App-to-App / WebRTC)
    
    /// Emitted when an incoming call is received.
    public static let callIncoming = "call.incoming"
    
    /// Emitted when an outgoing call starts ringing on the callee's side.
    public static let callRinging = "call.ringing"
    
    /// Emitted when a call has been successfully connected.
    public static let callConnected = "call.connected"
    
    /// Emitted when a call has ended normally.
    public static let callEnded = "call.ended"
    
    /// Emitted when a call failed to connect or was dropped abnormally.
    public static let callFailed = "call.failed"

    /// Emitted when a call is joining the media room, between ringing and
    /// connected. Use it to show "Connecting…".
    public static let callConnecting = "call.connecting"

    // MARK: - In-Call Status Events (app-to-app and SIP)
    //
    // Data always carries `callId` and `isSip` (bool).

    /// The microphone was muted (from the app or the system call screen).
    public static let callMuted = "call.muted"

    /// The microphone was unmuted.
    public static let callUnmuted = "call.unmuted"

    /// The call was put on hold on this device.
    public static let callHeld = "call.held"

    /// The call was resumed from hold.
    public static let callResumed = "call.resumed"

    /// The network dropped and the call's media is reconnecting. Show
    /// "Reconnecting…"; the call is not over.
    public static let callReconnecting = "call.reconnecting"

    /// The call's media reconnected after a network drop.
    public static let callReconnected = "call.reconnected"

    /// The audio route changed during a call. Data carries `routeId`,
    /// `routeName` and `routeKind` when the new route is known.
    public static let audioRouteChanged = "audio.routeChanged"

    // MARK: - SIP Events
    
    /// Emitted when an outgoing SIP call is being placed.
    public static let sipCalling = "sip.calling"
    
    /// A SIP call failed to initiate or was dropped abnormally.
    public static let sipFailed = "sip.failed"
    
    /// Emitted when a SIP call has been connected.
    public static let sipConnected = "sip.connected"
    
    /// Emitted when a SIP call has ended.
    public static let sipEnded = "sip.ended"
    
    // MARK: - Messaging Events
    
    /// Emitted when a new message is received.
    public static let messageReceived = "message.received"
    
    /// Emitted when an outgoing message has been delivered.
    public static let messageSent = "message.sent"
    
    /// Emitted when a message has been read by the recipient.
    public static let messageRead = "message.read"
    
    /// Emitted when a message has been deleted.
    public static let messageDeleted = "message.deleted"
    
    /// Emitted when a conversation's metadata changes (new message, read status, etc.).
    public static let conversationUpdated = "conversation.updated"
    
    // MARK: - Notification Events
    
    /// Emitted when a push notification is received and processed by the SDK.
    public static let notificationReceived = "notification.received"
    
    // MARK: - Helpers
    
    /// All event names supported by the SDK. Useful for validation and testing.
    public static let allEventNames: Set<String> = [
        sdkReady, sdkConnectionChanged, sdkError,
        sessionExpiring, sessionRefreshed, sessionExpired,
        callIncoming, callRinging, callConnected, callEnded, callFailed,
        callConnecting, callMuted, callUnmuted, callHeld, callResumed,
        callReconnecting, callReconnected,
        audioRouteChanged,
        sipCalling, sipConnected, sipEnded, sipFailed,
        messageReceived, messageSent, messageRead, conversationUpdated,
        notificationReceived
    ]
}
