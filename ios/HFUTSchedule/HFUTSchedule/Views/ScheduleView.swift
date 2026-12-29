import SwiftUI

struct ScheduleView: View {
    @EnvironmentObject private var scheduleStore: ScheduleStore
    @EnvironmentObject private var eventStore: CustomEventStore
    @EnvironmentObject private var recordsStore: AcademicRecordsStore
    @EnvironmentObject private var notificationManager: CourseNotificationManager
    @State private var selectedWeek = 1
    @State private var didChooseInitialWeek = false
    @State private var showingAdd = false
    @State private var showingAcademicSync = false
    @State private var showingWeekPicker = false
    @State private var selectedCourse: Course?
    @State private var editingEvent: CustomEvent?
    @State private var selectedExam: ResolvedAcademicExam?
    @State private var exportMessage: String?
    @StateObject private var sources = ScheduleSourceCoordinator.shared
    @AppStorage(AppSettingsKey.defaultCourseSource) private var sourceID = "academic"
    @State private var showingSources = false
    @State private var showingCalendar = false
    @AppStorage("scheduleShowsWeekend") private var showsWeekend = false
    @AppStorage(AppSettingsKey.autoTermStart) private var autoTermStart = true
    @AppStorage(AppSettingsKey.manualTermStart) private var manualTermStart = 0.0
    @AppStorage(AppSettingsKey.manualSemesterID) private var manualSemesterID = 0

    private var activeSemesterID: Int {
        if !autoTermStart, manualSemesterID > 0 { return manualSemesterID }
        return AcademicPortal.automaticSemesterID
    }

    private var termStart: Date? {
        ScheduleCalendar.termStart(from: scheduleStore.courses)
            ?? ScheduleCalendar.calendar.dateInterval(of: .weekOfYear, for: Date())?.start
    }

    private var selectedCourses: [Course] {
        let regular = ScheduleCalendar.courses(scheduleStore.courses, in: selectedWeek)
        guard let monday = ScheduleCalendar.startDate(of: selectedWeek, termStart: termStart) else { return regular }
        let events = eventStore.events.flatMap { $0.timetableCourses(in: monday, calendar: ScheduleCalendar.calendar) }
        let exams = UpcomingExamResolver.timetableCourses(recordsStore.exams, inWeekStarting: monday, calendar: ScheduleCalendar.calendar)
        return regular + events + exams
    }

    private var maximumWeek: Int {
        let listed = scheduleStore.courses.flatMap { $0.weekIndices ?? [] }.max() ?? 1
        let examWeek: Int = recordsStore.exams.compactMap { exam in
            guard let start = termStart, let date = exam.startDate else { return nil }
            return (ScheduleCalendar.calendar.dateComponents([.day], from: start, to: date).day ?? 0) / 7 + 1
        }.max() ?? 1
        return max(20, min(52, max(listed, examWeek, ScheduleCalendar.currentWeek(termStart: termStart))))
    }

    private var visibleWeekdays: [Int] {
        showsWeekend ? Array(1...7) : Array(1...5)
    }

