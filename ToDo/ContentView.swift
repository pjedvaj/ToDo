import SwiftUI
import SwiftData
import AppKit


@Model
final class TodoItem {
    var id: UUID
    var title: String
    var isCompleted: Bool
    var sortOrder: Int
    
    init(title: String, isCompleted: Bool = false, sortOrder: Int = 0) {
        self.id = UUID()
        self.title = title
        self.isCompleted = isCompleted
        self.sortOrder = sortOrder
    }
}


struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TodoItem.sortOrder) private var items: [TodoItem]
    
    @State private var pullOffset: CGFloat = 0
    @State private var isCreatingAtTop: Bool = false
    @State private var newTopTitle: String = ""
    @FocusState private var isTopInputFocused: Bool
    
    @State private var isCreatingAtBottom: Bool = false
    @State private var newBottomTitle: String = ""
    @FocusState private var isBottomInputFocused: Bool
    
    @State private var draggedItem: TodoItem?
    @State private var dragStartY: CGFloat? = nil
    @State private var dragCurrentY: CGFloat = 0
    @State private var draggedItemStartIndex: Int = 0
    
    @State private var editingItemID: UUID?
    
    private let rowHeight: CGFloat = 56
    private let pullThreshold: CGFloat = 65
    private let trafficLightsHeight: CGFloat = 24
    
    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                (items.first?.isCompleted == true ? Color(white: 0.14) : colorForIndex(0, total: totalRowCount))
                    .frame(height: 120)
                Color.black
            }
            .ignoresSafeArea()
            
            ScrollView {
                GeometryReader { geo in
                    Color.clear
                        .preference(key: ScrollOffsetKey.self, value: geo.frame(in: .named("scroll")).minY)
                }
                .frame(height: 0)
                
                LazyVStack(spacing: 0) {
                    if isCreatingAtTop || pullOffset > 10 {
                        pullToCreateRow
                    }
                    
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        let isBeingDragged = (draggedItem?.id == item.id)
                        let needsTopSpace = (index == 0 && !isCreatingAtTop && pullOffset <= 10)
                        
                        TaskRow(
                            item: item,
                            color: colorForIndex(index, total: totalRowCount),
                            rowHeight: rowHeight,
                            topPadding: needsTopSpace ? trafficLightsHeight : 0,
                            isEditing: editingItemID == item.id,
                            isBeingDragged: isBeingDragged,
                            dragOffsetY: isBeingDragged ? calculateVisualOffsetY(for: index) : 0,
                            onStartEditing: {
                                cancelAllCreations()
                                editingItemID = item.id
                            },
                            onFinishEditing: { updatedText in
                                finishEditing(item: item, newText: updatedText)
                            },
                            onCancelEditing: {
                                editingItemID = nil
                            },
                            onToggle: { toggleItem(item) },
                            onDelete: { deleteItem(item) },
                            onDragChanged: { globalY in
                                handleGlobalVerticalDrag(item: item, globalY: globalY)
                            },
                            onDragEnded: {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    draggedItem = nil
                                    dragStartY = nil
                                    dragCurrentY = 0
                                }
                            }
                        )
                        .zIndex(isBeingDragged ? 10 : 0)
                    }
                    
                    if isCreatingAtBottom {
                        bottomCreateRow
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollDisabled(draggedItem != nil)
            .scrollContentBackground(.hidden)
            .coordinateSpace(name: "scroll")
            .onPreferenceChange(ScrollOffsetKey.self) { value in
                handleScrollPull(value)
            }
            .ignoresSafeArea()
            
            Button("", action: triggerTopCreateMode)
                .keyboardShortcut("n", modifiers: .command)
                .opacity(0)
                .frame(width: 0, height: 0)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if editingItemID != nil {
                editingItemID = nil
            } else if !isCreatingAtBottom {
                triggerBottomCreateMode()
            }
        }
        .background(WindowAccessor())
        .frame(minWidth: 300, idealWidth: 360, minHeight: 200, idealHeight: 480)
        .onAppear(perform: seedInitialDataIfNeeded)
    }
    
    private var totalRowCount: Int {
        items.count + (isCreatingAtBottom ? 1 : 0) + (isCreatingAtTop ? 1 : 0)
    }
    
    private var pullToCreateRow: some View {
        let progress = min(max(pullOffset / pullThreshold, 0), 1)
        let activeHeight = isCreatingAtTop ? (rowHeight + trafficLightsHeight) : (rowHeight * progress)
        
        return VStack(spacing: 0) {
            if isCreatingAtTop {
                Spacer().frame(height: trafficLightsHeight)
            }
            
            ZStack(alignment: .leading) {
                if isCreatingAtTop {
                    TextField("Novi zadatak...", text: $newTopTitle)
                        .textFieldStyle(.plain)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                        .focused($isTopInputFocused)
                        .padding(.horizontal, 20)
                        .frame(height: rowHeight)
                        .onSubmit(saveNewTopItem)
                        .onExitCommand(perform: cancelAllCreations)
                } else {
                    Text(progress >= 1.0 ? "Pusti za novi zadatak" : "Povuci za novi zadatak...")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white.opacity(0.85))
                        .padding(.horizontal, 20)
                        .frame(height: rowHeight * progress)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: activeHeight)
        .background(colorForIndex(0, total: totalRowCount))
        .rotation3DEffect(
            .degrees(isCreatingAtTop ? 0 : Double(1 - progress) * -75),
            axis: (x: 1, y: 0, z: 0),
            anchor: .top
        )
        .clipped()
    }
    
    private var bottomCreateRow: some View {
        let needsTopSpace = (items.isEmpty && !isCreatingAtTop)
        
        return VStack(spacing: 0) {
            if needsTopSpace {
                Spacer().frame(height: trafficLightsHeight)
            }
            
            HStack {
                TextField("Novi zadatak...", text: $newBottomTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .focused($isBottomInputFocused)
                    .onSubmit(saveNewBottomItem)
                    .onExitCommand(perform: cancelAllCreations)
            }
            .padding(.horizontal, 20)
            .frame(height: rowHeight)
        }
        .background(colorForIndex(items.count, total: totalRowCount))
    }
    
    private func handleScrollPull(_ offset: CGFloat) {
        guard !isCreatingAtTop && !isCreatingAtBottom && editingItemID == nil && draggedItem == nil else { return }
        
        if offset > 0 {
            pullOffset = offset
            if offset >= pullThreshold {
                triggerTopCreateMode()
            }
        } else {
            pullOffset = 0
        }
    }
    
    private func handleGlobalVerticalDrag(item: TodoItem, globalY: CGFloat) {
        guard let currentIndex = items.firstIndex(where: { $0.id == item.id }) else { return }
        
        if draggedItem == nil {
            draggedItem = item
            dragStartY = globalY
            draggedItemStartIndex = currentIndex
        }
        
        dragCurrentY = globalY
        guard let startY = dragStartY else { return }
        
        let totalDeltaY = globalY - startY
        let indexDelta = Int((totalDeltaY / rowHeight).rounded())
        let targetIndex = max(0, min(items.count - 1, draggedItemStartIndex + indexDelta))
        
        if targetIndex != currentIndex {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                moveItems(
                    from: IndexSet(integer: currentIndex),
                    to: targetIndex > currentIndex ? targetIndex + 1 : targetIndex
                )
            }
        }
    }
    
    private func calculateVisualOffsetY(for currentIndex: Int) -> CGFloat {
        guard let startY = dragStartY else { return 0 }
        let totalDeltaY = dragCurrentY - startY
        let indexDelta = currentIndex - draggedItemStartIndex
        return totalDeltaY - (CGFloat(indexDelta) * rowHeight)
    }
    
    private func triggerTopCreateMode() {
        cancelAllCreations()
        editingItemID = nil
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            isCreatingAtTop = true
            pullOffset = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            isTopInputFocused = true
        }
    }
    
    private func triggerBottomCreateMode() {
        cancelAllCreations()
        editingItemID = nil
        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
            isCreatingAtBottom = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            isBottomInputFocused = true
        }
    }
    
    private func cancelAllCreations() {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
            isCreatingAtTop = false
            isCreatingAtBottom = false
            newTopTitle = ""
            newBottomTitle = ""
        }
    }
    
    private func saveNewTopItem() {
        let trimmed = newTopTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            cancelAllCreations()
            return
        }
        
        for item in items {
            item.sortOrder += 1
        }
        
        let newItem = TodoItem(title: trimmed, sortOrder: 0)
        modelContext.insert(newItem)
        
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            newTopTitle = ""
            isCreatingAtTop = false
        }
    }
    
    private func saveNewBottomItem() {
        let trimmed = newBottomTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            cancelAllCreations()
            return
        }
        
        let nextOrder = (items.map(\.sortOrder).max() ?? -1) + 1
        let newItem = TodoItem(title: trimmed, sortOrder: nextOrder)
        modelContext.insert(newItem)
        
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            newBottomTitle = ""
            isCreatingAtBottom = false
        }
    }
    
    private func finishEditing(item: TodoItem, newText: String) {
        let trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            deleteItem(item)
        } else {
            item.title = trimmed
        }
        editingItemID = nil
    }
    
    private func toggleItem(_ item: TodoItem) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            item.isCompleted.toggle()
        }
    }
    
    private func deleteItem(_ item: TodoItem) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            modelContext.delete(item)
            reorderIndices()
        }
    }
    
    private func moveItems(from source: IndexSet, to destination: Int) {
        var revisedItems = items
        revisedItems.move(fromOffsets: source, toOffset: destination)
        for (index, item) in revisedItems.enumerated() {
            item.sortOrder = index
        }
    }
    
    private func reorderIndices() {
        for (index, item) in items.enumerated() {
            item.sortOrder = index
        }
    }
    
    private func colorForIndex(_ index: Int, total: Int) -> Color {
        let progress = Double(index) / Double(max(total, 6))
        return Color(hue: progress * 0.11, saturation: 0.92, brightness: 0.88)
    }
    
    private func seedInitialDataIfNeeded() {
        if items.isEmpty {
            let defaults = [
                "Eat",
                "Sleep",
                "Code"
            ]
            for (index, title) in defaults.enumerated() {
                modelContext.insert(TodoItem(title: title, sortOrder: index))
            }
        }
    }
}

