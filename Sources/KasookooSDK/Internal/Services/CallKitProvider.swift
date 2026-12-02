//
//  CallKitProvider.swift
//  KasookooSDK
//
//

import Foundation
import CallKit
import AVFoundation

// MARK: - Delegate Protocol

/// Internal delegate for CallKit user actions.
/// `NotificationService` implements this to receive CallKit callbacks.
internal protocol CallKitProviderDelegate: AnyObject, Sendable {
    func callKitDidAnswerCall(uuid: UUID) async
    /// `callId` and `info` are captured before the mapping is removed, so the
    /// delegate can still act on the call. `info` is nil for calls the SDK
    /// reported itself (outgoing calls and calls accepted in the app).
    func callKitDidEndCall(uuid: UUID, callId: String?, info: IncomingCallInfo?) async
    func callKitDidSetMuted(uuid: UUID, muted: Bool) async
    func callKitDidSetHeld(uuid: UUID, held: Bool) async
    func callKitDidPlayDTMF(uuid: UUID, digits: String) async
    func callKitDidActivateAudioSession() async
    func callKitDidDeactivateAudioSession() async
}

// MARK: - CallKit Provider

/// Wraps `CXProvider` to manage incoming-call UI and bridge user actions.
internal final class CallKitProvider: NSObject, @unchecked Sendable {
    
    // MARK: - Properties
    
    private let provider: CXProvider
    private let callController: CXCallController
    private let logger: Logger
    
    /// Lock protecting all mutable state.
    /// IMPORTANT: This lock is ONLY accessed via synchronous helper methods
    /// below. Async methods call those helpers; the lock never spans an `await`.
    private let lock = NSLock()
    
    private var callIdToUUID: [String: UUID] = [:]
    private var uuidToCallId: [UUID: String] = [:]
    private var callInfoByUUID: [UUID: IncomingCallInfo] = [:]
    /// Calls reported through `CXStartCallAction` (outgoing calls and calls
    /// accepted inside the app). Value: whether the start transaction finished.
    private var startedCallReady: [UUID: Bool] = [:]
    /// Started calls whose media has connected.
    private var connectedUUIDs: Set<UUID> = []
    /// Last mute state known to CallKit, per call. Used to avoid echo loops
    /// between the system mute button and the app's own mute button.
    private var mutedByUUID: [UUID: Bool] = [:]
    private weak var delegate: CallKitProviderDelegate?
    
    // MARK: - Init
    
    init(appName: String, logger: Logger) {
        self.logger = logger
        
        let configuration = CXProviderConfiguration()
        configuration.supportsVideo = false
        configuration.supportedHandleTypes = [.phoneNumber, .emailAddress, .generic]
        configuration.maximumCallGroups = 1
        configuration.maximumCallsPerCallGroup = 1
        
        self.provider = CXProvider(configuration: configuration)
        self.callController = CXCallController()
        
        super.init()
        
        // CallKit invokes delegate methods on the main queue by default (queue: nil)
        provider.setDelegate(self, queue: nil)
        logger.info("CallKit provider initialized for app: \(appName)")
    }
    
    // MARK: - Synchronous Lock-Protected Helpers
    //
    // These are the ONLY places where the lock is touched. All public/internal
    // methods (including async ones) access shared state through these helpers,
    // so the lock is never held across `await`.
    
    private func storeMappings(callId: String, uuid: UUID, info: IncomingCallInfo) {
        lock.lock()
        defer { lock.unlock() }
        callIdToUUID[callId] = uuid
        uuidToCallId[uuid] = callId
        callInfoByUUID[uuid] = info
    }
    
    private func uuidForCallId(_ callId: String) -> UUID? {
        lock.lock()
        defer { lock.unlock() }
        return callIdToUUID[callId]
    }
    
    private func callInfoForUUID(_ uuid: UUID) -> IncomingCallInfo? {
        lock.lock()
        defer { lock.unlock() }
        return callInfoByUUID[uuid]
    }
    
