import Foundation
import SwiftUI
import UIKit

struct AskQuestionOption: Identifiable, Equatable {
    enum Role: Equatable { case primary, secondary, destructive }
    let id: String
    let label: String
    let role: Role
}

/// A future option question from the server. No production path constructs
/// one yet: the protocol is pending (see the backend todo file). Only the
/// DEBUG fixture and Previews use it.
struct AskChoicePrompt: Equatable, Identifiable {
    let id: String
    let executionId: String
    let title: String
    let body: String?
    let options: [AskQuestionOption]
    let allowsFreeText: Bool
    let expiresAt: Date?
}

/// View model for one question card. Today it carries approvals (real
/// AskProposal data); tomorrow it carries option questions / free text.
///
/// The mapping from AskProposal reproduces AskInlineProposal's decisions
/// exactly, including its status copy branches. No "can decide" condition
/// is relaxed: the store's canDecide is an input, never re-derived here.
/// The phase is computed at render time from a `now` the view supplies, so
/// expiry flips without rebuilding the timeline.
struct AskQuestionModel: Identifiable, Equatable {
    enum Source: Equatable {
        case approval(AskProposal)
        case choice(AskChoicePrompt)
    }
    enum Phase: Equatable {
        case pending
        case submitting
        case recorded
        case succeeded
        case failed
        case skipped
        case expired
        case invalidated
        case unsupported
    }

    let id: String
    let source: Source
    let title: String?
    let details: [String]
    let warnings: [AskApprovalWarning]
    let options: [AskQuestionOption]
    let allowsFreeText: Bool
    let expiresAt: Date?
    let losesAccess: Bool
    let targetName: String?
    let executionID: String
    /// Whether the decide buttons are enabled right now (store.canDecide).
    let canDecide: Bool
    /// Whether a decision for this card is currently being transmitted.
    let deciding: Bool
    let supportsApprovalV2: Bool
    let transientRunning: Bool

    static func make(
        proposal: AskProposal,
        supportsApprovalV2: Bool,
        canDecide: Bool,
        deciding: Bool,
        transientRunning: Bool,
        briefChannelID: String?,
        approveLabel: String,
        rejectLabel: String
    ) -> AskQuestionModel {
        let losesAccess = ["channel.unsubscribe", "channel.delete"].contains(proposal.operation)
            && proposal.payload["channelId"].string == briefChannelID
        // Only a genuinely destructive operation gets the red approve
        // button. Unsubscribing is routine: it gets the theme accent
        // primary treatment, not alarm red.
        let destructiveApprove = proposal.operation.hasSuffix(".delete")
        return AskQuestionModel(
            id: proposal.id,
            source: .approval(proposal),
            title: proposal.summary,
            details: visibleEffects(proposal.effects),
            warnings: proposal.warnings ?? [],
            options: [
                AskQuestionOption(id: "reject", label: rejectLabel, role: .secondary),
                AskQuestionOption(id: "approve", label: approveLabel, role: destructiveApprove ? .destructive : .primary),
            ],
            allowsFreeText: false,
            expiresAt: JSONDate.parse(proposal.expiresAt),
            losesAccess: losesAccess,
            targetName: proposal.target?.name,
            executionID: proposal.executionId,
            canDecide: canDecide,
            deciding: deciding,
            supportsApprovalV2: supportsApprovalV2,
            transientRunning: transientRunning
        )
    }

    /// Effect rows whose value is a bare 否/无 (or English no/none) read
    /// as a debug dump — "订阅状态：否" says nothing a user can act on —
    /// so they are dropped. All other effect rows are kept verbatim.
    static func visibleEffects(_ effects: [String]?) -> [String] {
        (effects ?? []).filter { !isBareNegative($0) }
    }

