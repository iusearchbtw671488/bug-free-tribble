import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case polish = "pl"
    case english = "en"
    var id: String { rawValue }
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = LibrusStore()
    @AppStorage("useDarkAppearance") private var useDarkAppearance = false
    @AppStorage("appLanguage") private var languageRaw = AppLanguage.polish.rawValue
    @AppStorage("preferredDisplayName") private var displayName = ""
    @AppStorage("displayNameConfigured") private var displayNameConfigured = false
    @State private var selectedTab: DiaryTab = .home
    @State private var showNotifications = false
    @State private var didRestore = false
    @State private var hasCheckedSession = false
    @State private var greetingIndex = Int.random(in: 0..<5)

    private var language: AppLanguage { AppLanguage(rawValue: languageRaw) ?? .polish }
    private var palette: DiaryPalette { DiaryPalette(isDark: useDarkAppearance) }

    var body: some View {
        Group {
            if !hasCheckedSession {
                SessionCheckingScreen(language: language, palette: palette)
            } else if store.isConnected {
                if !displayNameConfigured {
                    NameSetupScreen(language: language, palette: palette) { name in
                        displayName = name
                        displayNameConfigured = true
                    }
                } else {
                    VStack(spacing: 0) {
                        Group {
                            switch selectedTab {
                            case .home:
                                DashboardScreen(store: store, displayName: displayName, greetingIndex: greetingIndex, language: language, palette: palette) { showNotifications = true }
                            case .grades:
                                EntryListScreen(section: .grade, store: store, language: language, palette: palette)
                            case .attendance:
                                EntryListScreen(section: .attendance, store: store, language: language, palette: palette)
                            case .schedule:
                                EntryListScreen(section: .timetable, store: store, language: language, palette: palette)
                            case .more:
                                MoreScreen(store: store, language: language, palette: palette) { showNotifications = true }
                            case .settings:
                                SettingsScreen(store: store, displayName: $displayName, languageRaw: $languageRaw, isDark: $useDarkAppearance, language: language, palette: palette)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .id(selectedTab)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                        .animation(.snappy(duration: 0.22), value: selectedTab)
                        TabBar(selection: $selectedTab, language: language, palette: palette)
                    }
                    .background(palette.background.ignoresSafeArea())
                    .sheet(isPresented: $showNotifications) {
                        NotificationsScreen(store: store, language: language, palette: palette)
                            .presentationDetents([.medium, .large])
                            .presentationDragIndicator(.visible)
                    }
                }
            } else {
                LoginScreen(store: store, languageRaw: $languageRaw, language: language, palette: palette)
            }
        }
        .preferredColorScheme(useDarkAppearance ? .dark : .light)
        .task {
            guard !didRestore else { return }
            didRestore = true
            await store.restoreSession()
            store.startForegroundSync()
            hasCheckedSession = true
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.sync() } }
        }
    }
}

private enum DiaryTab: CaseIterable, Identifiable {
    case home, grades, schedule, attendance, more, settings
    var id: Self { self }
    var symbol: String {
        switch self {
        case .home: "house"
        case .grades: "chart.bar"
        case .schedule: "calendar"
        case .attendance: "checkmark.circle"
        case .more: "square.grid.2x2"
        case .settings: "gearshape"
        }
    }
    func title(_ language: AppLanguage) -> String {
        switch (self, language) {
        case (.home, .polish): "Start"
        case (.home, .english): "Home"
        case (.grades, .polish): "Oceny"
        case (.grades, .english): "Grades"
        case (.schedule, .polish): "Plan"
        case (.schedule, .english): "Schedule"
        case (.attendance, .polish): "Frekwencja"
        case (.attendance, .english): "Attendance"
        case (.more, .polish): "Więcej"
        case (.more, .english): "More"
        case (.settings, .polish): "Ustawienia"
        case (.settings, .english): "Settings"
        }
    }
}

private struct DiaryPalette {
    let isDark: Bool
    var background: Color { isDark ? Color(hex: 0x101010) : Color(hex: 0xF7F7F7) }
    var surface: Color { isDark ? Color(hex: 0x1C1C1C) : .white }
    var primary: Color { isDark ? .white : Color(hex: 0x171717) }
    var secondary: Color { isDark ? Color(hex: 0xB8B8B8) : Color(hex: 0x666666) }
    var border: Color { isDark ? Color(hex: 0x383838) : Color(hex: 0xE5E5E5) }
    var accentSurface: Color { isDark ? Color(hex: 0x292929) : Color(hex: 0xE7E7E7) }
}

private struct SessionCheckingScreen: View {
    let language: AppLanguage
    let palette: DiaryPalette

    var body: some View {
        VStack(spacing: 18) {
            Image("BrandMark").resizable().scaledToFit().padding(12)
                .frame(width: 84, height: 84)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 26))
            Text("librcust").font(.system(size: 26, weight: .bold, design: .rounded)).foregroundStyle(palette.primary)
            ProgressView().tint(palette.primary)
            Text(language == .polish ? "Sprawdzam sesję i synchronizuję dziennik…" : "Checking your session and syncing the diary…")
                .font(.system(size: 13)).foregroundStyle(palette.secondary).multilineTextAlignment(.center)
        }.padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.background.ignoresSafeArea())
    }
}

private struct NameSetupScreen: View {
    let language: AppLanguage
    let palette: DiaryPalette
    let onSave: (String) -> Void
    @State private var enteredName = ""
    @FocusState private var nameFieldFocused: Bool

    private var cleanName: String {
        enteredName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Image("BrandMark").resizable().scaledToFit().padding(11)
                .frame(width: 76, height: 76).background(palette.surface, in: RoundedRectangle(cornerRadius: 24))
            VStack(spacing: 8) {
                Text(language == .polish ? "Jak mamy Ci mówić?" : "What should we call you?")
                    .font(.system(size: 26, weight: .bold, design: .rounded)).foregroundStyle(palette.primary)
                    .multilineTextAlignment(.center)
                Text(language == .polish ? "Twoje imię pojawi się na ekranie głównym." : "Your name will appear on the home screen.")
                    .font(.system(size: 14)).foregroundStyle(palette.secondary).multilineTextAlignment(.center)
            }
            TextField(language == .polish ? "Twoje imię" : "Your name", text: $enteredName)
                .textContentType(.givenName).textInputAutocapitalization(.words).autocorrectionDisabled()
                .focused($nameFieldFocused).submitLabel(.done)
                .onSubmit(saveName)
                .padding(16).background(palette.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.border, lineWidth: 1))
            Button(action: saveName) {
                Text(language == .polish ? "Kontynuuj" : "Continue")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.background).frame(maxWidth: .infinity).padding(16)
                    .background(palette.primary, in: RoundedRectangle(cornerRadius: 16))
            }.buttonStyle(.plain).disabled(cleanName.isEmpty).opacity(cleanName.isEmpty ? 0.5 : 1)
            Spacer()
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.background.ignoresSafeArea())
            .onAppear { nameFieldFocused = true }
    }

    private func saveName() {
        guard !cleanName.isEmpty else { return }
        onSave(cleanName)
    }
}