    private func callIdForUUID(_ uuid: UUID) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return uuidToCallId[uuid]
    }
    
    private func removeMapping(uuid: UUID) {
        lock.lock()
        defer { lock.unlock() }
        if let callId = uuidToCallId[uuid] {
            callIdToUUID.removeValue(forKey: callId)
        }
        uuidToCallId.removeValue(forKey: uuid)
        callInfoByUUID.removeValue(forKey: uuid)
        startedCallReady.removeValue(forKey: uuid)
        connectedUUIDs.remove(uuid)
        mutedByUUID.removeValue(forKey: uuid)
    }
    
    /// Reserves a UUID for a call the SDK is about to start in CallKit.
    /// Returns nil when the call is already known to CallKit.
    private func reserveStartedCall(callId: String) -> UUID? {
        lock.lock()
        defer { lock.unlock() }
        guard callIdToUUID[callId] == nil else { return nil }
        let uuid = UUID()
        callIdToUUID[callId] = uuid
        uuidToCallId[uuid] = callId
        startedCallReady[uuid] = false
        return uuid
    }
    
    /// Marks the start transaction finished. Returns whether the call is still
    /// mapped and whether it has already connected.
    private func markStartedCallReady(_ uuid: UUID) -> (mapped: Bool, connected: Bool) {
        lock.lock()
        defer { lock.unlock() }
        guard uuidToCallId[uuid] != nil else { return (false, false) }
        startedCallReady[uuid] = true
        return (true, connectedUUIDs.contains(uuid))
    }
    
    /// Records that a started call connected. Returns true when CallKit
    /// should be told now (first time, and the start transaction is done).
    private func markStartedCallConnected(_ uuid: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let ready = startedCallReady[uuid], !connectedUUIDs.contains(uuid) else { return false }
        connectedUUIDs.insert(uuid)
        return ready
    }
    
    /// Stores the mute state and returns whether it changed.
    private func updateMuted(_ uuid: UUID, muted: Bool) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let previous = mutedByUUID[uuid] ?? false
        mutedByUUID[uuid] = muted
        return previous != muted
    }
    
    private func clearAllMappings() {
        lock.lock()
        defer { lock.unlock() }
        callIdToUUID.removeAll()
        uuidToCallId.removeAll()
        callInfoByUUID.removeAll()
        startedCallReady.removeAll()
        connectedUUIDs.removeAll()
        mutedByUUID.removeAll()
    }
    
    private func setDelegateInternal(_ delegate: CallKitProviderDelegate?) {
        lock.lock()
        defer { lock.unlock() }
        self.delegate = delegate
    }
    
    private func currentDelegate() -> CallKitProviderDelegate? {
        lock.lock()
        defer { lock.unlock() }
        return delegate
    }
    
    // MARK: - Public API
    
    /// Sets the delegate that receives CallKit user actions.
    /// Synchronous; safe to call from any context including actors.
    func setDelegate(_ delegate: CallKitProviderDelegate) {
        setDelegateInternal(delegate)
    }
    
    /// Returns the IncomingCallInfo for a UUID, if known.
    /// Synchronous; safe to call from any context.
    func callInfo(for uuid: UUID) -> IncomingCallInfo? {
        return callInfoForUUID(uuid)
    }
    
    /// Returns the SDK call ID for a UUID, if known.
    func callId(for uuid: UUID) -> String? {
        return callIdForUUID(uuid)
    }
    
    /// Whether a call with this SDK id has already been reported to CallKit.
    /// Used to de-duplicate a call that arrives over both FCM and PushKit.
    func isReported(callId: String) -> Bool {
        return uuidForCallId(callId) != nil
    }
    
    // MARK: - Report Incoming Call
    
    /// Reports an incoming call to CallKit. iOS displays the native incoming-call UI.
    /// MUST be called within 5 seconds of a VoIP push.
    func reportIncomingCall(_ info: IncomingCallInfo) async throws {
        let uuid = UUID()
        
        // Save mappings via sync helper (lock contained inside)
        storeMappings(callId: info.callId, uuid: uuid, info: info)
        
        let update = CXCallUpdate()
        update.remoteHandle = handleForCaller(info.caller)
        update.localizedCallerName = info.displayName
        update.hasVideo = false
        update.supportsDTMF = info.isSipCall
        // Hold is local (KSA-321): microphone off and remote audio stopped.
        // Advertised so "Hold & Accept" works when another call comes in.
        update.supportsHolding = true
        update.supportsGrouping = false
        update.supportsUngrouping = false
        
        logger.info("Reporting incoming call to CallKit: \(info.callId)")
        
        do {
            try await provider.reportNewIncomingCall(with: uuid, update: update)
        } catch {
            // Rejected by the system (Do Not Disturb, blocked caller, duplicate
            // UUID…). Forget the mapping so a later push can report again.
            removeMapping(uuid: uuid)
            throw error
        }
    }
    
    /// Reports a call and ends it at once.
    ///
    /// Since iOS 13 every PushKit VoIP push must result in a call being
    /// reported to CallKit, or the system terminates the app and eventually
    /// stops delivering VoIP pushes to it. A VoIP push that is not an incoming
    /// call (a cancellation, an unrecognised payload) is satisfied this way.
    func reportPlaceholderCallAndEnd() async {
        let uuid = UUID()
        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: .generic, value: "Call ended")
        update.localizedCallerName = "Call ended"
        update.hasVideo = false
        do {
            try await provider.reportNewIncomingCall(with: uuid, update: update)
        } catch {
            logger.debug("Placeholder call not reported: \(error.localizedDescription)")
            return
        }
        provider.reportCall(with: uuid, endedAt: Date(), reason: .remoteEnded)
    }
    
    /// Reports that a previously-reported incoming call was cancelled.
    ///
    /// Called for every way a call can end outside CallKit (remote hang-up,
    /// failure, cancellation push, the host app's own end button), so the
    /// system call UI never outlives the call. A call the user already ended
    /// from the CallKit UI has no mapping any more and is ignored.
    func reportCallEnded(callId: String, reason: CXCallEndedReason) {
        guard let uuid = uuidForCallId(callId) else {
            logger.debug("reportCallEnded: no CallKit call for \(callId)")
            return
        }
        
        logger.info("Reporting call ended to CallKit: \(callId), reason: \(reason.rawValue)")
        provider.reportCall(with: uuid, endedAt: Date(), reason: reason)
        
        removeMapping(uuid: uuid)
    }
    
    // MARK: - Active Calls (outgoing and accepted in the app)
    
    /// Reports a call that did not arrive through CallKit's incoming-call UI:
    /// an outgoing call, or an incoming call accepted inside the app. iOS then
    /// shows the call in the status bar and on the lock screen, with native
    /// mute and end controls. Does nothing if the call is already reported.
    ///
    /// - Parameter isStillLive: checked after the system accepts the call; a
    ///   call that ended meanwhile is removed from CallKit at once.
    func reportActiveCall(
        callId: String,
        remote: Participant,
        supportsDTMF: Bool,
        isStillLive: @Sendable () async -> Bool
    ) async {
        guard let uuid = reserveStartedCall(callId: callId) else { return }
        
        let handle = handleForCaller(remote)
        let name = displayName(for: remote)
        let action = CXStartCallAction(call: uuid, handle: handle)
        action.isVideo = false
        
        do {
            try await callController.request(CXTransaction(action: action))
        } catch {
            logger.warning("CallKit did not accept active call \(callId): \(error.localizedDescription)")
            removeMapping(uuid: uuid)
            return
        }
        
        let update = CXCallUpdate()
        update.remoteHandle = handle
        update.localizedCallerName = name
        update.hasVideo = false
        update.supportsDTMF = supportsDTMF
        update.supportsHolding = true
        update.supportsGrouping = false
        update.supportsUngrouping = false
        provider.reportCall(with: uuid, updated: update)
        
        let state = markStartedCallReady(uuid)
        guard state.mapped, await isStillLive() else {
            // Ended while the system was starting it.
            logger.info("Active call \(callId) ended while being reported to CallKit")
            provider.reportCall(with: uuid, endedAt: Date(), reason: .remoteEnded)
            removeMapping(uuid: uuid)
            return
        }
        
        logger.info("Active call reported to CallKit: \(callId)")
        if state.connected {
            provider.reportOutgoingCall(with: uuid, connectedAt: Date())
        }
    }
    
    /// Tells CallKit a call reported with `reportActiveCall` has connected,
    /// which starts the call timer in the status bar.
    func reportActiveCallConnected(callId: String) {
        guard let uuid = uuidForCallId(callId) else { return }
        if markStartedCallConnected(uuid) {
            provider.reportOutgoingCall(with: uuid, connectedAt: Date())
        }
    }
    
    /// Mirrors a mute change made in the app onto the system call screen.
    func syncMuted(callId: String, muted: Bool) {
        guard let uuid = uuidForCallId(callId), updateMuted(uuid, muted: muted) else { return }
        let action = CXSetMutedCallAction(call: uuid, muted: muted)
        callController.request(CXTransaction(action: action)) { [logger] error in
            if let error {
                logger.debug("CallKit mute sync failed for \(callId): \(error.localizedDescription)")
            }
        }
    }
    
    // MARK: - Helpers
    
    private func displayName(for participant: Participant) -> String {
        if !participant.name.isEmpty { return participant.name }
        if !participant.phoneNumber.isEmpty { return participant.phoneNumber }
        return participant.email
    }
    
    private func handleForCaller(_ caller: Participant) -> CXHandle {
        if !caller.phoneNumber.isEmpty {
            return CXHandle(type: .phoneNumber, value: caller.phoneNumber)
        }
        if !caller.email.isEmpty {
            return CXHandle(type: .emailAddress, value: caller.email)
        }
        return CXHandle(type: .generic, value: caller.name)
    }
}