    static func isBareNegative(_ effect: String) -> Bool {
        let negatives: Set<String> = ["否", "无", "no", "none"]
        let trimmed = effect.trimmingCharacters(in: .whitespacesAndNewlines)
        if negatives.contains(trimmed.lowercased()) { return true }
        for separator in ["：", ":"] {
            if let range = trimmed.range(of: separator, options: .backwards) {
                let value = trimmed[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                if negatives.contains(value.lowercased()) { return true }
            }
        }
        return false
    }

    func phase(at now: Date) -> Phase {
        guard case .approval(let proposal) = source else { return .pending }
        if transientRunning { return .recorded }
        if proposal.businessSucceeded { return .succeeded }
        if proposal.actionStatus == "failed" { return .failed }
        if proposal.status == "expired" { return .expired }
        if proposal.status == "invalidated" { return .invalidated }
        if proposal.actionStatus == "skipped" { return .skipped }
        if ["queued", "running"].contains(proposal.actionStatus ?? "") { return .recorded }
        if !supportsApprovalV2 || !proposal.isV2 { return .unsupported }
        if proposal.status == "pending" && proposal.actionable(at: now) {
            return deciding ? .submitting : .pending
        }
        if proposal.status == "pending" { return .expired }
        return .recorded
    }

    /// The status copy the card shows when it is not pending. Mirrors
    /// AskInlineProposal.statusKey branch for branch.
    func statusKey(at now: Date) -> String? {
        guard case .approval(let proposal) = source else { return nil }
        switch phase(at: now) {
        case .recorded:
            if transientRunning { return "ask.private.status.running" }
            if ["queued", "running"].contains(proposal.actionStatus ?? "") {
                return "ask.v2.decisionRecorded"
            }
            return "ask.private.status.\(proposal.status)"
        case .succeeded: return "ask.private.businessCompleted"
        case .failed: return "ask.private.status.failed"
        case .skipped: return "ask.v2.skipped"
        case .expired: return "ask.private.status.expired"
        case .invalidated: return "ask.private.status.invalidated"
        case .unsupported: return "ask.v2.unavailable"
        case .pending, .submitting: return nil
        }
    }
}

#if DEBUG
extension AskQuestionModel {
    /// Fixture for Previews and DEBUG-only question-card UI. Never used on the
    /// production path: the timeline builder only makes approval models.
    static func choiceFixture() -> AskQuestionModel {
        let prompt = AskChoicePrompt(
            id: "debug-choice-1",
            executionId: "debug-execution-1",
            title: "要把这个频道设为默认订阅吗？",
            body: "之后的新日报会优先用它。",
            options: [
                AskQuestionOption(id: "yes", label: "设为默认", role: .primary),
                AskQuestionOption(id: "no", label: "不用", role: .secondary),
            ],
            allowsFreeText: true,
            expiresAt: nil
        )
        return AskQuestionModel(
            id: prompt.id,
            source: .choice(prompt),
            title: prompt.title,
            details: prompt.body.map { [$0] } ?? [],
            warnings: [],
            options: prompt.options,
            allowsFreeText: true,
            expiresAt: nil,
            losesAccess: false,
            targetName: nil,
            executionID: prompt.executionId,
            canDecide: true,
            deciding: false,
            supportsApprovalV2: true,
            transientRunning: false
        )
    }
}
#endif

// MARK: - View

/// The approval/question card: a theme surface card, not a bubble. Real
/// buttons (≥ 48pt), balanced and the same size: approve as primary accent
/// — destructive red only when the operation deletes — reject as a visibly
/// filled muted secondary. The native `.alert` confirmation is kept, with
/// the loses-access warning in its message. The phase is computed from the
/// timeline's clock, so expiry flips without rebuilding the timeline.
struct AskQuestionCard: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppTypography private var typography

    let model: AskQuestionModel
    @Bindable var store: AskConversationStore
    let briefChannelID: String

    @State private var decision: String?

    private var proposal: AskProposal? {
        if case .approval(let proposal) = model.source { return proposal }
        return nil
    }