private struct LoginScreen: View {
    @ObservedObject var store: LibrusStore
    @Binding var languageRaw: String
    let language: AppLanguage
    let palette: DiaryPalette
    @State private var username = ""
    @State private var password = ""
    @State private var remember = true

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Spacer()
                Picker(language == .polish ? "Język" : "Language", selection: $languageRaw) {
                    Text("PL").tag(AppLanguage.polish.rawValue)
                    Text("EN").tag(AppLanguage.english.rawValue)
                }.pickerStyle(.segmented).frame(width: 120)
            }
            Spacer()
            VStack(spacing: 9) {
                Image(systemName: "book.closed")
                    .font(.system(size: 30, weight: .medium)).foregroundStyle(palette.primary)
                    .frame(width: 72, height: 72).background(palette.surface, in: RoundedRectangle(cornerRadius: 24))
                    .overlay(RoundedRectangle(cornerRadius: 24).stroke(palette.border, lineWidth: 1))
                Text("librcust").font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(palette.primary)
                Text("vorzik").font(.system(size: 11, weight: .semibold, design: .rounded)).tracking(2).foregroundStyle(palette.secondary)
                Text(language == .polish ? "Zaloguj się do LIBRUS Synergia" : "Sign in to LIBRUS Synergia")
                    .font(.system(size: 14)).foregroundStyle(palette.secondary)
            }
            VStack(spacing: 12) {
                TextField(language == .polish ? "Login Synergia" : "Synergia username", text: $username)
                    .textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(16).background(palette.surface, in: RoundedRectangle(cornerRadius: 16))
                SecureField(language == .polish ? "Hasło" : "Password", text: $password)
                    .textContentType(.password).padding(16)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 16))
                Toggle(language == .polish ? "Zapamiętaj na tym urządzeniu" : "Remember on this device", isOn: $remember)
                    .font(.system(size: 13)).foregroundStyle(palette.secondary).tint(palette.primary)
            }
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(palette.border, lineWidth: 1))

            if let error = store.errorMessage {
                Text(error).font(.system(size: 13)).foregroundStyle(palette.primary).frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                Task { await store.signIn(username: username, password: password, remember: remember) }
            } label: {
                HStack {
                    if store.isLoading { ProgressView().tint(palette.background) }
                    Text(language == .polish ? "Zaloguj się" : "Sign in")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundStyle(palette.background).frame(maxWidth: .infinity).padding(16)
                .background(palette.primary, in: RoundedRectangle(cornerRadius: 16))
            }
            .disabled(username.isEmpty || password.isEmpty || store.isLoading)
            Text(language == .polish
                 ? "Hasło jest wysyłane bezpośrednio do Librus. Nie wysyłamy go do naszego serwera."
                 : "Your password is sent directly to Librus. It is not sent to our server.")
                .font(.system(size: 11)).foregroundStyle(palette.secondary).multilineTextAlignment(.center)
            Spacer()
        }
        .padding(24)
        .background(palette.background.ignoresSafeArea())
    }
}

private struct DashboardScreen: View {
    @ObservedObject var store: LibrusStore
    let displayName: String
    let greetingIndex: Int
    let language: AppLanguage
    let palette: DiaryPalette
    let onNotifications: () -> Void
    @State private var selectedPlanDate = Calendar.current.startOfDay(for: Date())

    private var greeting: String {
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let polish = ["Dzień dobry, \(name)", "Miło Cię widzieć, \(name)", "Cześć, \(name)", "Witaj z powrotem, \(name)", "Gotowy na nowy dzień, \(name)"]
        let english = ["Good morning, \(name)", "Nice to see you, \(name)", "Hey, \(name)", "Welcome back, \(name)", "Ready for a new day, \(name)"]
        return (language == .polish ? polish : english)[greetingIndex]
    }

