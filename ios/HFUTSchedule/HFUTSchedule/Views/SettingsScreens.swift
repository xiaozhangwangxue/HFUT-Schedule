import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 通用行组件

struct SettingsIcon: View {
    let systemName: String
    var tint: Color = AppTheme.accent

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 30, height: 30)
            .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

struct SettingsToggleRow: View {
    let icon: String
    let title: String
    var subtitle: String?
    var tint: Color = AppTheme.accent
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 12) {
                SettingsIcon(systemName: icon, tint: tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.medium))
                    if let subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct SettingsNavigationRow<Destination: View>: View {
    let icon: String
    let title: String
    var subtitle: String?
    var value: String?
    var tint: Color = AppTheme.accent
    @ViewBuilder var destination: () -> Destination

    var body: some View {
        AppNavigationLink {
            destination()
        } label: {
            HStack(spacing: 12) {
                SettingsIcon(systemName: icon, tint: tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.medium))
                    if let subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if let value {
                    Text(value).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - 外观

struct AppearanceSettingsView: View {
    @AppStorage(AppSettingsKey.appearance) private var appearance = AppAppearance.auto.rawValue
    @AppStorage(AppSettingsKey.pureBlack) private var pureBlack = false
    @AppStorage(AppSettingsKey.webDarkMode) private var webDarkMode = false
    @AppStorage(AppSettingsKey.accentHex) private var accentHex = ""
    @AppStorage(AppSettingsKey.accentSaturation) private var saturation = 1.0
    @AppStorage(AppSettingsKey.liquidGlass) private var liquidGlass = true
    @AppStorage(AppSettingsKey.teacherDisplayMode) private var teacherMode = 0
    @AppStorage(AppSettingsKey.colorStyle) private var colorStyle = ThemeColorStyle.normal.rawValue
    @AppStorage(AppSettingsKey.bottomBarStyle) private var bottomStyle = "system"
    @AppStorage(AppSettingsKey.bottomBarInset) private var bottomInset = 8.0
    @AppStorage(AppSettingsKey.mergeConflictingSquares) private var mergeConflicts = false
    @AppStorage(AppSettingsKey.timetableAppearance) private var timetableAppearance = AppAppearance.auto.rawValue
    @AppStorage(AppSettingsKey.backgroundBlur) private var backgroundBlur = 0.35
    @AppStorage(AppSettingsKey.showAllTabLabels) private var showAllTabLabels = true
    @State private var backgroundItem: PhotosPickerItem?
    @State private var accentItem: PhotosPickerItem?
    @State private var photoError: String?
    @State private var customColor = Color.blue

    private var backgroundColor: Binding<Color> {
        Binding(
            get: { accentHex.isEmpty ? AppTheme.defaultAccent : Color(hex: accentHex) ?? AppTheme.defaultAccent },
            set: { newValue in
                accentHex = newValue.hexString ?? ""
                AppTheme.applyAccent(hex: accentHex, saturation: saturation)
            }
        )
    }

    private var hueBinding: Binding<Double> {
        Binding(get: {
            let color = UIColor(Color(hex: accentHex) ?? AppTheme.defaultAccent)
            var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
            color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
            return Double(hue)
        }, set: { hue in
            accentHex = Color(uiColor: UIColor(hue: hue, saturation: 0.72, brightness: 0.92, alpha: 1)).hexString ?? ""
            AppTheme.applyAccent(hex: accentHex, saturation: saturation)
        })
    }

    var body: some View {
        List {
            Section("深浅色") {
                Picker("深浅色", selection: $appearance) {
                    ForEach(AppAppearance.allCases) { mode in
                        Text(mode.title).tag(mode.rawValue)
                    }
                }
                SettingsToggleRow(icon: "moon.fill", title: "纯黑深色背景",
                                  subtitle: "OLED 屏在深色模式时使用不发光的纯黑背景",
                                  tint: .purple, isOn: $pureBlack)
                SettingsToggleRow(icon: "globe.desk.fill", title: "强制网页深色模式",
                                  subtitle: "给校内网页注入深色样式，显示异常时可关闭",
                                  tint: .indigo, isOn: $webDarkMode)
            }

            Section("主题色") {
                Picker("配色风格", selection: $colorStyle) {
                    ForEach(ThemeColorStyle.allCases) { Text($0.title).tag($0.rawValue) }
                }
                PhotosPicker(selection: $accentItem, matching: .images) {
                    Label("从照片提取主题色", systemImage: "photo.badge.checkmark")
                }
                HStack {
                    SettingsIcon(systemName: "paintpalette.fill")
                    Text("自定义取色").font(.subheadline.weight(.medium))
                    Spacer()
                    ColorPicker("", selection: backgroundColor, supportsOpacity: false)
                        .labelsHidden()
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("色相").font(.subheadline)
                    Slider(value: hueBinding, in: 0...1).tint(backgroundColor.wrappedValue)
                }
                HStack {
                    SettingsIcon(systemName: "sun.max.fill", tint: .orange)
                    Text("鲜艳度").font(.subheadline.weight(.medium))
                    Slider(value: $saturation, in: 0.6...1.4, step: 0.05)
                        .onChange(of: saturation) { _, value in
                            AppTheme.applyAccent(hex: accentHex, saturation: value)
                        }
                    Text(String(format: "%.0f%%", saturation * 100))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("恢复默认主题色") {
                    accentHex = ""
                    saturation = 1.0
                    AppTheme.applyAccent(hex: "", saturation: 1)
                }
                .font(.subheadline)
            }

            Section("特效") {
                SettingsToggleRow(icon: "cube.transparent.fill", title: "液态玻璃",
                                  subtitle: "使用系统材质实现毛玻璃与层级模糊",
                                  tint: AppTheme.cyan, isOn: $liquidGlass)
                AppNavigationLink("层级模糊与转场配置") { MotionAppearanceSettingsView() }
                Text("动效与透明度会自动跟随系统的「减弱动态效果」「降低透明度」设置。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("课程表") {
                Picker("显示教师", selection: $teacherMode) {
                    Text("不显示").tag(0); Text("仅多名教师时").tag(1); Text("始终显示").tag(2)
                }
                AppNavigationLink("方格高度、文字与透明度") { TimetableAppearanceSettingsView() }
                SettingsToggleRow(icon: "rectangle.stack.fill", title: "合并冲突方格",
                                  subtitle: "同一时间段的课程合并显示",
                                  tint: .teal, isOn: $mergeConflicts)
                PhotosPicker(selection: $backgroundItem, matching: .images) {
                    HStack(spacing: 12) {
                        SettingsIcon(systemName: "photo.fill", tint: .pink)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("课程表背景").font(.subheadline.weight(.medium))
                            Text("选择一张图片作为课表背景").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                    }
                }
                if TimetableBackgroundStore.hasBackground {
                    Picker("课表深浅色", selection: $timetableAppearance) {
                        ForEach(AppAppearance.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    HStack {
                        SettingsIcon(systemName: "drop.fill", tint: .pink)
                        Text("前景模糊").font(.subheadline.weight(.medium))
                        Slider(value: $backgroundBlur, in: 0...1, step: 0.05)
                        Text("\(Int(backgroundBlur * 100))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button("移除背景", role: .destructive) {
                        TimetableBackgroundStore.clear()
                    }
                    .font(.subheadline)
                }
            }

            Section("底栏") {
                Picker("底栏样式", selection: $bottomStyle) {
                    Text("系统").tag("system"); Text("悬浮").tag("floating")
                }
                if bottomStyle == "floating" {
                    HStack { Text("底部间距"); Slider(value: $bottomInset, in: 0...32, step: 1); Text("\(Int(bottomInset))") }
                }
                SettingsToggleRow(icon: "dock.rectangle", title: "显示所有底栏标签",
                                  subtitle: "显示全部标签或仅显示选中项",
                                  tint: .brown, isOn: $showAllTabLabels)
            }
        }
        .navigationTitle("外观")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            AppSettingsKey.migrateLegacyPreferences()
            customColor = backgroundColor.wrappedValue
        }
        .onChange(of: colorStyle) { _, _ in AppTheme.applyAccent(hex: accentHex, saturation: saturation) }
        .onChange(of: accentItem) { _, item in
            guard let item else { return }
            Task {
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else { throw CocoaError(.fileReadCorruptFile) }
                    accentHex = try ThemeImageColorExtractor.dominantHex(in: data)
                    AppTheme.applyAccent(hex: accentHex, saturation: saturation)
                } catch { photoError = "无法从这张照片取色：\(error.localizedDescription)" }
            }
        }
        .alert("照片取色", isPresented: Binding(get: { photoError != nil }, set: { if !$0 { photoError = nil } })) {
            Button("好") { photoError = nil }
        } message: { Text(photoError ?? "") }
        .onChange(of: backgroundItem) { _, item in
            guard let item else { return }
            Task { await saveBackground(item) }
        }
    }

    @MainActor
    private func saveBackground(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        TimetableBackgroundStore.save(data)
    }
}

// MARK: - 偏好与配置

struct PreferencesSettingsView: View {
    @EnvironmentObject private var eventStore: CustomEventStore
    @EnvironmentObject private var recordsStore: AcademicRecordsStore
    @EnvironmentObject private var studentStore: AcademicStudentStore
    @EnvironmentObject private var scheduleStore: ScheduleStore
    @EnvironmentObject private var notificationManager: CourseNotificationManager
    @EnvironmentObject private var appState: AppState

    @AppStorage(AppSettingsKey.defaultCourseSource) private var courseSource = ScheduleSource.academic.rawValue
    @AppStorage(AppSettingsKey.autoTermStart) private var autoTermStart = true
    @AppStorage(AppSettingsKey.manualTermStart) private var manualTermStart = 0.0
    @AppStorage(AppSettingsKey.manualSemesterID) private var manualSemesterID = 0
    @AppStorage(AppSettingsKey.focusShowsCard) private var focusShowsCard = true
    @AppStorage(AppSettingsKey.focusShowsElectric) private var focusShowsElectric = true
    @AppStorage(AppSettingsKey.focusShowsNetwork) private var focusShowsNetwork = true
    @AppStorage(AppSettingsKey.focusShowsTomorrow) private var focusShowsTomorrow = true
    @AppStorage(AppSettingsKey.focusShowsWeather) private var focusShowsWeather = true
    @AppStorage(AppSettingsKey.showFinishedToday) private var showFinishedToday = true
    @AppStorage(AppSettingsKey.showExpiredEvents) private var showExpiredEvents = false
    @AppStorage(AppSettingsKey.focusCardAction) private var focusCardAction = FocusCardAction.recharge.rawValue
    @AppStorage(AppSettingsKey.xuanchengQuota) private var xuanchengQuota = AppSettingsDefaults.xuanchengQuota
    @AppStorage(AppSettingsKey.ignoreExcludedGrades) private var ignoreExcludedGrades = false
    @State private var exportingBackup = false
    @State private var importingBackup = false
    @State private var pendingBackup: ScheduleBackupPayload?
    @State private var preparingBackup = false
    @State private var guestDownload: Task<Void, Never>?
    @State private var message: String?
    @State private var cacheSize = "—"

    private var manualTermBinding: Binding<Date> {
        Binding(
            get: { Date(timeIntervalSince1970: manualTermStart > 0 ? manualTermStart : Date().timeIntervalSince1970) },
            set: { manualTermStart = $0.timeIntervalSince1970 }
        )
    }

    var body: some View {
        List {
            Section("交互") {
                Toggle(isOn: $appState.prefersHaptics) {
                    HStack(spacing: 12) {
                        SettingsIcon(systemName: "waveform", tint: AppTheme.cyan)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("触感反馈").font(.subheadline.weight(.medium))
                            Text("在关键操作完成时反馈").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("课程表") {
                Picker("默认课程表", selection: $courseSource) {
                    ForEach(ScheduleSource.allCases) { source in
                        Text(source.title).tag(source.rawValue)
                    }
                }
                if let source = ScheduleSource(rawValue: courseSource) {
                    Text(source.detail).font(.caption).foregroundStyle(.secondary)
                }
                LabeledContent("当前学期", value: "\(AcademicPortal.semesterTitle(for: AcademicPortal.currentSemesterID)) · 第 \(currentWeek) 周")
                Toggle(isOn: $autoTermStart) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("自动计算学期").font(.subheadline.weight(.medium))
                        Text("按日期自动判断学期；关闭后可切换到下学期/历史学期，或自定义开学时间")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .onChange(of: autoTermStart) { _, isAuto in
                    if !isAuto && manualSemesterID <= 0 {
                        manualSemesterID = AcademicPortal.automaticSemesterID
                    }
                }
                if !autoTermStart {
                    let displaySemester = manualSemesterID > 0 ? manualSemesterID : AcademicPortal.automaticSemesterID
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(AcademicPortal.semesterTitle(for: displaySemester)).font(.subheadline.weight(.medium))
                            Text("教务学期编号：\(displaySemester)").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            Button {
                                manualSemesterID = max(4, displaySemester - AcademicPortal.semesterStep)
                            } label: { Image(systemName: "chevron.left") }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("上一学期")
                            Button {
                                manualSemesterID = AcademicPortal.automaticSemesterID
                            } label: { Image(systemName: "arrow.counterclockwise") }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("恢复当前学期")
                            Button {
                                manualSemesterID = displaySemester + AcademicPortal.semesterStep
                            } label: { Image(systemName: "chevron.right") }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("下一学期")
                        }
                    }
                    DatePicker("学期开始时间（可选）", selection: manualTermBinding, displayedComponents: .date)
                        .onChange(of: manualTermStart) { _, value in
                            UserDefaults.standard.set(value, forKey: AppSettingsKey.manualTermStart)
                        }
                    if manualTermStart > 0 {
                        Button("重置为自动推算开学日") {
                            manualTermStart = 0
                            UserDefaults.standard.set(0.0, forKey: AppSettingsKey.manualTermStart)
                        }
                        .font(.footnote)
                    }
                }
            }

            Section("聚焦") {
                Toggle("显示一卡通", isOn: $focusShowsCard)
                Toggle("显示宿舍电费", isOn: $focusShowsElectric)
                Toggle("显示校园网", isOn: $focusShowsNetwork)
                Toggle("显示明日课程", isOn: $focusShowsTomorrow)
                Toggle("显示天气", isOn: $focusShowsWeather)
                Picker("聚焦首卡片功能", selection: $focusCardAction) {
                    ForEach(FocusCardAction.allCases) { Text($0.title).tag($0.rawValue) }
                }
                AppNavigationLink("管理自建日程") { CustomEventsView() }
            }

            Section("偏好与配置") {
                Toggle(isOn: $showFinishedToday) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("聚焦仍显示今天已完成的项目").font(.subheadline.weight(.medium))
                        Text("显示或隐藏今天上完的课程").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Toggle(isOn: $showExpiredEvents) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("聚焦中仍显示已结束的日程").font(.subheadline.weight(.medium))
                        Text("显示或隐藏已过期的自建日程").font(.caption).foregroundStyle(.secondary)
                    }
                }
                HStack {
                    SettingsIcon(systemName: "wifi", tint: AppTheme.mint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("宣城校区校园网月免费额度").font(.subheadline.weight(.medium))
                        Text("用于计算和显示使用百分比").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(Int(xuanchengQuota)) GiB").foregroundStyle(.secondary)
                }
                Slider(value: $xuanchengQuota, in: AppSettingsDefaults.xuanchengQuotaRange, step: 10)

                Toggle(isOn: $ignoreExcludedGrades) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("忽略平均成绩的排除计算").font(.subheadline.weight(.medium))
                        Text("允许被排除的成绩项目参与计算，可能会拉低原平均成绩")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            Section("通知") {
                SettingsToggleRow(icon: "bell.badge.fill", title: "课程提醒",
                                  subtitle: "上课前 \(notificationManager.leadMinutes) 分钟提醒",
                                  tint: .orange, isOn: reminderBinding)
                if notificationManager.isEnabled {
                    Picker("提前时间", selection: reminderLeadBinding) {
                        ForEach([5, 10, 15, 30, 60], id: \.self) { minutes in
                            Text("\(minutes) 分钟").tag(minutes)
                        }
                    }
                }
            }

            storageSection
        }
        .navigationTitle("偏好与配置")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            cacheSize = Self.cacheSizeText()
            AppSettingsKey.migrateLegacyPreferences()
            if manualSemesterID <= 0 { manualSemesterID = AcademicPortal.automaticSemesterID }
        }
        .onChange(of: autoTermStart) { _, _ in scheduleStore.refreshWidgetSnapshot() }
        .onChange(of: manualTermStart) { _, _ in scheduleStore.refreshWidgetSnapshot() }
        .fileExporter(
            isPresented: $exportingBackup,
            document: ScheduleBackupDocument(courses: scheduleStore.courses, events: eventStore.events),
            contentType: .json,
            defaultFilename: "聚在工大课表备份"
        ) { result in
            if case .failure(let error) = result { message = error.localizedDescription }
        }
        .fileImporter(isPresented: $importingBackup, allowedContentTypes: [.json, .zip]) { result in
            importBackup(result)
        }
        .confirmationDialog("恢复这份备份？", isPresented: Binding(get: { pendingBackup != nil }, set: { if !$0 { pendingBackup = nil } }), titleVisibility: .visible) {
            Button("恢复数据", role: .destructive) { if let payload = pendingBackup { pendingBackup = nil; restoreBackup(payload) } }
            Button("取消", role: .cancel) { pendingBackup = nil }
        } message: {
            Text(pendingBackup?.importSummary ?? "将替换课表、日程和备份中包含的应用数据。恢复前会自动保存安全备份。")
        }
        .onDisappear { guestDownload?.cancel() }
        .alert("提示", isPresented: Binding(
            get: { message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button("好") { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    private var storageSection: some View {
    Section("存储") {
        AppNavigationLink { WidgetSyncSettingsView() } label: { Label("桌面小组件", systemImage: "rectangle.on.rectangle") }
        Button {
            exportingBackup = true
        } label: {
            Label("导出应用数据备份", systemImage: "square.and.arrow.up")
        }
        Button {
            importingBackup = true
        } label: {
            Label("恢复 iOS / Android 备份", systemImage: "square.and.arrow.down")
        }
        if preparingBackup || guestDownload != nil {
            HStack { ProgressView(); Text("正在读取备份…") }
            if guestDownload != nil { Button("取消下载") { guestDownload?.cancel() } }
        } else {
            Button { downloadGuestData() } label: { Label("下载游客预设数据", systemImage: "person.crop.circle.badge.questionmark") }
        }
        Text("备份包含课表、日程、成绩考试、学籍、网址收藏、背景、调休和兼容偏好，不包含密码、Cookie 或令牌。恢复 Android ZIP 仅迁移可对应的本地数据。").font(.caption).foregroundStyle(.secondary)
        AppNavigationLink("维护、在线更新与模型管理") { MaintenanceSettingsView() }
        Button {
            clearCache()
        } label: {
            HStack {
                Label("缓存清理", systemImage: "trash")
                Spacer()
                Text(cacheSize).foregroundStyle(.secondary)
            }
        }
    }
    }

    private var currentWeek: Int {
        ScheduleCalendar.currentWeek(termStart: ScheduleCalendar.termStart(from: scheduleStore.courses))
    }

    private var reminderBinding: Binding<Bool> {
        Binding(
            get: { notificationManager.isEnabled },
            set: { enabled in
                notificationManager.isEnabled = enabled
                Task { try? await notificationManager.reschedule(for: scheduleStore.courses) }
            }
        )
    }

    private var reminderLeadBinding: Binding<Int> {
        Binding(
            get: { notificationManager.leadMinutes },
            set: { minutes in
                notificationManager.leadMinutes = minutes
                Task { try? await notificationManager.reschedule(for: scheduleStore.courses) }
            }
        )
    }

    private func clearCache() {
        Task {
            do { try await AppCacheManager.clear(); cacheSize = Self.cacheSizeText(); message = "已清理网页、网络与临时文件缓存" }
            catch { cacheSize = Self.cacheSizeText(); message = "部分缓存未能清理：\(error.localizedDescription)" }
        }
    }

    private static func cacheSizeText() -> String {
        AppCacheManager.sizeText()
    }

    private func importBackup(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let granted = url.startAccessingSecurityScopedResource()
            defer { if granted { url.stopAccessingSecurityScopedResource() } }
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= PortableZIPReader.maximumExpandedBytes else { throw CocoaError(.fileReadTooLarge) }
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            preparingBackup = true
            Task {
                defer { preparingBackup = false }
                do { pendingBackup = try await Task.detached(priority: .userInitiated) { try ScheduleBackupPayload.decode(data) }.value }
                catch { message = "读取失败：\(error.localizedDescription)" }
            }
        } catch { message = "读取失败：\(error.localizedDescription)" }
    }

    private func downloadGuestData() {
        guestDownload = Task {
            defer { guestDownload = nil }
            do {
                var request = URLRequest(url: URL(string: "https://gitee.com/chiu-xah/HFUT-Schedule/releases/download/Android/hfut_schedule_guest_data.zip")!)
                request.timeoutInterval = 60
                let (url, response) = try await URLSession.shared.download(for: request)
                defer { try? FileManager.default.removeItem(at: url) }
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw CocoaError(.fileReadUnknown) }
                try Task.checkCancellation()
                importBackup(.success(url))
            } catch { if !Task.isCancelled { message = "预设下载失败：\(error.localizedDescription)" } }
        }
    }

    private func restoreBackup(_ payload: ScheduleBackupPayload) {
        let previous = ScheduleBackupPayload(courses: scheduleStore.courses, events: eventStore.events,
            preferences: BackupPreferences.capture(), applicationData: BackupApplicationData.capture())
        do {
            let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("恢复前备份", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let safetyURL = directory.appendingPathComponent("恢复前-\(UUID().uuidString).json")
            try JSONEncoder().encode(previous).write(to: safetyURL, options: .atomic)
            do {
                try payload.applicationData?.restore()
                if let events = payload.events, !eventStore.restore(events) { throw CocoaError(.fileWriteUnknown) }
                guard scheduleStore.replace(with: payload.courses) else { throw CocoaError(.fileWriteUnknown) }
                if let preferences = payload.preferences { BackupPreferences.restore(preferences) }
                if let grades = payload.applicationData?.grades { recordsStore.replaceGrades(with: grades) }
                if let exams = payload.applicationData?.exams { recordsStore.replaceExams(with: exams) }
                if let student = payload.applicationData?.student { studentStore.replace(with: student) }
                AppTheme.restoreAccent()
                NotificationCenter.default.post(name: Notification.Name("appBackupRestored"), object: nil)
                scheduleStore.refreshWidgetSnapshot()
                Task { try? await notificationManager.reschedule(for: payload.courses) }
                message = payload.importSummary ?? "已恢复 \(payload.courses.count) 个课程时段及备份内的应用数据。来源缓存等内容在重新打开相关页面后生效。"
            } catch {
                try previous.applicationData?.restore()
                if let preferences = previous.preferences { BackupPreferences.restore(preferences) }
                let eventsOK = eventStore.restore(previous.events ?? [])
                let coursesOK = scheduleStore.replace(with: previous.courses)
                message = eventsOK && coursesOK ? "恢复失败，已回滚到恢复前数据：\(error.localizedDescription)" : "恢复未成功完成，请使用“恢复前备份”目录中的安全备份。"
            }
        } catch { message = "恢复失败：\(error.localizedDescription)。恢复前数据可在“恢复前备份”中找回。" }
    }

}

// MARK: - 网络

struct NetworkSettingsView: View {
    @EnvironmentObject private var studentStore: AcademicStudentStore
    @AppStorage(AppSettingsKey.useDefaultCardPassword) private var useDefaultCardPassword = true
    @AppStorage("useDefaultSchoolNetPassword") private var useDefaultSchoolNetPassword = true
    @AppStorage(AppSettingsKey.dataReporting) private var dataReporting = true

    @State private var cardPassword = AppSecretStore.read(AppSecretStore.Account.cardPassword) ?? ""
    @State private var schoolNetPassword = AppSecretStore.read(AppSecretStore.Account.schoolNetPassword) ?? ""
    @State private var academicPassword = AppSecretStore.read(AppSecretStore.Account.academicPassword) ?? ""
    @State private var aiKey = AppSecretStore.read(AppSecretStore.Account.aiAPIKey) ?? ""
    @State private var editing: EditingField?
    @State private var message: String?
    @State private var showsFullLogin = false
    @State private var isRefreshingAcademicPassword = false

    private enum EditingField: String, Identifiable {
        case card, schoolNet, academic, ai
        var id: String { rawValue }
        var title: String {
            switch self {
            case .card: "一卡通密码"
            case .schoolNet: "校园网密码"
            case .academic: "教务系统密码"
            case .ai: "DeepSeek API Key"
            }
        }
    }

    private var isXuancheng: Bool { studentStore.info?.campus.contains("宣城") == true }
    private var identityTail: String {
        AppSecretStore.defaultPassword(fromIdentity: studentStore.info?.fields["身份证号"] ?? studentStore.info?.fields["证件号"])
            ?? "证件号后 6 位"
    }

    var body: some View {
        List {
            Section("配置") {
                Button {
                    editing = .card
                } label: {
                    HStack(spacing: 12) {
                        SettingsIcon(systemName: "creditcard.fill", tint: AppTheme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(isXuancheng ? "一卡通及校园网密码" : "一卡通密码")
                                .font(.subheadline.weight(.medium))
                            Text("修改过初始密码后在此录入，用于快速充值\(isXuancheng ? "与校园网登录" : "")")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(cardPassword.isEmpty ? "未设置" : "已设置")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !isXuancheng {
                    Toggle("使用合肥校园网默认密码", isOn: $useDefaultSchoolNetPassword)
                    Toggle(isOn: $useDefaultCardPassword) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("使用合肥校区默认密码").font(.subheadline.weight(.medium))
                            Text("默认密码为 \(identityTail)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Button {
                        editing = .schoolNet
                    } label: {
                        HStack(spacing: 12) {
                            SettingsIcon(systemName: "wifi", tint: AppTheme.mint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("校园网密码").font(.subheadline.weight(.medium))
                                Text("用于校园网一键登录").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(schoolNetPassword.isEmpty ? "未设置" : "已设置")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Button {
                    academicPassword = AppSecretStore.read(AppSecretStore.Account.academicPassword) ?? ""
                    editing = .academic
                } label: {
                    HStack(spacing: 12) {
                        SettingsIcon(systemName: "graduationcap.fill", tint: AppTheme.violet)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("教务系统密码").font(.subheadline.weight(.medium))
                            Text("修改过初始密码后在此录入，用于同班同学、教室、培养方案")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(academicPassword.isEmpty ? "默认密码" : "已设置")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Button {
                    Task {
                        isRefreshingAcademicPassword = true
                        defer { isRefreshingAcademicPassword = false }
                        if await AcademicClient(mode: AcademicConnectionMode(rawValue: UserDefaults.standard.string(forKey: "academicConnectionMode") ?? "direct") ?? .direct, cookies: CampusSessionStore.shared.allCookies).refreshAcademicPasswordIfAvailable() {
                            academicPassword = AppSecretStore.read(AppSecretStore.Account.academicPassword) ?? ""
                            message = "已获取最新教务系统密码"
                        } else { message = "暂未获取到密码，请先完成教务登录后重试。" }
                    }
                } label: {
                    HStack { Label("刷新获取最新教务密码", systemImage: "arrow.clockwise"); if isRefreshingAcademicPassword { ProgressView() } }
                }.disabled(isRefreshingAcademicPassword)
                AcademicPasswordChangeLink()
                SettingsToggleRow(icon: "arrow.clockwise.circle.fill", title: "自动刷新登录状态",
                                  subtitle: "原项目暂未开放此项，请使用下方的手动刷新登录",
                                  tint: AppTheme.cyan, isOn: .constant(false))
                    .disabled(true)
                Button {
                    editing = .ai
                } label: {
                    HStack(spacing: 12) {
                        SettingsIcon(systemName: "sparkles", tint: .purple)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("DeepSeek AI 助手").font(.subheadline.weight(.medium))
                            Text("使用自己的 DeepSeek API Key；发送消息或网页摘要时才会请求 DeepSeek").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(aiKey.isEmpty ? "未设置" : "已设置").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            Section("其它") {
                SettingsToggleRow(icon: "chart.bar.doc.horizontal.fill", title: "数据上报",
                                  subtitle: "允许发送匿名使用计数；不包含账号、课表或认证信息",
                                  tint: .orange, isOn: $dataReporting)
                Button {
                    showsFullLogin = true
                } label: {
                    HStack(spacing: 12) {
                        SettingsIcon(systemName: "arrow.triangle.2.circlepath", tint: AppTheme.mint)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("刷新登录状态").font(.subheadline.weight(.medium))
                            Text("一卡通或成绩无法查询时，重新登录一次")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()

                    }
                }

            }
        }
        .navigationTitle("网络")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsFullLogin) { AppNavigationStack { LoginPortalView() } }
        .sheet(item: $editing) { field in
            SecretEditorSheet(
                title: field.title,
                placeholder: field == .ai ? "DeepSeek API Key" : (field == .card ? "6 位数字" : "请输入密码"),
                initial: initialValue(for: field),
                onSave: { value in save(value, for: field) }
            )
        }
        .alert("提示", isPresented: Binding(
            get: { message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button("好") { message = nil }
        } message: {
            Text(message ?? "")
        }
        .onAppear {
            // 修复「录入完成后二次弹出输入密码弹窗」的同类问题：打开时统一收敛编辑状态
            editing = nil
        }
    }

    private func initialValue(for field: EditingField) -> String {
        switch field {
        case .card: cardPassword
        case .schoolNet: schoolNetPassword
        case .academic: AppSecretStore.read(AppSecretStore.Account.academicPassword) ?? ""
        case .ai: aiKey
        }
    }

    private func save(_ value: String, for field: EditingField) {
        switch field {
        case .card:
            cardPassword = value
            AppSecretStore.write(value, account: AppSecretStore.Account.cardPassword)
        case .schoolNet:
            schoolNetPassword = value
            AppSecretStore.write(value, account: AppSecretStore.Account.schoolNetPassword)
        case .academic:
            academicPassword = value
            AppSecretStore.write(value, account: AppSecretStore.Account.academicPassword)
        case .ai:
            aiKey = value
            AppSecretStore.write(value, account: AppSecretStore.Account.aiAPIKey)
        }
        editing = nil
        message = "已保存"
    }


}

struct SecretEditorSheet: View {
    let title: String
    let placeholder: String
    let initial: String
    let onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var value = ""

    var body: some View {
        AppNavigationStack {
            Form {
                SecureField(placeholder, text: $value)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Text("留空表示清除已保存的密码。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        onSave(value)
                        dismiss()
                    }
                }
            }
            .onAppear { value = initial }
        }
    }
}

// MARK: - 课表背景存储

/// 设置项搜索（对应上游 SettingsSearchDestination）。
struct SettingsSearchView: View {
    struct Entry: Identifiable, Hashable {
        enum Target: String, Hashable {
            case appearance, preferences, network, about
            var title: String {
                switch self {
                case .appearance: "外观"
                case .preferences: "偏好与配置"
                case .network: "网络"
                case .about: "维护与关于"
                }
            }
        }

        let title: String
        let detail: String
        let target: Target
        var id: String { "\(target.rawValue)-\(title)" }
    }

    @State private var query = ""

    private static let allEntries: [Entry] = [
        Entry(title: "深浅色", detail: "跟随系统 / 浅色 / 深色", target: .appearance),
        Entry(title: "纯黑深色背景", detail: "OLED 深色模式纯黑背景", target: .appearance),
        Entry(title: "强制网页深色模式", detail: "给校内网页注入深色样式", target: .appearance),
        Entry(title: "主题色", detail: "自定义取色与鲜艳度", target: .appearance),
        Entry(title: "液态玻璃", detail: "系统材质与模糊", target: .appearance),
        Entry(title: "方格内显示教师", detail: "课程表显示授课教师", target: .appearance),
        Entry(title: "合并冲突方格", detail: "同一时间段的课程合并", target: .appearance),
        Entry(title: "课程表背景", detail: "背景图与前景模糊", target: .appearance),
        Entry(title: "显示所有底栏标签", detail: "底栏标签显示方式", target: .appearance),
        Entry(title: "触感反馈", detail: "关键操作震动反馈", target: .preferences),
        Entry(title: "默认课程表", detail: "合工大教务 / 智慧社区", target: .preferences),
        Entry(title: "自动计算学期", detail: "按日期判断学期", target: .preferences),
        Entry(title: "学期开始时间", detail: "自定义学期开始时间", target: .preferences),
        Entry(title: "聚焦仍显示今天已完成的项目", detail: "上完的课程是否显示", target: .preferences),
        Entry(title: "聚焦首卡片功能", detail: "一卡通右侧按钮：无 / 充值 / 付款码", target: .preferences),
        Entry(title: "自建日程", detail: "新建、编辑、克隆、截止事项", target: .preferences),
        Entry(title: "聚焦中仍显示已结束的日程", detail: "过期日程是否显示", target: .preferences),
        Entry(title: "宣城校区校园网月免费额度", detail: "用于计算使用百分比", target: .preferences),
        Entry(title: "忽略平均成绩的排除计算", detail: "让被排除的成绩参与平均分", target: .preferences),
        Entry(title: "课程提醒", detail: "上课前提醒", target: .preferences),
        Entry(title: "备份与恢复", detail: "导出、恢复课表备份", target: .preferences),
        Entry(title: "桌面小组件", detail: "共享课表、同步状态、重新签名", target: .preferences),
        Entry(title: "缓存清理", detail: "清理缓存不影响数据", target: .preferences),
        Entry(title: "一卡通密码", detail: "快速充值与校园网登录", target: .network),
        Entry(title: "校园网密码", detail: "校园网一键登录", target: .network),
        Entry(title: "教务系统密码", detail: "同班同学、教室、培养方案", target: .network),
        Entry(title: "自动刷新登录状态", detail: "原项目尚未开放；可手动刷新登录", target: .network),
        Entry(title: "DeepSeek AI 助手", detail: "API Key、网页摘要", target: .network),
        Entry(title: "数据上报", detail: "崩溃日志上报", target: .network),
        Entry(title: "刷新登录状态", detail: "重新登录一次", target: .network),
        Entry(title: "版本与开源许可", detail: "当前版本、反馈、开源协议", target: .about)
    ]

    private var filtered: [Entry] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return Self.allEntries }
        return Self.allEntries.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
                || $0.detail.localizedCaseInsensitiveContains(trimmed)
                || $0.target.title.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        List {
            ForEach(filtered) { entry in
                AppNavigationLink {
                    destination(for: entry.target)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.title).font(.subheadline.weight(.medium))
                        Text("\(entry.target.title) · \(entry.detail)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if filtered.isEmpty {
                Text("没有匹配的设置项。").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .searchable(text: $query, prompt: "搜索设置项")
        .navigationTitle("搜索设置项")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func destination(for target: Entry.Target) -> some View {
        switch target {
        case .appearance: AppearanceSettingsView()
        case .preferences: PreferencesSettingsView()
        case .network: NetworkSettingsView()
        case .about: MaintenanceSettingsView()
        }
    }
}

enum TimetableBackgroundStore {
    static var fileURL: URL? {
        guard let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let folder = directory.appendingPathComponent("HFUTSchedule", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("timetable-background.jpg")
    }

    static var hasBackground: Bool {
        guard let fileURL else { return false }
        return FileManager.default.fileExists(atPath: fileURL.path)
    }

    static func save(_ data: Data) {
        guard let fileURL else { return }
        try? data.write(to: fileURL, options: .atomic)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "timetableBackgroundRevision")
    }

    static func clear() {
        guard let fileURL else { return }
        try? FileManager.default.removeItem(at: fileURL)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "timetableBackgroundRevision")
    }
}
