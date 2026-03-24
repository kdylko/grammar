//
//  ContentView.swift
//  Grammar_gamer
//
//  Created by Konstantin Dylko on 24/03/2026.
//

import SwiftUI
import Foundation
import Combine

struct ContentView: View {
    @State private var screen: AppScreen = .home
    @State private var settings = GameSettings.default
    @State private var engine: QuizEngine?
    @State private var roundMode: RoundMode = .standard
    @State private var chatScenario: ChatScenario?
    @State private var latestResult: GameResult?
    @State private var lifetimeStats = StatsStore.load()

    @State private var countdownTask: Task<Void, Never>?
    @State private var autoAdvanceTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ZStack {
                backgroundLayer

                switch screen {
                case .home:
                    homeView
                case .quiz:
                    quizView
                case .results:
                    resultsView
                case .progress:
                    progressView
                case .chatScenarios:
                    scenarioPickerView
                case .chatSimulator:
                    chatSimulatorView
                }
            }
            .navigationTitle(navigationTitle)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if screen != .home {
                        Button("Home") {
                            goHome()
                        }
                    }
                }
            }
        }
        .onDisappear {
            cancelTasks()
        }
    }

    private var navigationTitle: String {
        switch screen {
        case .home:
            return "Grammar Gamer"
        case .quiz:
            switch roundMode {
            case .standard:
                return "Quick Round"
            case .mistakeReview:
                return "Mistake Review"
            case .dailyChallenge:
                return "Daily Challenge"
            }
        case .results:
            return "Round Results"
        case .progress:
            return "Progress"
        case .chatScenarios:
            return "Chat Scenarios"
        case .chatSimulator:
            return "Chat Simulator"
        }
    }

    private var backgroundLayer: some View {
        LinearGradient(
            colors: [Color.teal.opacity(0.17), Color.orange.opacity(0.12), Color.white],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    private var homeView: some View {
        ScrollView {
            VStack(spacing: 16) {
                titleCard
                setupCard
                lifetimeCard
                homeButtons
            }
            .padding(20)
        }
    }

    private var titleCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Train grammar with focused, timed rounds.")
                .font(.title3.weight(.semibold))
            Text("Choose your difficulty, pick a category, and track long-term improvement.")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Round Setup")
                .font(.headline)

            Picker("Category", selection: $settings.category) {
                ForEach(GrammarCategory.allCases) { category in
                    Text(category.label).tag(category)
                }
            }
            .pickerStyle(.menu)

            Picker("Difficulty", selection: $settings.difficulty) {
                ForEach(GrammarDifficulty.allCases) { difficulty in
                    Text(difficulty.label).tag(difficulty)
                }
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 6) {
                Text("Questions: \(settings.questionCount)")
                    .font(.subheadline.weight(.medium))
                Slider(value: Binding(
                    get: { Double(settings.questionCount) },
                    set: { settings.questionCount = Int($0.rounded()) }
                ), in: 5...20, step: 1)
                .tint(.teal)
            }

            Toggle("Timed Mode", isOn: $settings.isTimed)

            if settings.isTimed {
                Stepper("Seconds per question: \(settings.secondsPerQuestion)", value: $settings.secondsPerQuestion, in: 8...30)
            }
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var lifetimeCard: some View {
        HStack(spacing: 10) {
            statChip("Games", value: "\(lifetimeStats.totalGames)", color: .teal)
            statChip("Accuracy", value: lifetimeStats.accuracyPercentText, color: .green)
            statChip("Best", value: "\(lifetimeStats.bestScore)", color: .orange)
            statChip("Mistakes", value: "\(lifetimeStats.mistakePrompts.count)", color: .pink)
        }
    }

    private func statChip(_ title: String, value: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private var homeButtons: some View {
        VStack(spacing: 10) {
            Button {
                startRound()
            } label: {
                Text("Start Round")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            Button {
                startDailyChallengeRound()
            } label: {
                Text(lifetimeStats.hasCompletedDailyChallenge(on: Date()) ? "Daily Challenge Completed" : "Start Daily Challenge")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(lifetimeStats.hasCompletedDailyChallenge(on: Date()))

            Button {
                startMistakeReviewRound()
            } label: {
                Text("Practice Mistakes (\(lifetimeStats.mistakePrompts.count))")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(lifetimeStats.mistakePrompts.isEmpty)

            Button {
                screen = .chatScenarios
            } label: {
                Text("Chat Simulator")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button {
                screen = .progress
            } label: {
                Text("View Progress")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    private var quizView: some View {
        Group {
            if let activeEngine = engine {
                VStack(spacing: 14) {
                    quizHeader(activeEngine)

                    if let question = activeEngine.currentQuestion {
                        questionCard(question)
                        optionList(for: question)
                    }

                    Spacer(minLength: 0)
                }
                .padding(20)
            } else {
                ContentUnavailableView("No round active", systemImage: "questionmark.circle")
            }
        }
    }

    private func quizHeader(_ activeEngine: QuizEngine) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                statChip("Mode", value: activeEngine.mode.label, color: .indigo)
                statChip("Score", value: "\(activeEngine.score)", color: .teal)
                statChip("Streak", value: "\(activeEngine.streak)", color: .orange)
                statChip("Left", value: "\(activeEngine.remaining)", color: .green)
                if activeEngine.settings.isTimed {
                    statChip("Time", value: "\(activeEngine.secondsRemaining)s", color: activeEngine.secondsRemaining <= 5 ? .red : .blue)
                }
            }

            ProgressView(value: activeEngine.progress)
                .tint(.teal)
        }
    }

    private func questionCard(_ question: GrammarQuestion) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(question.category.label) • \(question.difficulty.label)")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

            Text(question.prompt)
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)

            if let feedback = engine?.feedback {
                Label {
                    Text(feedback)
                } icon: {
                    Image(systemName: engine?.lastAnswerCorrect == true ? "checkmark.circle.fill" : "xmark.circle.fill")
                }
                .font(.subheadline)
                .foregroundStyle(engine?.lastAnswerCorrect == true ? Color.green : Color.red)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private func optionList(for question: GrammarQuestion) -> some View {
        VStack(spacing: 10) {
            ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                Button {
                    submitAnswer(index)
                } label: {
                    HStack {
                        Text(option)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: optionIcon(index: index, question: question))
                            .foregroundStyle(optionIconColor(index: index, question: question))
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 12).fill(optionBackground(index: index, question: question)))
                }
                .buttonStyle(.plain)
                .disabled(engine?.isLocked == true)
            }

            Button("Skip Question") {
                skipQuestion()
            }
            .buttonStyle(.bordered)
            .disabled(engine?.isLocked == true)
        }
    }

    private func optionIcon(index: Int, question: GrammarQuestion) -> String {
        guard let engine else { return "circle" }
        guard engine.isLocked else { return "circle" }
        if index == question.correctIndex { return "checkmark.circle.fill" }
        if index == engine.selectedAnswerIndex { return "xmark.circle.fill" }
        return "circle"
    }

    private func optionIconColor(index: Int, question: GrammarQuestion) -> Color {
        guard let engine else { return .secondary }
        guard engine.isLocked else { return .secondary }
        if index == question.correctIndex { return .green }
        if index == engine.selectedAnswerIndex { return .red }
        return .secondary
    }

    private func optionBackground(index: Int, question: GrammarQuestion) -> Color {
        guard let engine else { return Color(.secondarySystemBackground) }
        guard engine.isLocked else { return Color(.secondarySystemBackground) }
        if index == question.correctIndex { return .green.opacity(0.20) }
        if index == engine.selectedAnswerIndex { return .red.opacity(0.20) }
        return Color(.secondarySystemBackground)
    }

    private var resultsView: some View {
        Group {
            if let latestResult {
                ScrollView {
                    VStack(spacing: 14) {
                        VStack(spacing: 10) {
                            Text("\(latestResult.score)/\(latestResult.totalQuestions)")
                                .font(.system(size: 42, weight: .bold, design: .rounded))
                                .foregroundStyle(.teal)
                            Text(latestResult.performanceMessage)
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.secondary)
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))

                        HStack(spacing: 10) {
                            statChip("Correct", value: "\(latestResult.correctAnswers)", color: .green)
                            statChip("Incorrect", value: "\(latestResult.incorrectAnswers)", color: .red)
                            statChip("Skipped", value: "\(latestResult.skippedQuestions)", color: .orange)
                            statChip("Best Streak", value: "\(latestResult.bestStreak)", color: .blue)
                        }

                        HStack(spacing: 10) {
                            statChip("Mode", value: latestResult.mode.label, color: .indigo)
                            statChip("Category", value: latestResult.category.label, color: .teal)
                            statChip("Difficulty", value: latestResult.difficulty.label, color: .purple)
                            statChip("Duration", value: latestResult.durationText, color: .mint)
                        }

                        VStack(spacing: 10) {
                            Button("Play Again") {
                                startRound()
                            }
                            .buttonStyle(.borderedProminent)

                            Button("Practice Mistakes") {
                                startMistakeReviewRound()
                            }
                            .buttonStyle(.bordered)
                            .disabled(lifetimeStats.mistakePrompts.isEmpty)

                            Button("Round Setup") {
                                screen = .home
                            }
                            .buttonStyle(.bordered)

                            Button("View Progress") {
                                screen = .progress
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(20)
                }
            } else {
                ContentUnavailableView("No results yet", systemImage: "chart.bar.xaxis")
            }
        }
    }

    private var progressView: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Lifetime Stats")
                        .font(.headline)
                    HStack(spacing: 10) {
                        statChip("Games", value: "\(lifetimeStats.totalGames)", color: .teal)
                        statChip("Questions", value: "\(lifetimeStats.totalQuestions)", color: .blue)
                        statChip("Accuracy", value: lifetimeStats.accuracyPercentText, color: .green)
                    }
                    HStack(spacing: 10) {
                        statChip("Best Score", value: "\(lifetimeStats.bestScore)", color: .orange)
                        statChip("Best Streak", value: "\(lifetimeStats.longestStreak)", color: .pink)
                        statChip("Daily", value: "\(lifetimeStats.currentDailyChallengeStreak)", color: .indigo)
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))

                achievementsCard
                dailyChallengeCard
                analyticsCard

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Recent Rounds")
                            .font(.headline)
                        Spacer()
                        if !lifetimeStats.recentResults.isEmpty {
                            Button("Clear") {
                                lifetimeStats.clearHistory()
                                StatsStore.save(lifetimeStats)
                            }
                            .font(.subheadline)
                        }
                    }

                    HStack {
                        Text("Mistake Bank: \(lifetimeStats.mistakePrompts.count)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if !lifetimeStats.mistakePrompts.isEmpty {
                            Button("Reset Mistakes") {
                                lifetimeStats.clearMistakes()
                                StatsStore.save(lifetimeStats)
                            }
                            .font(.subheadline)
                        }
                    }

                    if lifetimeStats.recentResults.isEmpty {
                        Text("No rounds recorded yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(lifetimeStats.recentResults) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("\(item.score)/\(item.totalQuestions)")
                                        .font(.subheadline.weight(.semibold))
                                    Text("•")
                                    Text("\(item.mode.label), \(item.category.label), \(item.difficulty.label)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Text("\(item.date.formatted(date: .abbreviated, time: .shortened)) • \(item.durationText)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                        }
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
            .padding(20)
        }
    }

    private var achievementsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Achievements")
                .font(.headline)

            ForEach(lifetimeStats.achievements) { achievement in
                HStack {
                    Image(systemName: achievement.unlocked ? "checkmark.seal.fill" : "seal")
                        .foregroundStyle(achievement.unlocked ? Color.green : Color.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(achievement.title)
                            .font(.subheadline.weight(.semibold))
                        Text(achievement.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 4)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var dailyChallengeCard: some View {
        let days = recentChallengeDates

        return VStack(alignment: .leading, spacing: 12) {
            Text("Daily Challenge")
                .font(.headline)

            HStack(spacing: 10) {
                statChip("Current", value: "\(lifetimeStats.currentDailyChallengeStreak)", color: .indigo)
                statChip("Best", value: "\(lifetimeStats.bestDailyChallengeStreak)", color: .blue)
                statChip("Completed", value: "\(lifetimeStats.completedChallengeDays.count)", color: .green)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(days, id: \.self) { day in
                    Circle()
                        .fill(lifetimeStats.hasCompletedDailyChallenge(on: day) ? Color.green : Color(.systemGray5))
                        .overlay {
                            if Calendar.current.isDateInToday(day) {
                                Circle().stroke(Color.indigo, lineWidth: 2)
                            }
                        }
                        .frame(height: 20)
                }
            }

            Text("Last 28 days. Green = completed.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var recentChallengeDates: [Date] {
        let calendar = Calendar.current
        return (0..<28)
            .compactMap { calendar.date(byAdding: .day, value: -$0, to: Date()) }
            .reversed()
    }

    private var analyticsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Category Analytics")
                .font(.headline)

            if lifetimeStats.categoryAnalyticsRows.allSatisfy({ $0.roundsPlayed == 0 }) {
                Text("Play category-specific rounds to unlock category trends.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(lifetimeStats.categoryAnalyticsRows) { row in
                    if row.roundsPlayed > 0 {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(row.category.label)
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text("\(row.accuracyPercent)%")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.teal)
                                Text("(\(row.roundsPlayed) rounds)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color(.systemGray5))
                                    Capsule()
                                        .fill(Color.teal)
                                        .frame(width: max(8, proxy.size.width * row.accuracyRatio))
                                }
                            }
                            .frame(height: 8)

                            if !row.recentAccuracyTrend.isEmpty {
                                HStack(alignment: .bottom, spacing: 4) {
                                    ForEach(Array(row.recentAccuracyTrend.enumerated()), id: \.offset) { _, value in
                                        RoundedRectangle(cornerRadius: 2)
                                            .fill(value >= 70 ? Color.green : (value >= 50 ? Color.orange : Color.red))
                                            .frame(width: 8, height: max(6, CGFloat(value) * 0.22))
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var scenarioPickerView: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(ChatScenario.sampleData) { scenario in
                    Button {
                        startChatSimulator(for: scenario)
                    } label: {
                        NeonCard(accentColor: scenario.gameType.accentColor) {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(scenario.gameType.icon)
                                        .font(.title3)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(scenario.title)
                                            .font(.system(size: 16, weight: .bold, design: .monospaced))
                                            .foregroundStyle(.white)
                                        Text(scenario.description)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    GlowBadge(text: "D\(scenario.difficulty)", color: scenario.gameType.accentColor)
                                }

                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(scenario.exampleSituations.prefix(2), id: \.self) { hint in
                                        Text("• \(hint)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
        .background(Color.darkBg.ignoresSafeArea())
    }

    private var chatSimulatorView: some View {
        Group {
            if let chatScenario {
                ChatSimulatorContainerView(scenario: chatScenario)
            } else {
                ContentUnavailableView("No scenario selected", systemImage: "bubble.left.and.bubble.right")
            }
        }
    }

    private func startChatSimulator(for scenario: ChatScenario) {
        chatScenario = scenario
        screen = .chatSimulator
    }

    private func startRound() {
        cancelTasks()
        roundMode = .standard
        engine = QuizEngine(settings: settings, mode: .standard)
        screen = .quiz
        startCountdownLoopIfNeeded()
    }

    private func startDailyChallengeRound() {
        guard !lifetimeStats.hasCompletedDailyChallenge(on: Date()) else { return }

        cancelTasks()
        roundMode = .dailyChallenge

        let challengeSettings = GameSettings.dailyChallenge
        let questions = GrammarQuestionSet.buildDailyChallenge(
            for: Date(),
            questionCount: challengeSettings.questionCount,
            maxDifficulty: challengeSettings.difficulty
        )

        engine = QuizEngine(settings: challengeSettings, mode: .dailyChallenge, presetQuestions: questions)
        screen = .quiz
        startCountdownLoopIfNeeded()
    }

    private func startMistakeReviewRound() {
        let mistakeQuestions = GrammarQuestionBank.all.filter { lifetimeStats.mistakePrompts.contains($0.prompt) }
        guard !mistakeQuestions.isEmpty else { return }

        cancelTasks()
        roundMode = .mistakeReview

        var customSettings = settings
        customSettings.category = .mixed
        customSettings.questionCount = min(settings.questionCount, mistakeQuestions.count)

        let selectedQuestions = Array(mistakeQuestions.shuffled().prefix(customSettings.questionCount))
        engine = QuizEngine(settings: customSettings, mode: .mistakeReview, presetQuestions: selectedQuestions)
        screen = .quiz
        startCountdownLoopIfNeeded()
    }

    private func submitAnswer(_ selectedIndex: Int) {
        guard var engine else { return }
        guard !engine.isLocked else { return }

        engine.submitAnswer(selectedIndex)
        self.engine = engine
        scheduleAutoAdvance()
    }

    private func skipQuestion() {
        guard var engine else { return }
        guard !engine.isLocked else { return }

        engine.skipQuestion()
        self.engine = engine
        scheduleAutoAdvance()
    }

    private func scheduleAutoAdvance() {
        autoAdvanceTask?.cancel()
        autoAdvanceTask = Task {
            try? await Task.sleep(for: .seconds(1.1))
            await MainActor.run {
                advanceQuestionOrFinish()
            }
        }
    }

    private func startCountdownLoopIfNeeded() {
        guard engine?.settings.isTimed == true else { return }
        countdownTask?.cancel()

        countdownTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))

                await MainActor.run {
                    guard screen == .quiz else {
                        countdownTask?.cancel()
                        return
                    }
                    guard var engine else { return }
                    guard !engine.isLocked else { return }

                    let timedOut = engine.tickSecond()
                    self.engine = engine
                    if timedOut {
                        scheduleAutoAdvance()
                    }
                }
            }
        }
    }

    private func advanceQuestionOrFinish() {
        guard var engine else { return }

        engine.advanceQuestion()
        if engine.isComplete {
            completeRound(using: engine)
        } else {
            self.engine = engine
        }
    }

    private func completeRound(using finalEngine: QuizEngine) {
        cancelTasks()

        let result = finalEngine.makeResult()
        latestResult = result

        lifetimeStats.record(result)
        StatsStore.save(lifetimeStats)

        engine = nil
        screen = .results
    }

    private func cancelTasks() {
        countdownTask?.cancel()
        countdownTask = nil
        autoAdvanceTask?.cancel()
        autoAdvanceTask = nil
    }

    private func goHome() {
        cancelTasks()
        screen = .home
        engine = nil
        chatScenario = nil
        roundMode = .standard
    }
}

private enum AppScreen {
    case home
    case quiz
    case results
    case progress
    case chatScenarios
    case chatSimulator
}

private enum RoundMode: String, Codable {
    case standard
    case mistakeReview
    case dailyChallenge

    var label: String {
        switch self {
        case .standard:
            return "Standard"
        case .mistakeReview:
            return "Mistakes"
        case .dailyChallenge:
            return "Daily"
        }
    }
}

private enum GrammarCategory: String, CaseIterable, Identifiable, Codable {
    case mixed
    case tenses
    case prepositions
    case articles
    case agreement

    var id: String { rawValue }

    var label: String {
        switch self {
        case .mixed:
            return "Mixed"
        case .tenses:
            return "Tenses"
        case .prepositions:
            return "Prepositions"
        case .articles:
            return "Articles"
        case .agreement:
            return "Agreement"
        }
    }
}

private enum GrammarDifficulty: Int, CaseIterable, Identifiable, Codable {
    case easy = 0
    case medium = 1
    case hard = 2

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .easy:
            return "Easy"
        case .medium:
            return "Medium"
        case .hard:
            return "Hard"
        }
    }
}

private struct GameSettings: Codable {
    var category: GrammarCategory
    var difficulty: GrammarDifficulty
    var questionCount: Int
    var isTimed: Bool
    var secondsPerQuestion: Int

    static let `default` = GameSettings(
        category: .mixed,
        difficulty: .medium,
        questionCount: 10,
        isTimed: false,
        secondsPerQuestion: 15
    )

    static let dailyChallenge = GameSettings(
        category: .mixed,
        difficulty: .medium,
        questionCount: 7,
        isTimed: true,
        secondsPerQuestion: 14
    )
}

private struct GrammarQuestion: Identifiable {
    let id = UUID()
    let prompt: String
    let options: [String]
    let correctIndex: Int
    let explanation: String
    let category: GrammarCategory
    let difficulty: GrammarDifficulty
}

private struct QuizEngine {
    let settings: GameSettings
    let mode: RoundMode
    private(set) var questions: [GrammarQuestion]
    private(set) var index: Int = 0
    private(set) var score: Int = 0
    private(set) var streak: Int = 0
    private(set) var bestStreak: Int = 0
    private(set) var correctAnswers: Int = 0
    private(set) var incorrectAnswers: Int = 0
    private(set) var skippedQuestions: Int = 0
    private(set) var missedPrompts: [String] = []

    private(set) var isLocked: Bool = false
    private(set) var selectedAnswerIndex: Int?
    private(set) var feedback: String?
    private(set) var lastAnswerCorrect: Bool?
    private(set) var secondsRemaining: Int

    private let startedAt = Date()

    init(settings: GameSettings, mode: RoundMode, presetQuestions: [GrammarQuestion]? = nil) {
        self.settings = settings
        self.mode = mode
        self.questions = presetQuestions ?? GrammarQuestionSet.build(for: settings)
        self.secondsRemaining = settings.secondsPerQuestion
    }

    var currentQuestion: GrammarQuestion? {
        guard index < questions.count else { return nil }
        return questions[index]
    }

    var remaining: Int {
        max(questions.count - index, 0)
    }

    var progress: Double {
        guard !questions.isEmpty else { return 0 }
        return Double(index) / Double(questions.count)
    }

    var isComplete: Bool {
        index >= questions.count
    }

    mutating func submitAnswer(_ selectedIndex: Int) {
        guard let currentQuestion else { return }
        guard !isLocked else { return }

        isLocked = true
        selectedAnswerIndex = selectedIndex

        if selectedIndex == currentQuestion.correctIndex {
            score += 1
            streak += 1
            bestStreak = max(bestStreak, streak)
            correctAnswers += 1
            lastAnswerCorrect = true
            feedback = "Correct. \(currentQuestion.explanation)"
        } else {
            streak = 0
            incorrectAnswers += 1
            trackMissedPrompt(currentQuestion.prompt)
            lastAnswerCorrect = false
            feedback = "Not quite. \(currentQuestion.explanation)"
        }
    }

    mutating func skipQuestion() {
        guard !isLocked else { return }
        isLocked = true
        streak = 0
        skippedQuestions += 1
        if let prompt = currentQuestion?.prompt {
            trackMissedPrompt(prompt)
        }
        lastAnswerCorrect = false
        feedback = "Skipped. \(currentQuestion?.explanation ?? "")"
    }

    mutating func tickSecond() -> Bool {
        guard settings.isTimed else { return false }
        guard !isLocked else { return false }

        if secondsRemaining > 0 {
            secondsRemaining -= 1
        }

        if secondsRemaining == 0 {
            isLocked = true
            streak = 0
            incorrectAnswers += 1
            if let prompt = currentQuestion?.prompt {
                trackMissedPrompt(prompt)
            }
            lastAnswerCorrect = false
            feedback = "Time is up. \(currentQuestion?.explanation ?? "")"
            return true
        }

        return false
    }

    mutating func advanceQuestion() {
        guard isLocked else { return }
        index += 1
        isLocked = false
        selectedAnswerIndex = nil
        feedback = nil
        lastAnswerCorrect = nil
        secondsRemaining = settings.secondsPerQuestion
    }

    private mutating func trackMissedPrompt(_ prompt: String) {
        if !missedPrompts.contains(prompt) {
            missedPrompts.append(prompt)
        }
    }

    func makeResult() -> GameResult {
        GameResult(
            date: Date(),
            category: settings.category,
            difficulty: settings.difficulty,
            mode: mode,
            score: score,
            totalQuestions: questions.count,
            correctAnswers: correctAnswers,
            incorrectAnswers: incorrectAnswers,
            skippedQuestions: skippedQuestions,
            bestStreak: bestStreak,
            durationSeconds: max(Int(Date().timeIntervalSince(startedAt)), 1),
            askedPrompts: questions.map(\.prompt),
            missedPrompts: missedPrompts
        )
    }
}

private enum GrammarQuestionSet {
    static func build(for settings: GameSettings) -> [GrammarQuestion] {
        let byCategory = GrammarQuestionBank.all.filter {
            settings.category == .mixed || $0.category == settings.category
        }

        let byDifficulty = byCategory.filter {
            $0.difficulty.rawValue <= settings.difficulty.rawValue
        }

        let source = byDifficulty.isEmpty ? GrammarQuestionBank.all : byDifficulty
        let requested = min(settings.questionCount, source.count)

        return Array(source.shuffled().prefix(requested))
    }

    static func buildDailyChallenge(for date: Date, questionCount: Int, maxDifficulty: GrammarDifficulty) -> [GrammarQuestion] {
        let source = GrammarQuestionBank.all
            .filter { $0.difficulty.rawValue <= maxDifficulty.rawValue }
            .sorted { $0.prompt < $1.prompt }

        guard !source.isEmpty else { return [] }

        var generator = SeededGenerator(seed: Self.seed(for: date))
        let shuffled = source.shuffled(using: &generator)
        return Array(shuffled.prefix(min(questionCount, shuffled.count)))
    }

    private static func seed(for date: Date) -> UInt64 {
        let key = LifetimeStats.dayKey(for: date)
        return key.unicodeScalars.reduce(1469598103934665603) { current, scalar in
            (current ^ UInt64(scalar.value)) &* 1099511628211
        }
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1
        return state
    }
}

private enum GrammarQuestionBank {
    static let all: [GrammarQuestion] = [
        GrammarQuestion(
            prompt: "She ____ to the gym every morning.",
            options: ["go", "goes", "going"],
            correctIndex: 1,
            explanation: "Third-person singular in present simple takes -s.",
            category: .tenses,
            difficulty: .easy
        ),
        GrammarQuestion(
            prompt: "If I ____ enough time, I will help you.",
            options: ["have", "had", "will have"],
            correctIndex: 0,
            explanation: "First conditional uses present simple in the if-clause.",
            category: .tenses,
            difficulty: .easy
        ),
        GrammarQuestion(
            prompt: "By the time we arrived, the movie ____.",
            options: ["had started", "has started", "was starting"],
            correctIndex: 0,
            explanation: "Past perfect marks an action completed before another past action.",
            category: .tenses,
            difficulty: .medium
        ),
        GrammarQuestion(
            prompt: "By next June, they ____ in Berlin for three years.",
            options: ["will live", "will have lived", "have lived"],
            correctIndex: 1,
            explanation: "Future perfect expresses duration completed by a future point.",
            category: .tenses,
            difficulty: .hard
        ),
        GrammarQuestion(
            prompt: "They have lived here ____ 2019.",
            options: ["for", "since", "from"],
            correctIndex: 1,
            explanation: "Use 'since' for a starting point in time.",
            category: .prepositions,
            difficulty: .easy
        ),
        GrammarQuestion(
            prompt: "The cat jumped ____ the table.",
            options: ["into", "onto", "at"],
            correctIndex: 1,
            explanation: "'Onto' describes movement to a surface.",
            category: .prepositions,
            difficulty: .easy
        ),
        GrammarQuestion(
            prompt: "She is interested ____ learning Japanese.",
            options: ["for", "in", "on"],
            correctIndex: 1,
            explanation: "The adjective phrase is 'interested in'.",
            category: .prepositions,
            difficulty: .medium
        ),
        GrammarQuestion(
            prompt: "The report was divided ____ three sections.",
            options: ["to", "in", "into"],
            correctIndex: 2,
            explanation: "'Divide into' is the correct collocation.",
            category: .prepositions,
            difficulty: .hard
        ),
        GrammarQuestion(
            prompt: "I saw ____ eagle near the lake.",
            options: ["a", "an", "the"],
            correctIndex: 1,
            explanation: "Use 'an' before vowel sounds.",
            category: .articles,
            difficulty: .easy
        ),
        GrammarQuestion(
            prompt: "She bought ____ umbrella we looked at yesterday.",
            options: ["a", "an", "the"],
            correctIndex: 2,
            explanation: "Use 'the' for a specific, known item.",
            category: .articles,
            difficulty: .easy
        ),
        GrammarQuestion(
            prompt: "He became ____ university professor last year.",
            options: ["a", "an", "the"],
            correctIndex: 0,
            explanation: "Professions usually take the indefinite article in singular form.",
            category: .articles,
            difficulty: .medium
        ),
        GrammarQuestion(
            prompt: "____ honesty is essential in leadership.",
            options: ["An", "The", "-"] ,
            correctIndex: 2,
            explanation: "Abstract nouns used generally often take no article.",
            category: .articles,
            difficulty: .hard
        ),
        GrammarQuestion(
            prompt: "Neither the teacher nor the students ____ ready.",
            options: ["was", "were", "is"],
            correctIndex: 1,
            explanation: "With 'neither...nor', agreement follows the nearer subject.",
            category: .agreement,
            difficulty: .medium
        ),
        GrammarQuestion(
            prompt: "Each of the players ____ a locker.",
            options: ["have", "has", "are having"],
            correctIndex: 1,
            explanation: "'Each' is singular, so use 'has'.",
            category: .agreement,
            difficulty: .easy
        ),
        GrammarQuestion(
            prompt: "The number of applicants ____ increased this year.",
            options: ["have", "has", "were"],
            correctIndex: 1,
            explanation: "'The number' is singular and takes a singular verb.",
            category: .agreement,
            difficulty: .medium
        ),
        GrammarQuestion(
            prompt: "A bouquet of roses ____ on the table.",
            options: ["are", "were", "is"],
            correctIndex: 2,
            explanation: "The subject head noun is 'bouquet', which is singular.",
            category: .agreement,
            difficulty: .hard
        ),
        GrammarQuestion(
            prompt: "I enjoy ____ books before bed.",
            options: ["read", "to read", "reading"],
            correctIndex: 2,
            explanation: "'Enjoy' is followed by a gerund.",
            category: .mixed,
            difficulty: .easy
        ),
        GrammarQuestion(
            prompt: "This is the book ____ I told you about.",
            options: ["who", "which", "whom"],
            correctIndex: 1,
            explanation: "Use 'which' to refer to things in relative clauses.",
            category: .mixed,
            difficulty: .easy
        ),
        GrammarQuestion(
            prompt: "Hardly ____ the meeting started when the fire alarm rang.",
            options: ["had", "has", "did"],
            correctIndex: 0,
            explanation: "After 'hardly' at sentence start, use inversion with past perfect.",
            category: .mixed,
            difficulty: .hard
        ),
        GrammarQuestion(
            prompt: "If she ____ earlier, she would have caught the train.",
            options: ["left", "had left", "would leave"],
            correctIndex: 1,
            explanation: "Third conditional uses past perfect in the if-clause.",
            category: .mixed,
            difficulty: .hard
        )
    ]
}

private struct GameResult: Identifiable, Codable {
    let id: UUID
    let date: Date
    let category: GrammarCategory
    let difficulty: GrammarDifficulty
    let mode: RoundMode
    let score: Int
    let totalQuestions: Int
    let correctAnswers: Int
    let incorrectAnswers: Int
    let skippedQuestions: Int
    let bestStreak: Int
    let durationSeconds: Int
    let askedPrompts: [String]
    let missedPrompts: [String]

    init(
        id: UUID = UUID(),
        date: Date,
        category: GrammarCategory,
        difficulty: GrammarDifficulty,
        mode: RoundMode,
        score: Int,
        totalQuestions: Int,
        correctAnswers: Int,
        incorrectAnswers: Int,
        skippedQuestions: Int,
        bestStreak: Int,
        durationSeconds: Int,
        askedPrompts: [String],
        missedPrompts: [String]
    ) {
        self.id = id
        self.date = date
        self.category = category
        self.difficulty = difficulty
        self.mode = mode
        self.score = score
        self.totalQuestions = totalQuestions
        self.correctAnswers = correctAnswers
        self.incorrectAnswers = incorrectAnswers
        self.skippedQuestions = skippedQuestions
        self.bestStreak = bestStreak
        self.durationSeconds = durationSeconds
        self.askedPrompts = askedPrompts
        self.missedPrompts = missedPrompts
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case date
        case category
        case difficulty
        case mode
        case score
        case totalQuestions
        case correctAnswers
        case incorrectAnswers
        case skippedQuestions
        case bestStreak
        case durationSeconds
        case askedPrompts
        case missedPrompts
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        date = try container.decode(Date.self, forKey: .date)
        category = try container.decode(GrammarCategory.self, forKey: .category)
        difficulty = try container.decode(GrammarDifficulty.self, forKey: .difficulty)
        mode = try container.decodeIfPresent(RoundMode.self, forKey: .mode) ?? .standard
        score = try container.decode(Int.self, forKey: .score)
        totalQuestions = try container.decode(Int.self, forKey: .totalQuestions)
        correctAnswers = try container.decode(Int.self, forKey: .correctAnswers)
        incorrectAnswers = try container.decode(Int.self, forKey: .incorrectAnswers)
        skippedQuestions = try container.decode(Int.self, forKey: .skippedQuestions)
        bestStreak = try container.decode(Int.self, forKey: .bestStreak)
        durationSeconds = try container.decode(Int.self, forKey: .durationSeconds)
        askedPrompts = try container.decodeIfPresent([String].self, forKey: .askedPrompts) ?? []
        missedPrompts = try container.decodeIfPresent([String].self, forKey: .missedPrompts) ?? []
    }

    var durationText: String {
        "\(durationSeconds)s"
    }

    var accuracyPercent: Int {
        guard totalQuestions > 0 else { return 0 }
        return Int((Double(correctAnswers) / Double(totalQuestions) * 100).rounded())
    }

    var performanceMessage: String {
        switch accuracyPercent {
        case 90...:
            return "Excellent precision. Keep the momentum."
        case 75..<90:
            return "Strong result with good consistency."
        case 50..<75:
            return "Solid progress. Review explanations to level up."
        default:
            return "Good effort. Another round will improve recall fast."
        }
    }
}

private struct LifetimeStats: Codable {
    var totalGames: Int
    var totalQuestions: Int
    var totalCorrectAnswers: Int
    var bestScore: Int
    var longestStreak: Int
    var recentResults: [GameResult]
    var mistakePrompts: [String]
    var categoryAggregates: [String: CategoryAggregate]
    var completedChallengeDays: [String]
    var bestDailyChallengeStreak: Int

    static let `default` = LifetimeStats(
        totalGames: 0,
        totalQuestions: 0,
        totalCorrectAnswers: 0,
        bestScore: 0,
        longestStreak: 0,
        recentResults: [],
        mistakePrompts: [],
        categoryAggregates: [:],
        completedChallengeDays: [],
        bestDailyChallengeStreak: 0
    )

    private enum CodingKeys: String, CodingKey {
        case totalGames
        case totalQuestions
        case totalCorrectAnswers
        case bestScore
        case longestStreak
        case recentResults
        case mistakePrompts
        case categoryAggregates
        case completedChallengeDays
        case bestDailyChallengeStreak
    }

    init(
        totalGames: Int,
        totalQuestions: Int,
        totalCorrectAnswers: Int,
        bestScore: Int,
        longestStreak: Int,
        recentResults: [GameResult],
        mistakePrompts: [String],
        categoryAggregates: [String: CategoryAggregate],
        completedChallengeDays: [String],
        bestDailyChallengeStreak: Int
    ) {
        self.totalGames = totalGames
        self.totalQuestions = totalQuestions
        self.totalCorrectAnswers = totalCorrectAnswers
        self.bestScore = bestScore
        self.longestStreak = longestStreak
        self.recentResults = recentResults
        self.mistakePrompts = mistakePrompts
        self.categoryAggregates = categoryAggregates
        self.completedChallengeDays = completedChallengeDays
        self.bestDailyChallengeStreak = bestDailyChallengeStreak
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        totalGames = try container.decodeIfPresent(Int.self, forKey: .totalGames) ?? 0
        totalQuestions = try container.decodeIfPresent(Int.self, forKey: .totalQuestions) ?? 0
        totalCorrectAnswers = try container.decodeIfPresent(Int.self, forKey: .totalCorrectAnswers) ?? 0
        bestScore = try container.decodeIfPresent(Int.self, forKey: .bestScore) ?? 0
        longestStreak = try container.decodeIfPresent(Int.self, forKey: .longestStreak) ?? 0
        recentResults = try container.decodeIfPresent([GameResult].self, forKey: .recentResults) ?? []
        mistakePrompts = try container.decodeIfPresent([String].self, forKey: .mistakePrompts) ?? []
        categoryAggregates = try container.decodeIfPresent([String: CategoryAggregate].self, forKey: .categoryAggregates) ?? [:]
        completedChallengeDays = try container.decodeIfPresent([String].self, forKey: .completedChallengeDays) ?? []
        bestDailyChallengeStreak = try container.decodeIfPresent(Int.self, forKey: .bestDailyChallengeStreak) ?? 0
    }

    static func dayKey(for date: Date) -> String {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: day)
    }

    var currentDailyChallengeStreak: Int {
        streakEnding(on: Date())
    }

    func hasCompletedDailyChallenge(on date: Date) -> Bool {
        completedChallengeDays.contains(Self.dayKey(for: date))
    }

    var accuracyPercentText: String {
        guard totalQuestions > 0 else { return "0%" }
        let value = Int((Double(totalCorrectAnswers) / Double(totalQuestions) * 100).rounded())
        return "\(value)%"
    }

    var categoryAnalyticsRows: [CategoryAnalyticsRow] {
        GrammarCategory.allCases
            .filter { $0 != .mixed }
            .map { category in
                let aggregate = categoryAggregates[category.rawValue] ?? .empty
                let trend = recentResults
                    .filter { $0.category == category }
                    .prefix(6)
                    .reversed()
                    .map(\.accuracyPercent)

                return CategoryAnalyticsRow(
                    category: category,
                    roundsPlayed: aggregate.rounds,
                    accuracyPercent: aggregate.accuracyPercent,
                    recentAccuracyTrend: trend
                )
            }
            .sorted { lhs, rhs in
                if lhs.roundsPlayed == rhs.roundsPlayed {
                    return lhs.category.label < rhs.category.label
                }
                return lhs.roundsPlayed > rhs.roundsPlayed
            }
    }

    var achievements: [Achievement] {
        [
            Achievement(
                title: "First Game",
                detail: "Complete 1 round",
                unlocked: totalGames >= 1
            ),
            Achievement(
                title: "On A Roll",
                detail: "Reach a 5-answer streak",
                unlocked: longestStreak >= 5
            ),
            Achievement(
                title: "Consistent",
                detail: "Maintain 70%+ lifetime accuracy",
                unlocked: totalQuestions > 0 && Double(totalCorrectAnswers) / Double(totalQuestions) >= 0.7
            ),
            Achievement(
                title: "Centurion",
                detail: "Answer 100 questions",
                unlocked: totalQuestions >= 100
            ),
            Achievement(
                title: "Daily Grinder",
                detail: "Complete 3 daily challenges in a row",
                unlocked: bestDailyChallengeStreak >= 3
            )
        ]
    }

    mutating func record(_ result: GameResult) {
        totalGames += 1
        totalQuestions += result.totalQuestions
        totalCorrectAnswers += result.correctAnswers
        bestScore = max(bestScore, result.score)
        longestStreak = max(longestStreak, result.bestStreak)

        if result.mode == .dailyChallenge {
            let key = Self.dayKey(for: result.date)
            if !completedChallengeDays.contains(key) {
                completedChallengeDays.append(key)
                completedChallengeDays.sort()
                if completedChallengeDays.count > 730 {
                    completedChallengeDays = Array(completedChallengeDays.suffix(730))
                }
                bestDailyChallengeStreak = max(bestDailyChallengeStreak, streakEnding(on: result.date))
            }
        }

        if result.category != .mixed {
            let key = result.category.rawValue
            var aggregate = categoryAggregates[key] ?? .empty
            aggregate.record(result)
            categoryAggregates[key] = aggregate
        }

        recentResults.insert(result, at: 0)
        if recentResults.count > 15 {
            recentResults = Array(recentResults.prefix(15))
        }

        if result.mode == .mistakeReview {
            let correctedPrompts = Set(result.askedPrompts).subtracting(result.missedPrompts)
            mistakePrompts.removeAll { correctedPrompts.contains($0) }
        }

        for prompt in result.missedPrompts where !mistakePrompts.contains(prompt) {
            mistakePrompts.append(prompt)
        }

        if mistakePrompts.count > 100 {
            mistakePrompts = Array(mistakePrompts.suffix(100))
        }
    }

    mutating func clearHistory() {
        recentResults = []
    }

    mutating func clearMistakes() {
        mistakePrompts = []
    }

    private func streakEnding(on date: Date) -> Int {
        let calendar = Calendar.current
        let completedSet = Set(completedChallengeDays)
        var streak = 0

        for offset in 0..<730 {
            guard let targetDate = calendar.date(byAdding: .day, value: -offset, to: date) else { break }
            let key = Self.dayKey(for: targetDate)
            if completedSet.contains(key) {
                streak += 1
            } else {
                break
            }
        }

        return streak
    }
}

private struct Achievement: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    let unlocked: Bool
}

private struct CategoryAggregate: Codable {
    var rounds: Int
    var totalQuestions: Int
    var totalCorrect: Int

    static let empty = CategoryAggregate(rounds: 0, totalQuestions: 0, totalCorrect: 0)

    var accuracyPercent: Int {
        guard totalQuestions > 0 else { return 0 }
        return Int((Double(totalCorrect) / Double(totalQuestions) * 100).rounded())
    }

    mutating func record(_ result: GameResult) {
        rounds += 1
        totalQuestions += result.totalQuestions
        totalCorrect += result.correctAnswers
    }
}

private struct CategoryAnalyticsRow: Identifiable {
    var id: String { category.rawValue }
    let category: GrammarCategory
    let roundsPlayed: Int
    let accuracyPercent: Int
    let recentAccuracyTrend: [Int]

    var accuracyRatio: Double {
        Double(accuracyPercent) / 100.0
    }
}

private enum StatsStore {
    private static let key = "grammar_gamer_lifetime_stats"

    static func load() -> LifetimeStats {
        guard
            let data = UserDefaults.standard.data(forKey: key),
            let stats = try? JSONDecoder().decode(LifetimeStats.self, from: data)
        else {
            return .default
        }

        return stats
    }

    static func save(_ stats: LifetimeStats) {
        guard let data = try? JSONEncoder().encode(stats) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

private extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 3:
            (r, g, b) = ((int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        default:
            (r, g, b) = (int >> 16, int >> 8 & 0xFF, int & 0xFF)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: 1
        )
    }

    static let neonGreen = Color(hex: "00E5A0")
    static let neonPink = Color(hex: "FF4FCF")
    static let neonAmber = Color(hex: "FFB800")
    static let neonBlue = Color(hex: "4F9FFF")
    static let darkBg = Color(hex: "0E0F14")
    static let cardBg = Color(hex: "15161D")
    static let cardBorder = Color(white: 1, opacity: 0.08)
}

private struct NeonCard<Content: View>: View {
    var accentColor: Color = .neonGreen
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(16)
            .background(Color.cardBg)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(accentColor.opacity(0.25), lineWidth: 0.5)
            )
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(accentColor)
                    .frame(height: 2)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

private struct GlowBadge: View {
    let text: String
    var color: Color = .neonGreen

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15))
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

private struct ChatScenario: Codable, Identifiable {
    let id: String
    let gameType: GameType
    let title: String
    let description: String
    let systemContext: String
    let exampleSituations: [String]
    let difficulty: Int

    static let sampleData: [ChatScenario] = [
        ChatScenario(
            id: "fps_callout_1",
            gameType: .fps,
            title: "Clutch callout",
            description: "Tell teammates where the enemy is",
            systemContext: "The user is playing a competitive FPS game (like CS2 or Valorant). They need to type quick, accurate callouts in team chat. Evaluate their English grammar and phrasing.",
            exampleSituations: ["Enemy spotted at long A", "Two players pushing B site", "Sniper on the rooftop"],
            difficulty: 1
        ),
        ChatScenario(
            id: "fps_request_1",
            gameType: .fps,
            title: "Ask for support",
            description: "Request backup or resources from teammates",
            systemContext: "FPS game context. User needs to politely and clearly ask teammates for help, items, or support. Evaluate grammar.",
            exampleSituations: ["Ask for a smoke grenade", "Request someone to cover your flank", "Ask for a revive"],
            difficulty: 1
        ),
        ChatScenario(
            id: "mmo_trade_1",
            gameType: .mmo,
            title: "Item trading",
            description: "Negotiate a trade in the marketplace",
            systemContext: "MMO game (like WoW or FFXIV). User is negotiating an item trade with another player in chat. Evaluate their English for grammar, politeness, and clarity.",
            exampleSituations: ["Offer your sword for their shield", "Haggle the price down", "Ask if an item is still available"],
            difficulty: 2
        ),
        ChatScenario(
            id: "mmo_guild_1",
            gameType: .mmo,
            title: "Guild recruitment",
            description: "Apply to join a guild or recruit players",
            systemContext: "MMO guild chat context. The user is either applying to a guild or writing a recruitment message. Evaluate English grammar and professionalism.",
            exampleSituations: ["Apply to a raiding guild", "Describe your playstyle", "Ask about raid schedule"],
            difficulty: 2
        ),
        ChatScenario(
            id: "moba_strat_1",
            gameType: .moba,
            title: "Strategy call",
            description: "Coordinate your team's next move",
            systemContext: "MOBA game (like League of Legends or Dota 2). User is making strategic calls to their team in chat. Short, clear communication matters. Evaluate grammar.",
            exampleSituations: ["Suggest taking the dragon objective", "Call for a team fight", "Warn about jungler incoming"],
            difficulty: 2
        ),
        ChatScenario(
            id: "moba_ff_1",
            gameType: .moba,
            title: "Sportsmanship",
            description: "End-game chat: GG, compliments, or criticism",
            systemContext: "Post-game chat in a MOBA. The user wants to type something after the game ends — GG, compliment a teammate, or express frustration politely. Evaluate grammar.",
            exampleSituations: ["Compliment the enemy mid-laner", "Acknowledge a close game", "Disagree with a teammate's choice politely"],
            difficulty: 1
        )
    ]
}

private enum GameType: String, Codable, CaseIterable {
    case fps = "FPS"
    case mmo = "MMO"
    case moba = "MOBA"

    var icon: String {
        switch self {
        case .fps: return "🎯"
        case .mmo: return "⚔️"
        case .moba: return "🏆"
        }
    }

    var accentColor: Color {
        switch self {
        case .fps: return .neonPink
        case .mmo: return .neonGreen
        case .moba: return .neonBlue
        }
    }
}

private struct GrammarFeedback: Codable {
    let score: Int
    let correctedText: String
    let mistakes: [MistakeDetail]
    let nativeAlternative: String
    let xpGained: Int
}

private struct MistakeDetail: Codable, Identifiable {
    var id: String { original + corrected + rule }
    let original: String
    let corrected: String
    let rule: String
    let explanation: String
}

private struct OpenAIChatCompletionResponse: Codable {
    let choices: [Choice]

    struct Choice: Codable {
        let message: Message
    }

    struct Message: Codable {
        let role: String
        let content: String
    }
}

private final class ChatGPTService {
    static let shared = ChatGPTService()

    private let apiURL = URL(string: "https://api.openai.com/v1/chat/completions")!

    func analyzeMessage(userText: String, scenario: ChatScenario) async throws -> GrammarFeedback {
        guard let apiKey = ProcessInfo.processInfo.environment["OPENAI_API_KEY"], !apiKey.isEmpty else {
            throw ChatGPTError.missingAPIKey
        }

        let systemPrompt = """
        You are a grammar coach for gamers learning English. The player is in this scenario: \(scenario.systemContext)

        Analyze the player's chat message for grammar, spelling, and phrasing errors.

        Respond ONLY with a valid JSON object, no markdown, no explanation outside JSON:
        {
          \"score\": <integer 0-100, grammar quality score>,
          \"correctedText\": \"<corrected version of the message>\",
          \"mistakes\": [
            {
              \"original\": \"<wrong phrase>\",
              \"corrected\": \"<correct phrase>\",
              \"rule\": \"<grammar rule name, e.g. Subject-verb agreement>\",
              \"explanation\": \"<short 1-sentence explanation>\"
            }
          ],
          \"nativeAlternative\": \"<how a native English-speaking gamer would naturally say this>\",
          \"xpGained\": <integer, 10 if score<40, 25 if 40-70, 50 if 70-90, 100 if 90+>
        }

        If there are no mistakes, return an empty mistakes array and score of 100.
        Keep explanations short and use gamer-friendly language.
        """

        let requestBody: [String: Any] = [
            "model": "gpt-4.1-mini",
            "max_tokens": 1000,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": "My chat message: \"\(userText)\""]
            ]
        ]

        var request = URLRequest(url: apiURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: requestBody)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw ChatGPTError.badResponse
        }

        let decoded = try JSONDecoder().decode(OpenAIChatCompletionResponse.self, from: data)
        guard let text = decoded.choices.first?.message.content else {
            throw ChatGPTError.emptyResponse
        }

        let cleanedText = Self.stripCodeFenceIfNeeded(text)
        guard let jsonData = cleanedText.data(using: .utf8) else {
            throw ChatGPTError.parseError
        }

        do {
            return try JSONDecoder().decode(GrammarFeedback.self, from: jsonData)
        } catch {
            throw ChatGPTError.parseError
        }
    }

    private static func stripCodeFenceIfNeeded(_ text: String) -> String {
        var output = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if output.hasPrefix("```") {
            output = output.replacingOccurrences(of: "```json", with: "")
            output = output.replacingOccurrences(of: "```", with: "")
            output = output.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return output
    }

    enum ChatGPTError: LocalizedError {
        case missingAPIKey
        case badResponse
        case emptyResponse
        case parseError

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                return "OPENAI_API_KEY is not configured in the run scheme."
            case .badResponse:
                return "The API response was invalid."
            case .emptyResponse:
                return "The model response was empty."
            case .parseError:
                return "Could not parse model output."
            }
        }
    }
}

@MainActor
private final class ChatSimulatorViewModel: ObservableObject {
    @Published var userInput = ""
    @Published var feedback: GrammarFeedback?
    @Published var isAnalyzing = false
    @Published var messages: [ChatMessage] = []
    @Published var selectedScenario: ChatScenario
    @Published var errorMessage: String?

    struct ChatMessage: Identifiable {
        let id = UUID()
        let text: String
        let isUser: Bool
        let feedback: GrammarFeedback?
    }

    init(scenario: ChatScenario) {
        selectedScenario = scenario
        messages.append(
            ChatMessage(
                text: "[\(scenario.gameType.rawValue)] \(scenario.title) — type your message below!",
                isUser: false,
                feedback: nil
            )
        )
    }

    func sendMessage() async {
        let trimmed = userInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let text = trimmed
        userInput = ""
        isAnalyzing = true
        errorMessage = nil

        messages.append(ChatMessage(text: text, isUser: true, feedback: nil))

        do {
            let result = try await ChatGPTService.shared.analyzeMessage(userText: text, scenario: selectedScenario)
            feedback = result
            if let lastIndex = messages.indices.last {
                messages[lastIndex] = ChatMessage(text: text, isUser: true, feedback: result)
            }
            ChatProgressStore.recordAttempt(xp: result.xpGained, score: result.score)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "Failed to analyze."
        }

        isAnalyzing = false
    }
}

private enum ChatProgressStore {
    static func recordAttempt(xp: Int, score: Int) {
        let currentXP = UserDefaults.standard.integer(forKey: "chat_xp")
        UserDefaults.standard.set(currentXP + xp, forKey: "chat_xp")

        let best = UserDefaults.standard.integer(forKey: "chat_best_score")
        if score > best {
            UserDefaults.standard.set(score, forKey: "chat_best_score")
        }
    }
}

private struct ChatSimulatorContainerView: View {
    @StateObject private var vm: ChatSimulatorViewModel

    init(scenario: ChatScenario) {
        _vm = StateObject(wrappedValue: ChatSimulatorViewModel(scenario: scenario))
    }

    var body: some View {
        ChatSimulatorView(vm: vm)
    }
}

private struct ChatSimulatorView: View {
    @ObservedObject var vm: ChatSimulatorViewModel
    @FocusState private var inputFocused: Bool

    var body: some View {
        ZStack {
            Color.darkBg.ignoresSafeArea()

            VStack(spacing: 0) {
                scenarioHeader

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(vm.messages) { message in
                                MessageBubble(message: message)
                                    .id(message.id)
                            }

                            if vm.isAnalyzing {
                                AnalyzingIndicator()
                            }

                            if let errorMessage = vm.errorMessage {
                                Text(errorMessage)
                                    .font(.caption)
                                    .foregroundStyle(Color.neonPink)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal)
                            }
                        }
                        .padding()
                    }
                    .onChange(of: vm.messages.count) { _, _ in
                        if let last = vm.messages.last {
                            withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }

                inputBar
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private var scenarioHeader: some View {
        HStack {
            Text(vm.selectedScenario.gameType.icon)
                .font(.title2)

            VStack(alignment: .leading, spacing: 2) {
                Text(vm.selectedScenario.title)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                Text(vm.selectedScenario.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            GlowBadge(text: "D\(vm.selectedScenario.difficulty)", color: vm.selectedScenario.gameType.accentColor)
        }
        .padding()
        .background(Color.cardBg)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(vm.selectedScenario.gameType.accentColor.opacity(0.3))
                .frame(height: 0.5)
        }
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("Type your message...", text: $vm.userInput, axis: .vertical)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.white)
                .tint(.neonGreen)
                .focused($inputFocused)
                .padding(10)
                .background(Color.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Color.cardBorder, lineWidth: 0.5)
                }

            Button {
                Task { await vm.sendMessage() }
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(vm.userInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray : Color.neonGreen)
            }
            .disabled(vm.userInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.isAnalyzing)
        }
        .padding()
        .background(Color.darkBg)
    }
}

private struct MessageBubble: View {
    let message: ChatSimulatorViewModel.ChatMessage

    var body: some View {
        VStack(alignment: message.isUser ? .trailing : .leading, spacing: 6) {
            HStack {
                if message.isUser { Spacer(minLength: 40) }

                Text(message.text)
                    .font(.system(.body, design: message.isUser ? .monospaced : .default))
                    .foregroundStyle(.white)
                    .padding(12)
                    .background(message.isUser ? Color.neonGreen.opacity(0.15) : Color.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(message.isUser ? Color.neonGreen.opacity(0.3) : Color.cardBorder, lineWidth: 0.5)
                    }

                if !message.isUser { Spacer(minLength: 40) }
            }

            if let feedback = message.feedback {
                GrammarFeedbackCard(feedback: feedback)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}

private struct GrammarFeedbackCard: View {
    let feedback: GrammarFeedback
    @State private var expanded = false

    private var scoreColor: Color {
        switch feedback.score {
        case 90...100: return .neonGreen
        case 70..<90: return .neonAmber
        case 40..<70: return .neonBlue
        default: return .neonPink
        }
    }

    var body: some View {
        NeonCard(accentColor: scoreColor) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    ZStack {
                        Circle().stroke(scoreColor.opacity(0.2), lineWidth: 3)
                        Circle()
                            .trim(from: 0, to: CGFloat(feedback.score) / 100)
                            .stroke(scoreColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(feedback.score)")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(scoreColor)
                    }
                    .frame(width: 44, height: 44)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(feedback.correctedText)
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundStyle(.white)
                        Text("Native version")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("+\(feedback.xpGained) XP")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.neonAmber)
                        if !feedback.mistakes.isEmpty {
                            Button(expanded ? "Less ▲" : "More ▼") {
                                withAnimation(.spring(duration: 0.3)) {
                                    expanded.toggle()
                                }
                            }
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                        }
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: "gamecontroller.fill")
                        .font(.caption)
                        .foregroundStyle(Color.neonGreen.opacity(0.7))
                    Text("\"\(feedback.nativeAlternative)\"")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(Color.neonGreen.opacity(0.9))
                        .italic()
                }

                if expanded && !feedback.mistakes.isEmpty {
                    Divider().overlay(Color.cardBorder)

                    ForEach(feedback.mistakes) { mistake in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("❌ \(mistake.original)")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(Color.neonPink.opacity(0.8))
                                Image(systemName: "arrow.right")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text("✅ \(mistake.corrected)")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(Color.neonGreen.opacity(0.9))
                            }
                            GlowBadge(text: mistake.rule, color: .neonBlue)
                            Text(mistake.explanation)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(8)
                        .background(Color.darkBg.opacity(0.5))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }
}

private struct AnalyzingIndicator: View {
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
                .tint(.neonBlue)
            Text("Analyzing grammar...")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .background(Color.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .opacity(pulse ? 1 : 0.6)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

#Preview {
    ContentView()
}