    private var selectedPlanKey: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: selectedPlanDate)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    private var selectedPlanLessons: [DiaryEntry] {
        store.entries(in: .timetable).filter { $0.date.hasPrefix(selectedPlanKey) }
            .sorted { ($0.details["HourFrom"] ?? "") < ($1.details["HourFrom"] ?? "") }
    }
    private var selectedPlanSubstitutions: [DiaryEntry] {
        store.entries(in: .substitution).filter {
            ($0.details["Date"] ?? $0.date).hasPrefix(selectedPlanKey) || ($0.details["OrgDate"] ?? "").hasPrefix(selectedPlanKey)
        }
    }
    private var selectedPlanEvents: [DiaryEntry] {
        store.entries(in: .agenda).filter { sameCalendarDay($0.date, selectedPlanKey) }
    }
    private var planTitle: String {
        if Calendar.current.isDateInToday(selectedPlanDate) {
            return language == .polish ? "Plan na dziś" : "Today's schedule"
        }
        return selectedPlanDate.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: language.rawValue)))
    }

    private func movePlanDate(by days: Int) {
        guard let nextDate = Calendar.current.date(byAdding: .day, value: days, to: selectedPlanDate) else { return }
        withAnimation(.snappy(duration: 0.25)) { selectedPlanDate = nextDate }
        let calendar = Calendar(identifier: .iso8601)
        let targetWeek = calendar.dateInterval(of: .weekOfYear, for: nextDate)?.start ?? nextDate
        let difference = calendar.dateComponents([.day], from: store.weekStart, to: targetWeek).day ?? 0
        let weeks = difference / 7
        if weeks != 0 { Task { await store.shiftWeek(by: weeks) } }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Image("BrandMark").resizable().scaledToFit().padding(7)
                        .frame(width: 48, height: 48).background(palette.surface, in: RoundedRectangle(cornerRadius: 16))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("librcust").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(palette.primary)
                        Text("vorzik").font(.system(size: 10, weight: .semibold, design: .rounded)).tracking(1.7).foregroundStyle(palette.secondary)
                    }
                    Spacer()
                    Button(action: onNotifications) {
                        Image(systemName: "bell.badge").font(.system(size: 18)).foregroundStyle(palette.primary)
                            .frame(width: 44, height: 44).background(palette.surface, in: Circle())
                            .overlay(Circle().stroke(palette.border, lineWidth: 1))
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(greeting).font(.system(size: 25, weight: .bold, design: .rounded)).foregroundStyle(palette.primary)
                        .contentTransition(.opacity)
                    Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: language.rawValue))))
                        .font(.system(size: 12)).foregroundStyle(palette.secondary)
                }
                if store.isLoading { ProgressView().tint(palette.primary) }
                if let error = store.errorMessage { ErrorCard(message: error, palette: palette) }

                VStack(alignment: .leading, spacing: 13) {
                    HStack(spacing: 10) {
                        Button { movePlanDate(by: -1) } label: {
                            Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.primary).frame(width: 34, height: 34)
                                .background(palette.background, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .disabled(store.isLoading)
                        .accessibilityLabel(language == .polish ? "Poprzedni dzień" : "Previous day")
                        VStack(alignment: .leading, spacing: 3) {
                            Text(planTitle).font(.system(size: 16, weight: .semibold)).foregroundStyle(palette.primary)
                            Text("\(selectedPlanLessons.count) \(language == .polish ? "lekcji" : "lessons")")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(palette.secondary)
                        }
                        Spacer(minLength: 0)
                        Button { movePlanDate(by: 1) } label: {
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.primary).frame(width: 34, height: 34)
                                .background(palette.background, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .disabled(store.isLoading)
                        .accessibilityLabel(language == .polish ? "Następny dzień" : "Next day")
                    }
                    if selectedPlanLessons.isEmpty && selectedPlanSubstitutions.isEmpty && selectedPlanEvents.isEmpty {
                        EmptyCard(text: language == .polish ? "Brak lekcji w tym dniu" : "No lessons on this day", palette: palette)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    ForEach(selectedPlanLessons) { lesson in
                        let number = lesson.details["LessonNo"] ?? lesson.details["Lesson"] ?? ""
                        let replacement = selectedPlanSubstitutions.first {
                            ($0.details["OrgLessonNo"] ?? $0.details["Lesson"] ?? "") == number && !number.isEmpty
                        }
                        TimetableCard(entry: lesson, substitution: replacement, lessonEvents: matchingAgendaEvents(for: lesson, on: selectedPlanKey, from: selectedPlanEvents), language: language, palette: palette)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    ForEach(selectedPlanSubstitutions.filter { item in
                        let originalNumber = item.details["OrgLessonNo"] ?? item.details["Lesson"] ?? ""
                        return originalNumber.isEmpty || !selectedPlanLessons.contains { ($0.details["LessonNo"] ?? "") == originalNumber }
                    }) { TimetableCard(entry: $0, substitution: $0, lessonEvents: [], language: language, palette: palette) }
                    ForEach(unmatchedAgendaEvents(lessons: selectedPlanLessons, dateKey: selectedPlanKey, events: selectedPlanEvents)) { event in
                        AgendaEventCard(event: event, language: language, palette: palette)
                    }
                }
                .padding(17).cardStyle(palette)
                .animation(.snappy(duration: 0.25), value: selectedPlanDate)

                HStack(spacing: 10) {
                    SummaryTile(title: language == .polish ? "Oceny" : "Grades", value: "\(store.entries(in: .grade).count)", symbol: "star", palette: palette)
                    SummaryTile(title: "Uwagi", value: "\(store.entries(in: .note).count)", symbol: "text.bubble", palette: palette)
                    SummaryTile(title: language == .polish ? "Obecności" : "Attendance", value: "\(store.entries(in: .attendance).count)", symbol: "checkmark.circle", palette: palette)
                }

                let recentGrades = Array(store.entries(in: .grade).prefix(3))
                if !recentGrades.isEmpty {
                    VStack(alignment: .leading, spacing: 13) {
                        SectionHeading(title: language == .polish ? "Ostatnie oceny" : "Recent grades", trailing: "", palette: palette)
                        ForEach(recentGrades) { EntryRow(entry: $0, language: language, palette: palette) }
                    }.padding(17).cardStyle(palette)
                }
                if let lastSync = store.lastSync {
                    Text((language == .polish ? "Synchronizacja · " : "Last synced · ") + lastSync.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 11)).foregroundStyle(palette.secondary)
                }
            }.padding(20)
        }.refreshable { await store.sync() }
    }
}

private struct EntryListScreen: View {
    let section: DiarySection
    @ObservedObject var store: LibrusStore
    let language: AppLanguage
    let palette: DiaryPalette
    var usesParentNavigation = false
    @State private var selectedSubject: String?
    @State private var selectedCategory: String?
    @State private var selectedDay = Date()