// MARK: - CXProviderDelegate

extension CallKitProvider: CXProviderDelegate {
    
    func providerDidReset(_ provider: CXProvider) {
        logger.warning("CallKit provider reset")
        clearAllMappings()
    }
    
    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        // Extract Sendable value synchronously
        let uuid: UUID = action.callUUID
        
        // Fulfill synchronously (required: CallKit has tight timing)
        action.fulfill()
        
        logger.info("CallKit: user answered call \(uuid)")
        
        // Notify delegate via detached Task with only Sendable UUID
        let del = currentDelegate()
        Task {
            await del?.callKitDidAnswerCall(uuid: uuid)
        }
    }
    
    func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
        // Requested by `reportActiveCall`; the call itself is already being
        // set up by the SDK, so there is nothing more to do here.
        let uuid: UUID = action.callUUID
        action.fulfill()
        provider.reportOutgoingCall(with: uuid, startedConnectingAt: Date())
    }
    
    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        let uuid: UUID = action.callUUID
        action.fulfill()
        
        logger.info("CallKit: user ended call \(uuid)")
        
        // Read the mapping before removing it; the delegate runs later.
        let callId = callIdForUUID(uuid)
        let info = callInfoForUUID(uuid)
        removeMapping(uuid: uuid)
        
        let del = currentDelegate()
        Task {
            await del?.callKitDidEndCall(uuid: uuid, callId: callId, info: info)
        }
    }
    
    func provider(_ provider: CXProvider, perform action: CXSetMutedCallAction) {
        let uuid: UUID = action.callUUID
        let muted = action.isMuted
        action.fulfill()
        _ = updateMuted(uuid, muted: muted)
        
        logger.info("CallKit: user \(muted ? "muted" : "unmuted") call \(uuid)")
        
        let del = currentDelegate()
        Task {
            await del?.callKitDidSetMuted(uuid: uuid, muted: muted)
        }
    }
    
    func provider(_ provider: CXProvider, perform action: CXPlayDTMFCallAction) {
        let uuid: UUID = action.callUUID
        let digits = action.digits
        action.fulfill()
        
        let del = currentDelegate()
        Task {
            await del?.callKitDidPlayDTMF(uuid: uuid, digits: digits)
        }
    }
    
    func provider(_ provider: CXProvider, perform action: CXSetHeldCallAction) {
        let uuid: UUID = action.callUUID
        let held = action.isOnHold
        action.fulfill()

        logger.info("CallKit: user \(held ? "held" : "resumed") call \(uuid)")

        let del = currentDelegate()
        Task {
            await del?.callKitDidSetHeld(uuid: uuid, held: held)
        }
    }
    
    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        logger.debug("CallKit: audio session activated")
        let del = currentDelegate()
        Task {
            await del?.callKitDidActivateAudioSession()
        }
    }
    
    func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
        logger.debug("CallKit: audio session deactivated")
        let del = currentDelegate()
        Task {
            await del?.callKitDidDeactivateAudioSession()
        }
    }
}