struct TaskRow: View {
    let item: TodoItem
    let color: Color
    let rowHeight: CGFloat
    let topPadding: CGFloat
    let isEditing: Bool
    let isBeingDragged: Bool
    let dragOffsetY: CGFloat
    
    let onStartEditing: () -> Void
    let onFinishEditing: (String) -> Void
    let onCancelEditing: () -> Void
    let onToggle: () -> Void
    let onDelete: () -> Void
    let onDragChanged: (CGFloat) -> Void
    let onDragEnded: () -> Void
    
    @State private var offset: CGFloat = 0
    @State private var draftText: String = ""
    @FocusState private var isTextFieldFocused: Bool
    
    var body: some View {
        ZStack {
            if !isBeingDragged {
                HStack {
                    Image(systemName: "checkmark")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.green)
                        .opacity(offset > 20 ? Double(min(offset / 80, 1)) : 0)
                    Spacer()
                    Image(systemName: "trash")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.red)
                        .opacity(offset < -20 ? Double(min(-offset / 80, 1)) : 0)
                }
                .padding(.horizontal, 25)
                .padding(.top, topPadding)
            }
            
            VStack(spacing: 0) {
                if topPadding > 0 {
                    Spacer().frame(height: topPadding)
                }
                
                HStack {
                    if isEditing {
                        TextField("", text: $draftText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .focused($isTextFieldFocused)
                            .onSubmit {
                                onFinishEditing(draftText)
                            }
                            .onExitCommand {
                                onCancelEditing()
                            }
                    } else {
                        Text(item.title)
                            .font(.system(size: 18, weight: .semibold))
                            .strikethrough(item.isCompleted)
                            .foregroundColor(item.isCompleted ? .white.opacity(0.35) : .white)
                        Spacer()
                    }
                }
                .padding(.horizontal, 20)
                .frame(height: rowHeight)
            }
            .background(item.isCompleted ? Color(white: 0.14) : color)
            .scaleEffect(isBeingDragged ? 1.03 : 1.0)
            .shadow(color: isBeingDragged ? .black.opacity(0.45) : .clear, radius: 10, y: 5)
            .contentShape(Rectangle())
            .onTapGesture {
                if !isEditing && !isBeingDragged {
                    draftText = item.title
                    onStartEditing()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        isTextFieldFocused = true
                    }
                }
            }
            .offset(x: offset, y: dragOffsetY)
            .gesture(
                DragGesture(minimumDistance: 15)
                    .onChanged { gesture in
                        guard !isEditing && !isBeingDragged else { return }
                        if abs(gesture.translation.width) > abs(gesture.translation.height) {
                            offset = gesture.translation.width
                        }
                    }
                    .onEnded { gesture in
                        guard !isEditing && !isBeingDragged else { return }
                        if gesture.translation.width > 80 {
                            onToggle()
                        } else if gesture.translation.width < -80 {
                            onDelete()
                        }
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            offset = 0
                        }
                    }
            )
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.2)
                    .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
                    .onChanged { value in
                        guard !isEditing else { return }
                        switch value {
                        case .second(true, let drag?):
                            onDragChanged(drag.location.y)
                        default:
                            break
                        }
                    }
                    .onEnded { _ in
                        onDragEnded()
                    }
            )
        }
    }
}