    private var subjects: [String] {
        Array(Set(store.entries(in: .grade).compactMap { $0.details["Subject"] }.filter { !$0.isEmpty })).sorted()
    }
    private var categories: [String] {
        let source = store.entries(in: .grade).filter { selectedSubject == nil || $0.details["Subject"] == selectedSubject }
        return Array(Set(source.compactMap { $0.details["Category"] }.filter { !$0.isEmpty })).sorted()
    }
    private var dayKey: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: selectedDay)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    private var weekdays: [Date] {
        (0..<5).compactMap { Calendar(identifier: .iso8601).date(byAdding: .day, value: $0, to: store.weekStart) }
    }
    private var lessons: [DiaryEntry] {
        store.entries(in: .timetable).filter { $0.date.hasPrefix(dayKey) }
            .sorted { ($0.details["HourFrom"] ?? "") < ($1.details["HourFrom"] ?? "") }
    }
    private var substitutions: [DiaryEntry] {
        store.entries(in: .substitution).filter {
            ($0.details["Date"] ?? $0.date).hasPrefix(dayKey) || ($0.details["OrgDate"] ?? "").hasPrefix(dayKey)
        }
    }
    private var agendaEvents: [DiaryEntry] {
        store.entries(in: .agenda).filter { sameCalendarDay($0.date, dayKey) }
    }
    private var filteredEntries: [DiaryEntry] {
        store.entries(in: section).filter {
            (selectedSubject == nil || $0.details["Subject"] == selectedSubject) &&
            (selectedCategory == nil || $0.details["Category"] == selectedCategory)
        }
    }

    var body: some View {
        Group {
            if usesParentNavigation {
                listContent
            } else {
                NavigationStack { listContent }
            }
        }
    }

    private var listContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Header(title: section.title(language), subtitle: section == .timetable ? (language == .polish ? "Twój tydzień" : "Your week") : "\(filteredEntries.count)", palette: palette)
                if section == .timetable {
                    HStack {
                        Button {
                            selectedDay = Calendar(identifier: .iso8601).date(byAdding: .weekOfYear, value: -1, to: selectedDay) ?? selectedDay
                            Task { await store.shiftWeek(by: -1) }
                        } label: { Image(systemName: "chevron.left") }
                        Spacer()
                        let end = Calendar(identifier: .iso8601).date(byAdding: .day, value: 4, to: store.weekStart) ?? store.weekStart
                        Text("\(store.weekStart.formatted(.dateTime.day().month(.abbreviated))) – \(end.formatted(.dateTime.day().month(.abbreviated)))")
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(palette.secondary)
                        Spacer()
                        Button {
                            selectedDay = Calendar(identifier: .iso8601).date(byAdding: .weekOfYear, value: 1, to: selectedDay) ?? selectedDay
                            Task { await store.shiftWeek(by: 1) }
                        } label: { Image(systemName: "chevron.right") }
                    }.font(.system(size: 15, weight: .semibold)).foregroundStyle(palette.primary).disabled(store.isLoading)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(weekdays, id: \.self) { day in
                                let active = Calendar.current.isDate(day, inSameDayAs: selectedDay)
                                Button { selectedDay = day } label: {
                                    VStack(spacing: 4) {
                                        Text(day.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: language.rawValue))).uppercased())
                                            .font(.system(size: 10, weight: .semibold))
                                        Text(day.formatted(.dateTime.day())).font(.system(size: 15, weight: .bold))
                                    }
                                    .foregroundStyle(active ? palette.background : palette.primary)
                                    .frame(width: 54, height: 58)
                                    .background(active ? palette.primary : palette.surface, in: RoundedRectangle(cornerRadius: 16))
                                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.border, lineWidth: active ? 0 : 1))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                if section == .grade {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Menu {
                                Button(language == .polish ? "Wszystkie przedmioty" : "All subjects") { selectedSubject = nil; selectedCategory = nil }
                                ForEach(subjects, id: \.self) { subject in
                                    Button(friendlyDisplayText(subject)) { selectedSubject = subject; selectedCategory = nil }
                                }
                            } label: {
                                FilterChipLabel(title: friendlyDisplayText(selectedSubject ?? (language == .polish ? "Przedmiot" : "Subject")), selected: selectedSubject != nil, palette: palette)
                            }
                            Menu {
                                Button(language == .polish ? "Wszystkie kategorie" : "All categories") { selectedCategory = nil }
                                ForEach(categories, id: \.self) { category in
                                    Button(friendlyDisplayText(category)) { selectedCategory = category }
                                }
                            } label: {
                                FilterChipLabel(title: friendlyDisplayText(selectedCategory ?? (language == .polish ? "Kategoria" : "Category")), selected: selectedCategory != nil, palette: palette)
                            }
                        }
                    }
                }

                if section == .timetable {
                    if lessons.isEmpty && substitutions.isEmpty && agendaEvents.isEmpty {
                        EmptyCard(text: store.unavailableSections.contains(.timetable)
                                  ? (language == .polish ? "Plan jest chwilowo niedostępny." : "The timetable is temporarily unavailable.")
                                  : (language == .polish ? "Brak lekcji w tym dniu" : "No lessons on this day"), palette: palette)
                    }
                    ForEach(lessons) { lesson in
                        let number = lesson.details["LessonNo"] ?? lesson.details["Lesson"] ?? ""
                        let replacement = substitutions.first {
                            ($0.details["OrgLessonNo"] ?? $0.details["Lesson"] ?? "") == number && !number.isEmpty
                        }
                        NavigationLink {
                            EntryDetailScreen(entry: replacement ?? lesson, store: store, language: language, palette: palette)
                                .toolbar(.visible, for: .navigationBar)
                                .navigationTitle((replacement ?? lesson).section.title(language))
                        } label: {
                            TimetableCard(entry: lesson, substitution: replacement, lessonEvents: matchingAgendaEvents(for: lesson, on: dayKey, from: agendaEvents), language: language, palette: palette)
                        }.buttonStyle(.plain)
                    }
                    ForEach(substitutions.filter { item in
                        let originalNumber = item.details["OrgLessonNo"] ?? item.details["Lesson"] ?? ""
                        return originalNumber.isEmpty || !lessons.contains { ($0.details["LessonNo"] ?? "") == originalNumber }
                    }) { item in
                        NavigationLink {
                            EntryDetailScreen(entry: item, store: store, language: language, palette: palette)
                                .toolbar(.visible, for: .navigationBar)
                                .navigationTitle(item.section.title(language))
                        } label: {
                        TimetableCard(entry: item, substitution: item, lessonEvents: [], language: language, palette: palette)
                        }.buttonStyle(.plain)
                    }
                    ForEach(unmatchedAgendaEvents(lessons: lessons, dateKey: dayKey, events: agendaEvents)) { event in
                        AgendaEventCard(event: event, language: language, palette: palette)
                    }
                } else {
                    if filteredEntries.isEmpty {
                        let unavailable = store.unavailableSections.contains(section)
                        EmptyCard(text: unavailable
                                  ? (language == .polish ? "Moduł chwilowo niedostępny dla tego konta." : "This module is temporarily unavailable for this account.")
                                  : (language == .polish ? "Brak wpisów." : "No entries."), palette: palette)
                    }
                    ForEach(filteredEntries) { entry in
                        NavigationLink {
                            EntryDetailScreen(entry: entry, store: store, language: language, palette: palette)
                                .toolbar(.visible, for: .navigationBar)
                                .navigationTitle(entry.section.title(language))
                        } label: {
                            EntryRow(entry: entry, language: language, palette: palette).padding(16).cardStyle(palette)
                        }.buttonStyle(.plain)
                    }
                }
                if let error = store.errorMessage { ErrorCard(message: error, palette: palette) }
            }.padding(20)
        }
        .refreshable { await store.sync() }
        .onAppear {
            if !weekdays.contains(where: { Calendar.current.isDate($0, inSameDayAs: selectedDay) }),
               let firstWeekday = weekdays.first {
                selectedDay = firstWeekday
            }
        }
        .navigationTitle(usesParentNavigation ? section.title(language) : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(usesParentNavigation ? .visible : .hidden, for: .navigationBar)
    }
}

private struct MoreScreen: View {
    @ObservedObject var store: LibrusStore
    let language: AppLanguage
    let palette: DiaryPalette
    let onNotifications: () -> Void
    private let sections: [DiarySection] = [.note, .justification, .homework, .agenda, .message, .announcement, .realization, .trip, .schoolFile, .library, .freeDay, .substitution, .luckyNumber]