    private var visibleCourses: [Course] {
        selectedCourses.filter { visibleWeekdays.contains($0.weekday) }
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    ScheduleWeekHeader(week: selectedWeek, termStart: termStart, visibleWeekdays: visibleWeekdays)

                        TimetableGridView(
                            courses: visibleCourses,
                            visibleWeekdays: visibleWeekdays,
                            week: selectedWeek,
                            termStart: termStart,
                            onCreateAt: createEvent
                        ) { course in
                            if course.source == "exam" {
                                selectedExam = UpcomingExamResolver.resolved(recordsStore.exams, calendar: ScheduleCalendar.calendar).first { $0.id == course.id }
                            } else if let event = eventStore.events.first(where: { $0.id == course.id }) { editingEvent = event }
                            else { selectedCourse = course }
                        }
                        .overlay(alignment: .top) {
                            if visibleCourses.isEmpty {
                                ContentUnavailableView(emptyTitle, systemImage: "calendar.badge.checkmark",
                                    description: Text(emptyDescription + " 双击空白处添加日程。"))
                                    .allowsHitTesting(false)
                            }
                        }
                }
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 92)
            }
            .simultaneousGesture(weekSwipeGesture)

            WeekStepper(
                week: selectedWeek,
                canGoBack: selectedWeek > 1,
                canGoForward: selectedWeek < maximumWeek,
                onBack: { moveWeek(-1) },
                onCurrent: { goToCurrentWeek() },
                onForward: { moveWeek(1) },
                onChoose: { showingWeekPicker = true }
            )
            .padding(.trailing, 16)
            .padding(.bottom, 12)
        }
        .background(AppTheme.background.ignoresSafeArea())
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(showsWeekend ? "隐藏周末" : "显示周末", systemImage: showsWeekend ? "calendar.badge.minus" : "calendar.badge.plus") {
                    withAnimation(.snappy) { showsWeekend.toggle() }
                }
                Button("教务同步", systemImage: "arrow.triangle.2.circlepath") {
                    showingAcademicSync = true
                }
                Menu("课表操作", systemImage: "ellipsis.circle") {
                    Menu("切换学期（\(AcademicPortal.shortSemesterTitle(for: activeSemesterID))）", systemImage: "calendar.badge.clock") {
                        Button {
                            Task { await sources.switchSemester(to: nil, source: ScheduleSource(rawValue: sourceID) ?? .academic, store: scheduleStore) }
                        } label: {
                            Label("当前学期 · \(AcademicPortal.semesterTitle(for: AcademicPortal.automaticSemesterID))",
                                  systemImage: autoTermStart ? "checkmark" : "calendar")
                        }
                        Button {
                            Task { await sources.switchSemester(to: AcademicPortal.nextSemesterID, source: ScheduleSource(rawValue: sourceID) ?? .academic, store: scheduleStore) }
                        } label: {
                            Label("下个学期 · \(AcademicPortal.semesterTitle(for: AcademicPortal.nextSemesterID))",
                                  systemImage: (!autoTermStart && activeSemesterID == AcademicPortal.nextSemesterID) ? "checkmark" : "arrow.right.circle")
                        }
                        Button {
                            Task { await sources.switchSemester(to: AcademicPortal.previousSemesterID, source: ScheduleSource(rawValue: sourceID) ?? .academic, store: scheduleStore) }
                        } label: {
                            Label("上个学期 · \(AcademicPortal.semesterTitle(for: AcademicPortal.previousSemesterID))",
                                  systemImage: (!autoTermStart && activeSemesterID == AcademicPortal.previousSemesterID) ? "checkmark" : "arrow.left.circle")
                        }
                    }
                    Button("课表来源与好友", systemImage: "person.2") { showingSources = true }
                    Button("刷新当前来源", systemImage: "arrow.clockwise") {
                        Task { await sources.refresh(ScheduleSource(rawValue: sourceID) ?? .academic, store: scheduleStore) }
                    }.disabled(sources.isLoading)
                    Button("选择周次", systemImage: "calendar") { showingWeekPicker = true }
                    Button("恢复课表高度", systemImage: "arrow.up.and.down") {
                        UserDefaults.standard.set(68.0, forKey: "calendarHourHeight")
                    }
                    Button("导出到系统日历", systemImage: "calendar.badge.plus") {
                        showingCalendar = true
                    }
                    .disabled(scheduleStore.courses.isEmpty)
                    Button("添加课程", systemImage: "plus") { showingAdd = true }
                }
            }
        }
        .sheet(isPresented: $showingAdd) {
            AddCourseView(defaultWeekday: Calendar.current.component(.weekday, from: Date()).mondayBasedWeekday)
        }
        .sheet(item: $editingEvent) { CustomEventEditor(event: $0) }
        .sheet(item: $selectedExam) { item in
            AppNavigationStack { UpcomingExamDetailView(item: item) }
        }
        .sheet(isPresented: $showingAcademicSync) {
            AcademicScheduleSyncView()
        }
        .sheet(isPresented: $showingSources) { AppNavigationStack { ScheduleSourcesView() } }
        .sheet(isPresented: $showingCalendar) { AppNavigationStack { CalendarIntegrationView() } }
        .safeAreaInset(edge: .top) {
            VStack(spacing: 4) {
                if !autoTermStart {
                    HStack(spacing: 8) {
                        Label("正在查看 \(AcademicPortal.semesterTitle(for: activeSemesterID))", systemImage: "calendar.badge.clock")
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        Spacer()
                        Button("同步") { showingAcademicSync = true }
                            .font(.caption.weight(.semibold))
                        Button("回本学期") {
                            Task { await sources.switchSemester(to: nil, source: ScheduleSource(rawValue: sourceID) ?? .academic, store: scheduleStore) }
                        }
                        .font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.horizontal, 10)
                    .padding(.top, 2)
                }
                if sources.isLoading { ProgressView("正在更新课表…").font(.caption).padding(6) }
                else if let message = sources.message { Text(message).font(.caption).foregroundStyle(.secondary).padding(6) }
            }
        }
        .sheet(isPresented: $showingWeekPicker) {
            WeekPickerSheet(selectedWeek: $selectedWeek, maximumWeek: maximumWeek,
                courses: scheduleStore.courses, termStart: termStart)
                .presentationDetents([.medium, .large])
                .presentationBackground(.ultraThinMaterial)
        }
        .navigationDestination(isPresented: selectedCourseBinding) {
            if let selectedCourse {
                CourseDetailView(course: selectedCourse)
            }
        }
        .alert("日历", isPresented: Binding(
            get: { exportMessage != nil },
            set: { if !$0 { exportMessage = nil } }
        )) {
            Button("好") { exportMessage = nil }
        } message: {
            Text(exportMessage ?? "")
        }
        .onAppear { chooseInitialWeekIfNeeded() }
        .onChange(of: autoTermStart) { _, _ in chooseInitialWeekIfNeeded(force: true) }
        .onChange(of: manualTermStart) { _, _ in chooseInitialWeekIfNeeded(force: true) }
        .onChange(of: manualSemesterID) { _, _ in chooseInitialWeekIfNeeded(force: true) }
        .onChange(of: selectedWeek) { _, _ in
            revealWeekendIfNeeded()
            if sourceID == "zhijian" {
                Task { await sources.refresh(.zhiJian, store: scheduleStore,
                    weekStarting: ScheduleCalendar.startDate(of: selectedWeek, termStart: termStart)) }
            }
        }
        .onChange(of: selectedCourses) { _, _ in revealWeekendIfNeeded() }
        .onChange(of: scheduleStore.courses) { _, _ in chooseInitialWeekIfNeeded(force: true) }
        .onChange(of: scheduleStore.courses) { _, courses in
            Task { try? await notificationManager.reschedule(for: courses) }
        }
    }

    private func createEvent(weekday: Int, hour: Double) {
        guard let monday = ScheduleCalendar.startDate(of: selectedWeek, termStart: termStart),
              let day = ScheduleCalendar.calendar.date(byAdding: .day, value: weekday - 1, to: monday),
              let start = ScheduleCalendar.calendar.date(byAdding: .minute, value: Int(hour * 60), to: day) else { return }
        // 对齐上游 73690be1：课程表新建日程默认持续 45 分钟（一节课时长）。
        editingEvent = CustomEvent(title: "", start: start, end: start.addingTimeInterval(45 * 60))
    }

    private var selectedCourseBinding: Binding<Bool> {
        Binding(
            get: { selectedCourse != nil },
            set: { if !$0 { selectedCourse = nil } }
        )
    }

    private var navigationTitle: String {
        guard let monday = ScheduleCalendar.startDate(of: selectedWeek, termStart: termStart) else {
            return "第 \(selectedWeek) 周"
        }
        let todayWeekday = Calendar.current.component(.weekday, from: Date()).mondayBasedWeekday
        let date = ScheduleCalendar.calendar.date(byAdding: .day, value: todayWeekday - 1, to: monday) ?? monday
        return "\(date.formatted(.dateTime.month(.twoDigits).day(.twoDigits))) 第\(selectedWeek)周 \(Course.weekdayNames[todayWeekday - 1])"
    }

    private var emptyTitle: String {
        if !showsWeekend && selectedCourses.contains(where: { $0.weekday > 5 }) {
            return "本周课程仅在周末"
        }
        return "第 \(selectedWeek) 周没有课程"
    }

    private var emptyDescription: String {
        if !showsWeekend && selectedCourses.contains(where: { $0.weekday > 5 }) {
            return "点击右上角“显示周末”查看周六、周日课程。"
        }
        return "左右滑动切换周次，或点击右下角周次返回本周。"
    }

    private var weekSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height),
                      abs(value.predictedEndTranslation.width) > 70 else { return }
                moveWeek(value.predictedEndTranslation.width < 0 ? 1 : -1)
            }
    }

    private func moveWeek(_ delta: Int) {
        let target = min(maximumWeek, max(1, selectedWeek + delta))
        guard target != selectedWeek else { return }
        withAnimation(.spring(response: 0.38, dampingFraction: 1)) { selectedWeek = target }
    }

    private func goToCurrentWeek() {
        let week = min(maximumWeek, ScheduleCalendar.currentWeek(termStart: termStart))
        withAnimation(.spring(response: 0.38, dampingFraction: 1)) { selectedWeek = week }
    }

    private func chooseInitialWeekIfNeeded(force: Bool = false) {
        guard force || !didChooseInitialWeek else { return }
        selectedWeek = min(maximumWeek, ScheduleCalendar.currentWeek(termStart: termStart))
        didChooseInitialWeek = true
        revealWeekendIfNeeded()
    }

    private func revealWeekendIfNeeded() {
        if selectedCourses.contains(where: { $0.weekday > 5 }) { showsWeekend = true }
    }

    @MainActor
    private func exportToCalendar() async {
        do {
            let count = try await CalendarExporter().export(scheduleStore.courses)
            exportMessage = "已写入 \(count) 个课程日程。"
        } catch {
            exportMessage = error.localizedDescription
        }
    }
}

