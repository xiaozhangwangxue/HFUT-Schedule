import SwiftUI

struct CustomEventsView: View {
    @EnvironmentObject private var store: CustomEventStore
    @State private var editing: CustomEvent?

    var body: some View {
        List {
            if let error = store.storageError { Text(error).foregroundStyle(.red) }
            if store.events.isEmpty {
                ContentUnavailableView("还没有自建日程", systemImage: "calendar.badge.plus")
            }
            ForEach(store.events.sorted { $0.start < $1.start }) { event in
                Button { editing = event } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(event.title).foregroundStyle(.primary)
                        Text(event.end.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.secondary)
                        if !event.location.isEmpty { Text(event.location).font(.caption).foregroundStyle(.secondary) }
                    }
                }
                .swipeActions {
                    Button("删除", role: .destructive) { store.remove(event.id) }
                    Button("克隆", systemImage: "doc.on.doc") { editing = event.cloned() }.tint(.blue)
                }
            }
        }
        .navigationTitle("自建日程")
        .toolbar {
            Button("添加日程", systemImage: "plus") {
                editing = CustomEvent(title: "", start: Date(), end: Date().addingTimeInterval(3600))
            }.disabled(store.requiresRecovery)
        }
        .sheet(item: $editing) { event in CustomEventEditor(event: event) }
    }
}

struct CustomEventEditor: View {
    @EnvironmentObject private var store: CustomEventStore
    @Environment(\.dismiss) private var dismiss
    @State var event: CustomEvent
    @State private var parts: [CustomEvent] = []
    @State private var originalIDs: Set<UUID> = []
    @State private var loaded = false
    @State private var deleting = false

    private var isNew: Bool { originalIDs.isEmpty }
    private var valid: Bool { !parts.isEmpty && parts.allSatisfy({ event.kind == .deadline || $0.end >= $0.start }) && !event.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        AppNavigationStack {
            Form {
                Section {
                    Picker("类型", selection: $event.kind) {
                        ForEach(CustomEvent.Kind.allCases) { Text($0.title).tag($0) }
                    }
                    TextField("标题", text: $event.title)
                    AppNavigationLink { AIAssistantView(initialQuestion: CustomEventAIPrompt.text(now: Date())) }
                    label: { Label("AI 辅助创建日程", systemImage: "wand.and.stars") }
                }
                ForEach(parts) { part in
                    let partBinding = binding(for: part)
                    let index = parts.firstIndex(where: { $0.id == part.id }) ?? 0
                    Section {
                        if event.kind == .event {
                            DatePicker("开始", selection: startBinding(partBinding))
                            DatePicker("结束", selection: partBinding.end, in: part.start...)
                        } else {
                            DatePicker("截止时间", selection: partBinding.end)
                        }
                        TextField("地点（可选）", text: partBinding.location)
                        TextField("说明（可选）", text: partBinding.detail, axis: .vertical)
                        AppNavigationLink("选择教学楼") { EventBuildingPicker(selection: partBinding.location) }
                        Menu("选择学习平台") {
                            ForEach(LearningPlatform.presets, id: \.self) { platform in
                                Button(platform) { partBinding.detail.wrappedValue = platform }
                            }
                        }
                        if !event.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && part.end >= part.start {
                            SingleCalendarExportButton(occurrence: PlatformScheduleOccurrence(id: "event|\(part.id.uuidString)",
                                sourceID: part.id.uuidString, kind: event.kind == .deadline ? .deadline : .event,
                                title: event.title, location: part.location, detail: part.detail,
                                start: part.start, end: part.end))
                        }
                        Button("复制此时间段", systemImage: "doc.on.doc") {
                            parts.append(part.duplicatedTimePart())
                        }.disabled(parts.count >= 100)
                        if parts.count > 1 {
                            Button("移除此时间段", role: .destructive) { parts.removeAll { $0.id == part.id } }
                        }
                    } header: {
                        timePartHeader(for: part, index: index)
                    }
                }
                Section {
                    if !isNew {
                        Button("克隆整组日程", systemImage: "doc.on.doc") {
                            parts = parts.map { $0.cloned() }; event = event.cloned(); originalIDs = []
                        }
                    }
                    Button("添加时间段", systemImage: "plus") {
                        var part = parts.last ?? event
                        part.id = UUID()
                        part.start = Calendar.current.date(byAdding: .day, value: 1, to: part.start) ?? part.start
                        part.end = Calendar.current.date(byAdding: .day, value: 1, to: part.end) ?? part.end
                        parts.append(part)
                    }.disabled(parts.count >= 100)
                    Text("同一组日程共享标题和类型，每个时间段可分别设置时间、地点与说明。").font(.footnote).foregroundStyle(.secondary)
                    if !isNew { Button("删除日程", role: .destructive) { deleting = true } }
                }
                if let error = store.storageError { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle(isNew ? "新建日程" : "编辑日程")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }.disabled(!valid || store.requiresRecovery)
                }
            }
            .confirmationDialog("删除日程", isPresented: $deleting, titleVisibility: .visible) {
                Button("仅删除当前日程", role: .destructive) { if store.remove(event.id) { dismiss() } }
                if originalIDs.count > 1 {
                    Button("删除整组日程", role: .destructive) { if store.removeGroup(for: event) { dismiss() } }
                }
            }
            .onAppear {
                guard !loaded else { return }; loaded = true
                let existing = store.events.contains { $0.id == event.id }
                parts = existing ? store.group(for: event) : [event]
                originalIDs = existing ? Set(parts.map(\.id)) : []
            }
            .onChange(of: event.title) { _, title in
                for index in parts.indices { parts[index].title = title }
            }
        }
    }

    @ViewBuilder
    private func timePartHeader(for part: CustomEvent, index: Int) -> some View {
        if parts.count > 1 {
            if part.id == event.id && originalIDs.contains(part.id) {
                Label("时间段 \(index + 1) · 当前", systemImage: "clock.fill")
            } else if !originalIDs.contains(part.id) {
                Label("时间段 \(index + 1) · 新增", systemImage: "clock.badge.plus")
            } else {
                Label("时间段 \(index + 1)", systemImage: "clock")
            }
        } else {
            Text("时间")
        }
    }

    private func binding(for part: CustomEvent) -> Binding<CustomEvent> {
        Binding(get: { parts.first { $0.id == part.id } ?? part }, set: { updated in
            guard let index = parts.firstIndex(where: { $0.id == part.id }) else { return }
            parts[index] = updated
        })
    }

    private func startBinding(_ part: Binding<CustomEvent>) -> Binding<Date> {
        Binding(get: { part.wrappedValue.start }, set: { value in
            let duration = max(0, part.wrappedValue.end.timeIntervalSince(part.wrappedValue.start))
            part.wrappedValue.start = value; part.wrappedValue.end = value.addingTimeInterval(duration)
        })
    }

    private func save() {
        let drafts = parts.map { part in
            var copy = part; copy.title = event.title; copy.kind = event.kind
            if event.kind == .deadline { copy.start = min(copy.start, copy.end) }
            return copy
        }
        if store.saveGroup(drafts, replacing: originalIDs) { dismiss() }
    }
}