    var body: some View {
        NavigationStack {
            List {
                Button(action: onNotifications) {
                    Label(language == .polish ? "Powiadomienia" : "Notifications", systemImage: "bell.badge")
                        .foregroundStyle(palette.primary)
                }
                ForEach(sections) { section in
                    NavigationLink {
                        EntryListScreen(section: section, store: store, language: language, palette: palette, usesParentNavigation: true)
                    } label: {
                        HStack {
                            Text(section.title(language))
                            Spacer()
                            Text("\(store.entries(in: section).count)").foregroundStyle(palette.secondary)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .listRowBackground(palette.surface)
            .listRowSeparatorTint(palette.border)
            .background(palette.background)
            .navigationTitle(language == .polish ? "Więcej" : "More")
        }
        .tint(palette.primary)
    }
}

private struct NotificationsScreen: View {
    @ObservedObject var store: LibrusStore
    let language: AppLanguage
    let palette: DiaryPalette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                Header(title: language == .polish ? "Powiadomienia" : "Notifications",
                       subtitle: language == .polish ? "Nowe wpisy z dziennika" : "New diary updates", palette: palette)
                let items = store.recentChanges.prefix(50)
                if items.isEmpty { EmptyCard(text: language == .polish ? "Brak powiadomień." : "No notifications.", palette: palette) }
                ForEach(Array(items)) { entry in EntryRow(entry: entry, language: language, palette: palette).padding(15).cardStyle(palette) }
                Text(language == .polish ? "Nowe wpisy są wykrywane podczas synchronizacji. iOS może wstrzymać synchronizację w tle." : "New entries are detected during sync. iOS may suspend background sync.")
                    .font(.system(size: 11)).foregroundStyle(palette.secondary)
            }.padding(20)
        }.background(palette.background)
    }
}

private struct SettingsScreen: View {
    @ObservedObject var store: LibrusStore
    @Binding var displayName: String
    @Binding var languageRaw: String
    @Binding var isDark: Bool
    let language: AppLanguage
    let palette: DiaryPalette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Header(title: language == .polish ? "Ustawienia" : "Settings",
                       subtitle: store.username, palette: palette)
                VStack(alignment: .leading, spacing: 9) {
                    Text(language == .polish ? "Twoje imię" : "Your name")
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.primary)
                    TextField(language == .polish ? "Imię wyświetlane na ekranie głównym" : "Name shown on the home screen", text: $displayName)
                        .textContentType(.givenName).textInputAutocapitalization(.words).autocorrectionDisabled()
                        .padding(14).background(palette.background, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(palette.border, lineWidth: 1))
                }.padding(16).cardStyle(palette)
                VStack(spacing: 0) {
                    Toggle(language == .polish ? "Ciemny motyw" : "Dark theme", isOn: $isDark)
                        .font(.system(size: 15, weight: .medium)).tint(palette.primary).padding(17)
                    Divider().overlay(palette.border)
                    HStack {
                        Text(language == .polish ? "Język" : "Language")
                        Spacer()
                        Picker(language == .polish ? "Język" : "Language", selection: $languageRaw) {
                            Text("Polski").tag(AppLanguage.polish.rawValue)
                            Text("English").tag(AppLanguage.english.rawValue)
                        }.labelsHidden().tint(palette.primary)
                    }.padding(.horizontal, 17).padding(.vertical, 7)
                    Divider().overlay(palette.border)
                    Button { Task { await store.sync() } } label: {
                        Label(language == .polish ? "Synchronizuj teraz" : "Sync now", systemImage: "arrow.clockwise")
                            .foregroundStyle(palette.primary).frame(maxWidth: .infinity, alignment: .leading).padding(17)
                    }
                }.cardStyle(palette)

                VStack(alignment: .leading, spacing: 9) {
                    Text(language == .polish ? "Konto Synergia" : "Synergia account")
                        .font(.system(size: 16, weight: .semibold)).foregroundStyle(palette.primary)
                    Text(language == .polish ? "Połączenie korzysta z nieoficjalnego interfejsu Librus." : "Connection uses an unofficial Librus interface.")
                        .font(.system(size: 13)).foregroundStyle(palette.secondary)
                    Button(role: .destructive) { Task { await store.signOut() } } label: {
                        Text(language == .polish ? "Wyloguj i usuń zapisane hasło" : "Sign out and remove saved password")
                            .font(.system(size: 14, weight: .medium))
                    }.padding(.top, 5)
                }.padding(17).frame(maxWidth: .infinity, alignment: .leading).cardStyle(palette)
                if let error = store.errorMessage { ErrorCard(message: error, palette: palette) }
            }.padding(20)
        }
    }
}

private struct EntryDetailScreen: View {
    let entry: DiaryEntry
    @ObservedObject var store: LibrusStore
    let language: AppLanguage
    let palette: DiaryPalette
    @State private var messageContent: String?
    @State private var messageLoaded = false

    private var visibleDetailKeys: [String] {
        let allowed: Set<String>
        switch entry.section {
        case .grade: allowed = ["Subject", "Teacher", "Category", "Weight", "Comments", "Semester"]
        case .note: allowed = ["Teacher", "Category", "Sentiment"]
        case .attendance: allowed = ["Subject", "Lesson", "Presence"]
        case .timetable: allowed = ["Teacher", "Original teacher", "Room", "HourFrom", "HourTo", "LessonNo", "Original subject"]
        case .homework: allowed = ["Teacher", "Due date"]
        case .agenda: allowed = ["Time", "Subject", "Category", "Description", "LessonNo"]
        case .message: allowed = []
        case .announcement: allowed = ["Content"]
        case .realization: allowed = ["Subject", "Topic"]
        case .justification: allowed = ["Date from", "Date to", "Status"]
        case .trip: allowed = ["Route", "Coordinator"]
        case .schoolFile: allowed = ["File status"]
        case .library: allowed = ["Due date"]
        case .freeDay: allowed = []
        case .substitution: allowed = ["Teacher", "Original teacher", "Room", "HourFrom", "HourTo", "OrgDate", "OrgLessonNo", "Original subject"]
        case .luckyNumber: allowed = []
        }
        return entry.details.keys.filter { key in
            guard allowed.contains(key), let value = entry.details[key] else { return false }
            let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return !normalized.isEmpty && !["-1", "null", "undefined", "none"].contains(normalized)
        }.sorted()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Header(title: friendlyDisplayText(entry.title), subtitle: entry.section.title(language), palette: palette)
                if !entry.subtitle.isEmpty {
                    Text(friendlyDisplayText(entry.subtitle)).font(.system(size: 15)).foregroundStyle(palette.secondary)
                }
                if !entry.date.isEmpty {
                    DetailRow(label: language == .polish ? "Data" : "Date", value: friendlyDateText(entry.date, language), palette: palette)
                }
                if entry.section == .message {
                    if let messageContent {
                        DetailRow(label: language == .polish ? "Treść" : "Message", value: messageContent, palette: palette)
                    } else if messageLoaded {
                        Text(language == .polish ? "Nie udało się załadować wiadomości." : "Could not load the message.")
                            .font(.system(size: 13)).foregroundStyle(palette.secondary)
                    } else {
                        ProgressView().tint(palette.primary)
                    }
                }
                ForEach(visibleDetailKeys, id: \.self) { key in
                    let value = entry.details[key] ?? ""
                    let displayValue = key.localizedCaseInsensitiveContains("date") || key == "Due date"
                        ? friendlyDateText(value, language)
                        : friendlyDisplayText(translatedValue(key, value, language))
                    DetailRow(label: translatedField(key, language), value: displayValue, palette: palette)
                }
            }.padding(20)
        }.background(palette.background)
            .task {
                if entry.section == .message {
                    messageContent = await store.loadFullMessage(entry)
                    messageLoaded = true
                }
            }
    }
}