    private var headerKey: String {
        switch model.source {
        case .approval: return "ask.question.header"
        case .choice: return "ask.question.header.choice"
        }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            cardContent(now: context.date)
        }
    }

    /// The card itself. Kept out of the TimelineView closure so its
    /// Content type is inferred from this helper alone.
    @ViewBuilder
    private func cardContent(now: Date) -> some View {
        let phase = model.phase(at: now)
        VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.inkSecondary)
                    Text(L10n.string(headerKey, locale: locale))
                        .font(typography.label(13))
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.inkSecondary)
                }
                .accessibilityElement(children: .combine)

                if let title = model.title {
                    Text(title)
                        .font(typography.body(15))
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                ForEach(model.details, id: \.self) { detail in
                    Text(detail)
                        .font(typography.body(14))
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(model.warnings, id: \.code) { warning in
                    Text(warning.message)
                        .font(typography.footnote)
                        .foregroundStyle(Palette.failedForeground)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if model.losesAccess {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 13))
                        Text(L10n.string("ask.private.accessWarning", locale: locale))
                            .font(typography.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(Palette.failedForeground)
                }
                if phase == .pending, let minutes = remainingMinutes(at: now) {
                    Text(L10n.format("ask.question.remainingMinutes", locale: locale, minutes))
                        .font(typography.label(12))
                        .foregroundStyle(Palette.inkTertiary)
                }

                switch phase {
                case .pending, .submitting:
                    // At very large text sizes the two options stack
                    // vertically instead of squeezing side by side.
                    if dynamicTypeSize >= .accessibility3 {
                        VStack(spacing: 12) { optionButtons(disabled: phase == .submitting) }
                    } else {
                        HStack(spacing: 12) { optionButtons(disabled: phase == .submitting) }
                    }
                default:
                    if let key = model.statusKey(at: now) {
                        Text(L10n.string(key, locale: locale))
                            .font(typography.label(12))
                            .foregroundStyle(Palette.inkSecondary)
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.cardStroke(for: env.appearance.style), lineWidth: 0.5)
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("ask-question-\(model.id)")
            .alert(
                L10n.string(decision == "approve" ? "ask.private.approveConfirm" : "ask.private.rejectConfirm", locale: locale),
                isPresented: Binding(get: { decision != nil }, set: { if !$0 { decision = nil } }),
                presenting: decision
            ) { choice in
                Button(L10n.string("common.cancel", locale: locale), role: .cancel) { decision = nil }
                Button(L10n.string(choice == "approve" ? "ask.private.approve" : "ask.private.reject", locale: locale)) {
                    guard let proposal else { decision = nil; return }
                    Task { await store.decide(proposal, decision: choice, sourceChannelID: briefChannelID) }
                }
            } message: { _ in
                if model.losesAccess { Text(L10n.string("ask.private.accessWarning", locale: locale)) }
            }
        }

    @ViewBuilder
    private func optionButtons(disabled: Bool) -> some View {
        ForEach(model.options) { option in
            Button {
                decision = option.id
            } label: {
                Text(option.label)
                    .font(typography.label(15))
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(AskOptionButtonStyle(
                role: option.role,
                accent: env.appearance.accent,
                onAccent: env.appearance.onAccent(for: env.appearance.tint, scheme: colorScheme),
                secondaryFill: Color(uiColor: .secondarySystemFill),
                stroke: Theme.cardStroke(for: env.appearance.style)))
            .accessibilityIdentifier("ask-question-option-\(model.id)-\(option.id)")
            .disabled(!model.canDecide || disabled)
        }
    }

    /// Remaining time, shown only in the last 5 minutes.
    private func remainingMinutes(at now: Date) -> Int? {
        guard let expiresAt = model.expiresAt else { return nil }
        let remaining = expiresAt.timeIntervalSince(now)
        guard remaining > 0, remaining <= 5 * 60 else { return nil }
        return Int(ceil(remaining / 60))
    }
}

/// The option button chrome: primary fills with the theme accent (text in
/// `onAccent`), secondary fills with a muted system fill — visibly filled
/// against the card surface in light and dark mode, where a surface fill
/// would be invisible — destructive fills with the system red. Press
/// feedback is a light fade.
struct AskOptionButtonStyle: ButtonStyle {
    let role: AskQuestionOption.Role
    let accent: Color
    let onAccent: Color
    let secondaryFill: Color
    let stroke: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(foreground)
            .background(background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(border, lineWidth: 0.5)
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
    }

    private var background: Color {
        switch role {
        case .primary: return accent
        case .secondary: return secondaryFill
        case .destructive: return Color.red
        }
    }

    private var foreground: Color {
        switch role {
        case .primary: return onAccent
        case .secondary: return Palette.ink
        case .destructive: return Color.white
        }
    }

    private var border: Color {
        switch role {
        case .secondary: return stroke
        default: return Color.clear
        }
    }
}