private extension Int {
    var mondayBasedWeekday: Int {
        self == 1 ? 7 : self - 1
    }
}

private struct AddCourseView: View {
    @EnvironmentObject private var scheduleStore: ScheduleStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var teacher = ""
    @State private var location = ""
    @State private var weekday: Int
    @State private var startTime = Date()
    @State private var endTime = Date().addingTimeInterval(100 * 60)

    init(defaultWeekday: Int) {
        _weekday = State(initialValue: defaultWeekday)
    }

    var body: some View {
        AppNavigationStack {
            Form {
                if let error = scheduleStore.storageError { Text(error).foregroundStyle(.red) }
                Section("课程") {
                    TextField("课程名称", text: $name)
                    TextField("教师（可选）", text: $teacher)
                    TextField("地点（可选）", text: $location)
                }
                Section("时间") {
                    Picker("星期", selection: $weekday) {
                        ForEach(1...7, id: \.self) { value in
                            Text(Course.weekdayNames[value - 1]).tag(value)
                        }
                    }
                    DatePicker("开始", selection: $startTime, displayedComponents: .hourAndMinute)
                    DatePicker("结束", selection: $endTime, displayedComponents: .hourAndMinute)
                }
            }
            .navigationTitle("添加课程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let saved = scheduleStore.add(
                            Course(
                                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                teacher: teacher,
                                location: location,
                                weekday: weekday,
                                startTime: ScheduleCalendar.clockString(startTime),
                                endTime: ScheduleCalendar.clockString(endTime),
                                colorIndex: Int.random(in: 0..<5)
                            )
                        )
                        if saved { dismiss() }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || endTime <= startTime)
                }
            }
        }
    }
}