private struct SummaryTile: View {
    let title: String
    let value: String
    let symbol: String
    let palette: DiaryPalette
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.secondary)
            Text(value).font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(palette.primary)
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.75)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(13).background(palette.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(palette.border, lineWidth: 1))
    }
}

private struct FilterChipLabel: View {
    let title: String
    let selected: Bool
    let palette: DiaryPalette
    var body: some View {
        HStack(spacing: 7) {
            Text(title).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
        }.font(.system(size: 12, weight: .medium)).foregroundStyle(palette.primary)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(selected ? palette.accentSurface : palette.surface, in: Capsule())
            .overlay(Capsule().stroke(palette.border, lineWidth: 1))
    }
}

private struct TimetableCard: View {
    let entry: DiaryEntry
    let substitution: DiaryEntry?
    let lessonEvents: [DiaryEntry]
    let language: AppLanguage
    let palette: DiaryPalette

    private var isSubstitution: Bool { substitution != nil || entry.section == .substitution || entry.details["IsSubstitutionClass"] == "true" }
    private var info: DiaryEntry { entry.section == .substitution ? entry : (substitution ?? entry) }
    private var start: String { entry.details["HourFrom"] ?? info.details["HourFrom"] ?? "" }
    private var end: String { entry.details["HourTo"] ?? info.details["HourTo"] ?? "" }
    private var original: String {
        substitution?.details["Original subject"] ?? substitution?.details["OriginalSubject"]
            ?? entry.details["Original subject"] ?? ""
    }
    private var previousTeacher: String {
        let fallbackTeacher = substitution == nil ? nil : entry.details["Teacher"]
        return [substitution?.details["Original teacher"], entry.details["Original teacher"], fallbackTeacher]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
    }
    private var currentTeacher: String {
        let fallbackTeacher = substitution == nil ? entry.details["Teacher"] : nil
        return [substitution?.details["Teacher"], fallbackTeacher]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
    }
    private var teacherChanged: Bool {
        !previousTeacher.isEmpty && !currentTeacher.isEmpty &&
        previousTeacher.trimmingCharacters(in: .whitespacesAndNewlines).localizedCaseInsensitiveCompare(
            currentTeacher.trimmingCharacters(in: .whitespacesAndNewlines)
        ) != .orderedSame
    }
    private var substitutionMeta: String {
        let changedLesson = substitution ?? (entry.section == .substitution ? entry : nil)
        let time = changedLesson?.details["HourFrom"] ?? entry.details["HourFrom"] ?? ""
        let room = changedLesson?.details["Room"] ?? entry.details["Room"] ?? ""
        return [time, room].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    @ViewBuilder private var teacherLine: some View {
        if teacherChanged {
            HStack(spacing: 6) {
                Text(previousTeacher).strikethrough(true, color: palette.secondary)
                Image(systemName: "arrow.right").font(.system(size: 9, weight: .semibold))
                Text(currentTeacher).fontWeight(.semibold)
            }.font(.system(size: 11)).foregroundStyle(palette.secondary)
        } else if !currentTeacher.isEmpty {
            Text(currentTeacher).font(.system(size: 11)).foregroundStyle(palette.secondary)
        } else if !previousTeacher.isEmpty {
            Text(previousTeacher).font(.system(size: 11)).foregroundStyle(palette.secondary)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 3) {
                Text(start.isEmpty ? (info.details["LessonNo"] ?? info.details["Lesson"] ?? "—") : start)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                if !end.isEmpty { Text(end).font(.system(size: 10)).foregroundStyle(palette.secondary) }
            }.foregroundStyle(palette.primary).frame(width: 48, alignment: .leading).padding(.top, 2)
            Rectangle().fill(isSubstitution ? palette.primary : palette.border).frame(width: 2)
            VStack(alignment: .leading, spacing: 5) {
                if isSubstitution {
                    Text(language == .polish ? "ZASTĘPSTWO" : "SUBSTITUTION")
                        .font(.system(size: 9, weight: .bold)).tracking(1.1).foregroundStyle(palette.secondary)
                }
                Text(friendlyDisplayText(entry.title)).font(.system(size: 15, weight: .semibold)).foregroundStyle(palette.primary)
                    .strikethrough(entry.section == .timetable && substitution != nil &&
                                   friendlyDisplayText(substitution?.title ?? "") != friendlyDisplayText(entry.title), color: palette.secondary)
                if let substitution, entry.section == .timetable {
                    if friendlyDisplayText(substitution.title) != friendlyDisplayText(entry.title) {
                        Text(friendlyDisplayText(substitution.title)).font(.system(size: 14, weight: .bold)).foregroundStyle(palette.primary)
                    }
                    teacherLine
                    if !original.isEmpty && friendlyDisplayText(original) != friendlyDisplayText(entry.title) {
                        Text((language == .polish ? "Było: " : "Was: ") + original)
                            .font(.system(size: 11)).foregroundStyle(palette.secondary)
                    }
                    if !substitutionMeta.isEmpty {
                        Text(friendlyDisplayText(substitutionMeta)).font(.system(size: 11)).foregroundStyle(palette.secondary)
                    }
                } else {
                    if isSubstitution { teacherLine }
                    if isSubstitution && !original.isEmpty {
                        Text((language == .polish ? "Było: " : "Was: ") + original)
                            .font(.system(size: 11)).foregroundStyle(palette.secondary)
                    }
                    if isSubstitution && !substitutionMeta.isEmpty {
                        Text(friendlyDisplayText(substitutionMeta)).font(.system(size: 11)).foregroundStyle(palette.secondary)
                    } else if !entry.subtitle.isEmpty {
                        Text(friendlyDisplayText(entry.subtitle)).font(.system(size: 12)).foregroundStyle(palette.secondary).lineLimit(2)
                    }
                }
                ForEach(lessonEvents) { event in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.text.magnifyingglass").font(.system(size: 11, weight: .semibold))
                            Text(friendlyDisplayText(event.title)).font(.system(size: 12, weight: .semibold))
                            if let time = event.details["Time"], !time.isEmpty {
                                Text(time).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.secondary)
                            }
                        }.foregroundStyle(palette.primary)
                        let description = event.details["Description"] ?? ""
                        if !description.isEmpty && friendlyDisplayText(description) != friendlyDisplayText(event.title) {
                            Text(friendlyDisplayText(description)).font(.system(size: 11)).foregroundStyle(palette.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.background, in: RoundedRectangle(cornerRadius: 11))
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if isSubstitution { Image(systemName: "arrow.triangle.swap").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.primary) }
        }.padding(13).background(palette.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.border, lineWidth: 1))
    }
}