struct WindowAccessor: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                window.titlebarAppearsTransparent = true
                window.titleVisibility = .hidden
                window.styleMask.insert(.fullSizeContentView)
                window.isMovableByWindowBackground = true
                window.isOpaque = false
                window.backgroundColor = .clear
                window.hasShadow = true
                
                if let titlebarView = window.standardWindowButton(.closeButton)?.superview {
                    titlebarView.wantsLayer = true
                    titlebarView.layer?.backgroundColor = NSColor.clear.cgColor
                    if let container = titlebarView.superview {
                        container.wantsLayer = true
                        container.layer?.backgroundColor = NSColor.clear.cgColor
                    }
                }
                
                if window.frame.height < 200 || window.frame.width < 200 {
                    window.setContentSize(NSSize(width: 360, height: 480))
                    window.center()
                }
                window.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
                
                applyOverlayStyle(in: window.contentView)
                
                NotificationCenter.default.addObserver(
                    forName: NSScroller.preferredScrollerStyleDidChangeNotification,
                    object: nil,
                    queue: .main
                ) { _ in
                    applyOverlayStyle(in: window.contentView)
                }
            }
        }
        return view
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            applyOverlayStyle(in: nsView.window?.contentView)
        }
    }
    
    private func applyOverlayStyle(in view: NSView?) {
        guard let view = view else { return }
        if let scrollView = view as? NSScrollView {
            scrollView.scrollerStyle = .overlay
            scrollView.verticalScroller?.alphaValue = 0
            scrollView.horizontalScroller?.alphaValue = 0
        }
        for subview in view.subviews {
            applyOverlayStyle(in: subview)
        }
    }
}

struct ScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