enum CustomEventAIPrompt {
    static func text(now: Date) -> String {
        """
        请帮助我理解并整理日程，可以先询问缺少的信息，最终返回规范JSON：
        {"title":"标题","type":"Schedule或DeadLine","timeParts":[{"dateTime":{"start":"YYYY-MM-DD HH:mm或null","end":"YYYY-MM-DD HH:mm"},"description":"地点、链接或备注，可为null"}]}
        Schedule是有开始和结束的普通线下日程；DeadLine是只关心截止时间的作业/报告，start为null。
        原版日程模板不支持跨天的单次Schedule，如涉及跨天请先说明并询问拆分方式。信息不明确时请询问类型、标题、时间、地点或备注。
        当前时间：\(now.formatted(date: .numeric, time: .shortened))。请先询问我要创建什么日程。
        """
    }
}

private struct EventBuildingPicker: View {
    struct Building: Decodable, Identifiable {
        struct Summary: Decodable { let id: Int; let nameZh: String }
        let building: Summary
        let campus: String
        var id: Int { building.id }
    }
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss
    @State private var buildings: [Building] = []
    @State private var query = ""
    @State private var error: String?
    var body: some View {
        List {
            ForEach(buildings.filter { query.isEmpty || $0.building.nameZh.localizedCaseInsensitiveContains(query) }) { item in
                Button { selection = item.building.nameZh; dismiss() } label: {
                    VStack(alignment: .leading) { Text(item.building.nameZh); Text(item.campus).font(.caption).foregroundStyle(.secondary) }
                }
            }
            if let error { Text(error).foregroundStyle(.red) }
        }.navigationTitle("选择教学楼").searchable(text: $query)
            .task {
                do {
                    let url = URL(string: "https://raw.githubusercontent.com/Chiu-xaH/HFUT-Schedule/dev/src/source/building/list.json")!
                    let (data, response) = try await URLSession.shared.data(from: url)
                    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
                    buildings = try JSONDecoder().decode([Building].self, from: data)
                } catch { self.error = error.localizedDescription }
            }
    }
}