private func sameCalendarDay(_ rawDate: String, _ dateKey: String) -> Bool {
    rawDate.count >= 10 && String(rawDate.prefix(10)) == dateKey
}

private func matchingAgendaEvents(for lesson: DiaryEntry, on dateKey: String, from events: [DiaryEntry]) -> [DiaryEntry] {
    events.filter { event in
        guard sameCalendarDay(event.date, dateKey) else { return false }
        let eventLesson = event.details["LessonNo"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let lessonNo = (lesson.details["LessonNo"] ?? lesson.details["Lesson"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !eventLesson.isEmpty { return !lessonNo.isEmpty && eventLesson == lessonNo }

        let eventSubject = event.details["Subject"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let lessonSubject = (lesson.details["Subject"] ?? lesson.title).trimmingCharacters(in: .whitespacesAndNewlines)
        let eventTime = event.details["Time"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let lessonTime = lesson.details["HourFrom"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !eventSubject.isEmpty {
            let sameSubject = eventSubject.localizedCaseInsensitiveCompare(lessonSubject) == .orderedSame
            return sameSubject && (eventTime.isEmpty || (!lessonTime.isEmpty && eventTime.hasPrefix(lessonTime)))
        }

        return !eventTime.isEmpty && !lessonTime.isEmpty && eventTime.hasPrefix(lessonTime)
    }
}

private func unmatchedAgendaEvents(lessons: [DiaryEntry], dateKey: String, events: [DiaryEntry]) -> [DiaryEntry] {
    let matchedIDs = Set(lessons.flatMap { matchingAgendaEvents(for: $0, on: dateKey, from: events).map(\.id) })
    return events.filter { !matchedIDs.contains($0.id) }
        .sorted { ($0.details["Time"] ?? "") < ($1.details["Time"] ?? "") }
}

private struct AgendaEventCard: View {
    let event: DiaryEntry
    let language: AppLanguage
    let palette: DiaryPalette

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(event.details["Time"].flatMap { $0.isEmpty ? nil : $0 } ?? (language == .polish ? "Wpis" : "Event"))
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(palette.secondary).frame(width: 48, alignment: .leading).padding(.top, 2)
            Rectangle().fill(palette.border).frame(width: 2)
            VStack(alignment: .leading, spacing: 5) {
                Text(friendlyDisplayText(event.title)).font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.primary)
                let description = event.details["Description"] ?? ""
                if !description.isEmpty && friendlyDisplayText(description) != friendlyDisplayText(event.title) {
                    Text(friendlyDisplayText(description)).font(.system(size: 12)).foregroundStyle(palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                let subject = event.details["Subject"] ?? ""
                if !subject.isEmpty {
                    Text(friendlyDisplayText(subject)).font(.system(size: 11, weight: .medium)).foregroundStyle(palette.secondary)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(13).background(palette.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.border, lineWidth: 1))
    }
}

private struct EntryRow: View {
    let entry: DiaryEntry
    let language: AppLanguage
    let palette: DiaryPalette
    private var heading: String {
        friendlyDisplayText(entry.section == .grade && !entry.subtitle.isEmpty ? entry.subtitle : entry.title)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: icon(for: entry.section)).font(.system(size: 15, weight: .medium))
                    .foregroundStyle(palette.primary).frame(width: 36, height: 36).background(palette.background, in: Circle())
                if entry.section == .note {
                    Circle().fill(noteIndicatorColor(entry)).frame(width: 10, height: 10)
                        .overlay(Circle().stroke(palette.surface, lineWidth: 2)).offset(x: 1, y: -1)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(heading)
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(palette.primary).lineLimit(2)
                if entry.section != .grade && !entry.subtitle.isEmpty {
                    Text(friendlyDisplayText(entry.subtitle)).font(.system(size: 13)).foregroundStyle(palette.secondary).lineLimit(3)
                }
                if !entry.date.isEmpty { Text(friendlyDateText(entry.date, language)).font(.system(size: 11)).foregroundStyle(palette.secondary) }
            }
            Spacer(minLength: 0)
            if entry.section == .grade {
                Text(entry.title).font(.system(size: 16, weight: .bold)).foregroundStyle(palette.primary)
            }
        }
    }
}

private func friendlyDisplayText(_ value: String) -> String {
    let parts = value.components(separatedBy: " · ").map { part -> String in
        guard part.range(of: "^[A-Z0-9]+(?:_[A-Z0-9]+)+$", options: .regularExpression) != nil else { return part }
        return part.split(separator: "_").enumerated().map { index, word in
            index == 0 ? word.lowercased().capitalized : word.lowercased()
        }.joined(separator: " ")
    }
    return parts.joined(separator: " · ").trimmingCharacters(in: .whitespacesAndNewlines)
}

private func friendlyDateText(_ value: String, _ language: AppLanguage) -> String {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    let isoFormatter = ISO8601DateFormatter()
    let date = isoFormatter.date(from: trimmed) ?? {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        return parser.date(from: String(trimmed.prefix(10)))
    }()
    guard let date else { return friendlyDisplayText(trimmed) }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: language.rawValue)
    formatter.dateStyle = .medium
    formatter.timeStyle = .none
    return formatter.string(from: date)
}

private func noteIndicatorColor(_ entry: DiaryEntry) -> Color {
    let sentiment = (entry.details["Sentiment"] ?? "").lowercased()
    let category = (entry.details["Category"] ?? "").lowercased()
    if ["true", "1", "yes", "positive", "pozytywna", "pozytywny"].contains(sentiment) || category.contains("pozytyw") {
        return Color(red: 0.16, green: 0.62, blue: 0.32)
    }
    if ["false", "0", "no", "negative", "negatywna", "negatywny"].contains(sentiment) || category.contains("negatyw") {
        return Color(red: 0.84, green: 0.20, blue: 0.20)
    }
    return Color.gray
}

private struct DetailRow: View {
    let label: String
    let value: String
    let palette: DiaryPalette
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.system(size: 12, weight: .medium)).foregroundStyle(palette.secondary)
            Text(value).font(.system(size: 15)).foregroundStyle(palette.primary).textSelection(.enabled)
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading).cardStyle(palette)
    }
}

private struct Header: View {
    let title: String
    let subtitle: String
    let palette: DiaryPalette
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 28, weight: .bold)).foregroundStyle(palette.primary)
            Text(subtitle).font(.system(size: 13)).foregroundStyle(palette.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SectionHeading: View {
    let title: String
    let trailing: String
    let palette: DiaryPalette
    var body: some View {
        HStack {
            Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(palette.primary)
            Spacer()
            Text(trailing).font(.system(size: 12)).foregroundStyle(palette.secondary)
        }
    }
}

private struct ErrorCard: View {
    let message: String
    let palette: DiaryPalette
    var body: some View {
        Text(message).font(.system(size: 13)).foregroundStyle(palette.primary)
            .padding(15).frame(maxWidth: .infinity, alignment: .leading).cardStyle(palette)
    }
}

private struct EmptyCard: View {
    let text: String
    let palette: DiaryPalette
    var body: some View {
        Text(text).font(.system(size: 14)).foregroundStyle(palette.secondary)
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).cardStyle(palette)
    }
}

private struct TabBar: View {
    @Binding var selection: DiaryTab
    let language: AppLanguage
    let palette: DiaryPalette
    var body: some View {
        HStack(spacing: 0) {
            ForEach(DiaryTab.allCases) { tab in
                Button {
                    withAnimation(.snappy(duration: 0.22)) { selection = tab }
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: tab.symbol).font(.system(size: 17, weight: selection == tab ? .semibold : .regular))
                            .scaleEffect(selection == tab ? 1.08 : 1)
                        Text(tab.title(language)).font(.system(size: 9, weight: selection == tab ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
                    }.foregroundStyle(selection == tab ? palette.primary : palette.secondary)
                        .animation(.snappy(duration: 0.22), value: selection)
                        .frame(maxWidth: .infinity).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.padding(.top, 11).padding(.bottom, 8).background(palette.surface)
            .overlay(alignment: .top) { Rectangle().fill(palette.border).frame(height: 1) }
    }
}

private func icon(for section: DiarySection) -> String {
    switch section {
    case .grade: "star"
    case .note: "exclamationmark.bubble"
    case .attendance: "checkmark.circle"
    case .timetable: "calendar"
    case .homework: "book.closed"
    case .agenda: "list.bullet.clipboard"
    case .message: "envelope"
    case .announcement: "megaphone"
    case .realization: "checkmark.seal"
    case .justification: "doc.text"
    case .trip: "bus"
    case .schoolFile: "doc"
    case .library: "books.vertical"
    case .freeDay: "sun.max"
    case .substitution: "arrow.triangle.swap"
    case .luckyNumber: "number"
    }
}

private func translatedField(_ key: String, _ language: AppLanguage) -> String {
    let polish = ["Teacher": "Nauczyciel", "Subject": "Przedmiot", "Category": "Kategoria", "Weight": "Waga",
                  "Comments": "Komentarz nauczyciela", "Sentiment": "Rodzaj", "Lesson": "Lekcja", "Presence": "Obecność",
                  "Due date": "Termin", "Time": "Godzina", "Content": "Treść", "Grade": "Ocena", "Date": "Data",
                  "Date from": "Od", "Date to": "Do", "Status": "Status", "Route": "Trasa", "Coordinator": "Opiekun",
                  "File status": "Status pliku", "Download path": "Plik", "Room": "Sala", "AddDate": "Dodano",
                  "Semester": "Semestr", "LessonNo": "Numer lekcji", "HourFrom": "Od", "HourTo": "Do",
                  "Topic": "Temat", "Text": "Treść", "DueDate": "Termin", "DateFrom": "Od", "DateTo": "Do",
                  "TimeFrom": "Godzina", "Positive": "Rodzaj", "IsCancelled": "Lekcja odwołana", "IsSubstitutionClass": "Zastępstwo",
                  "OrgDate": "Pierwotna data", "OrgLessonNo": "Pierwotny numer lekcji", "Original subject": "Pierwotny przedmiot",
                  "Original teacher": "Poprzedni nauczyciel", "Description": "Opis", "LessonNo": "Numer lekcji"]
    let english = ["Teacher": "Teacher", "Subject": "Subject", "Category": "Category", "Weight": "Weight",
                   "Comments": "Teacher's comment", "Sentiment": "Type", "Lesson": "Lesson", "Presence": "Counts as present",
                   "Due date": "Due date", "Time": "Time", "Content": "Content", "Grade": "Grade", "Date": "Date",
                   "Date from": "From", "Date to": "To", "Status": "Status", "Route": "Route", "Coordinator": "Coordinator",
                   "File status": "File status", "Download path": "File", "Room": "Room", "AddDate": "Added",
                   "Semester": "Semester", "LessonNo": "Lesson number", "HourFrom": "Starts", "HourTo": "Ends",
                   "Topic": "Topic", "Text": "Text", "DueDate": "Due date", "DateFrom": "From", "DateTo": "To",
                   "TimeFrom": "Time", "Positive": "Type", "IsCancelled": "Cancelled", "IsSubstitutionClass": "Substitution",
                   "OrgDate": "Original date", "OrgLessonNo": "Original lesson number", "Original subject": "Original subject",
                   "Original teacher": "Previous teacher", "Description": "Description", "LessonNo": "Lesson number"]
    return (language == .polish ? polish[key] : english[key]) ?? key
}

private func translatedValue(_ key: String, _ value: String, _ language: AppLanguage) -> String {
    if key == "Sentiment" {
        switch (value, language) {
        case ("0", .polish): return "Negatywna"
        case ("1", .polish): return "Pozytywna"
        case ("2", .polish): return "Neutralna"
        case ("0", .english): return "Negative"
        case ("1", .english): return "Positive"
        case ("2", .english): return "Neutral"
        default: return value
        }
    }
    if key == "Presence" { return value == "1" || value.lowercased() == "true" ? (language == .polish ? "Tak" : "Yes") : (language == .polish ? "Nie" : "No") }
    return value
}

private extension View {
    func cardStyle(_ palette: DiaryPalette) -> some View {
        background(palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(palette.border, lineWidth: 1))
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

#Preview { ContentView() }
